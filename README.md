# CourtGlass NBA (iOS)

基于 SwiftUI（iOS 26 / iOS 27 Liquid Glass 液态玻璃设计语言）的 NBA 自用数据查看 App，搭配 Cloudflare Workers 中转缓存与 GitHub Actions 云端打包。

## 目录结构

- `ios/`：SwiftUI 原生源码与 XcodeGen 配置（`project.yml`）
- `cloudflare-worker/`：ESPN NBA 公开接口中转与边缘缓存服务
- `.github/workflows/build-ios.yml`：GitHub Actions（`macos-26`）自动编译未签名 `.ipa`

## 1. 部署 Cloudflare Workers（可选但推荐）

```bash
cd cloudflare-worker
npx wrangler login
npx wrangler deploy
```

- 如需国内免代理访问，请在 Cloudflare Dashboard → Workers & Pages → Settings → Domains & Routes 绑定一个自定义域名（例如 `https://nba.yourdomain.com`）。
- 如需简单防盗用，可在 Cloudflare Secret 设置 `PROXY_TOKEN`，并在 App 的「设置」页填入相同令牌。

## 2. 通过 GitHub Actions 编译 iOS `.ipa`

1. 将本目录推送到你的 GitHub 仓库（`main` 分支）。
2. 进入仓库 **Actions** 页面，等待 `Build Unsigned iOS IPA` 运行完成（也可点击 **Run workflow** 手动触发）。
3. 在运行结果底部下载 `CourtGlassNBA-unsigned-ipa`，解压得到 `CourtGlassNBA-unsigned.ipa`。
4. 使用 SideStore / AltStore / TrollStore 安装到 iPhone。
