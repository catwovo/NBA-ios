const ESPN_ORIGIN = "https://site.api.espn.com";
const ESPN_PREFIX = "/apis/site/v2/sports/basketball/nba";

// 允许转发的 ESPN NBA 路径白名单与缓存秒数
const ROUTE_RULES = [
  { pattern: /^\/scoreboard$/, ttl: 15 },
  { pattern: /^\/summary$/, ttl: 15 },
  { pattern: /^\/standings$/, ttl: 300 },
  { pattern: /^\/teams$/, ttl: 3600 },
  { pattern: /^\/teams\/\d+$/, ttl: 600 },
  { pattern: /^\/teams\/\d+\/roster$/, ttl: 600 },
  { pattern: /^\/teams\/\d+\/schedule$/, ttl: 300 },
];

function matchTTL(pathname) {
  for (const rule of ROUTE_RULES) {
    if (rule.pattern.test(pathname)) {
      return rule.ttl;
    }
  }
  return null;
}

function corsHeaders(extra = {}) {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, X-Proxy-Token",
    ...extra,
  };
}

export default {
  async fetch(request, env, ctx) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders() });
    }

    if (request.method !== "GET") {
      return new Response(JSON.stringify({ error: "Method not allowed" }), {
        status: 405,
        headers: corsHeaders({ "Content-Type": "application/json" }),
      });
    }

    const url = new URL(request.url);

    // 健康检查端点
    if (url.pathname === "/health" || url.pathname === "/") {
      return new Response(
        JSON.stringify({ ok: true, service: "nba-espn-proxy" }),
        {
          status: 200,
          headers: corsHeaders({ "Content-Type": "application/json" }),
        }
      );
    }

    // 可选访问令牌校验
    if (env.PROXY_TOKEN) {
      const token = request.headers.get("X-Proxy-Token") || url.searchParams.get("token");
      if (token !== env.PROXY_TOKEN) {
        return new Response(JSON.stringify({ error: "Unauthorized" }), {
          status: 401,
          headers: corsHeaders({ "Content-Type": "application/json" }),
        });
      }
    }

    // 兼容调用方传入 /scoreboard 或完整 /apis/site/v2/sports/basketball/nba/scoreboard
    let normalizedPath = url.pathname;
    if (normalizedPath.startsWith(ESPN_PREFIX)) {
      normalizedPath = normalizedPath.slice(ESPN_PREFIX.length);
    }
    normalizedPath = normalizedPath.replace(/\/+$/, "") || "/";

    const ttl = matchTTL(normalizedPath);
    if (ttl === null) {
      return new Response(JSON.stringify({ error: "Endpoint not allowed" }), {
        status: 403,
        headers: corsHeaders({ "Content-Type": "application/json" }),
      });
    }

    // 构造上游 ESPN URL（剔除 token 参数）
    const upstreamParams = new URLSearchParams(url.searchParams);
    upstreamParams.delete("token");
    const query = upstreamParams.toString();
    const upstreamUrl = `${ESPN_ORIGIN}${ESPN_PREFIX}${normalizedPath}${query ? `?${query}` : ""}`;

    // Cloudflare Edge Cache
    const cache = caches.default;
    const cacheKey = new Request(upstreamUrl, { method: "GET" });
    const cached = await cache.match(cacheKey);
    if (cached) {
      const hitResp = new Response(cached.body, cached);
      hitResp.headers.set("X-Cache", "HIT");
      return hitResp;
    }

    const upstreamResp = await fetch(upstreamUrl, {
      method: "GET",
      headers: {
        "User-Agent":
          "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
        Accept: "application/json",
      },
      cf: { cacheTtl: ttl, cacheEverything: true },
    });

    const body = await upstreamResp.arrayBuffer();
    const response = new Response(body, {
      status: upstreamResp.status,
      headers: corsHeaders({
        "Content-Type":
          upstreamResp.headers.get("Content-Type") || "application/json; charset=utf-8",
        "Cache-Control": upstreamResp.ok ? `public, max-age=${ttl}` : "no-store",
        "X-Cache": "MISS",
      }),
    });

    if (upstreamResp.ok) {
      ctx.waitUntil(cache.put(cacheKey, response.clone()));
    }

    return response;
  },
};
