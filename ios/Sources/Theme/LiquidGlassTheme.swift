import SwiftUI
import UIKit

nonisolated enum ImageLoader {
    static let sharedCache = URLCache(
        memoryCapacity: 50 * 1024 * 1024,
        diskCapacity: 200 * 1024 * 1024,
        diskPath: "NBAImageCache"
    )

    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = sharedCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()

    static func loadImage(from url: URL) async -> UIImage? {
        let req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
        if let cached = sharedCache.cachedResponse(for: req),
           let img = UIImage(data: cached.data) {
            return img
        }
        guard let (data, response) = try? await session.data(for: req),
              let img = UIImage(data: data) else {
            return nil
        }
        let cachedResp = CachedURLResponse(response: response, data: data)
        sharedCache.storeCachedResponse(cachedResp, for: req)
        return img
    }
}

struct CachedAsyncImage<Placeholder: View>: View {
    let url: URL?
    var contentMode: ContentMode = .fit
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var uiImage: UIImage?

    var body: some View {
        Group {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                uiImage = nil
                return
            }
            uiImage = await ImageLoader.loadImage(from: url)
        }
    }
}

struct CourtBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark ? Color(hex: "0A0D14") : Color(hex: "EEF2F7"))
                .ignoresSafeArea()

            Circle()
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.20 : 0.14))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: -130, y: -260)

            Circle()
                .fill(Color.blue.opacity(colorScheme == .dark ? 0.22 : 0.12))
                .frame(width: 320, height: 320)
                .blur(radius: 100)
                .offset(x: 150, y: 240)
        }
        .allowsHitTesting(false)
    }
}

struct TeamLogoView: View {
    let url: URL?
    let abbreviation: String
    var size: CGFloat = 36

    var body: some View {
        CachedAsyncImage(url: url, contentMode: .fit) {
            Circle()
                .fill(TeamDirectory.accentColor(for: abbreviation).gradient)
                .overlay {
                    Text(abbreviation.prefix(3))
                        .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
        }
        .frame(width: size, height: size)
    }
}

extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 22,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let baseGlass: Glass = {
            var g = Glass.regular
            if let tint {
                g = g.tint(tint)
            }
            if interactive {
                g = g.interactive()
            }
            return g
        }()
        return self.glassEffect(baseGlass, in: .rect(cornerRadius: cornerRadius))
    }

    func liquidGlassPill(
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        let baseGlass: Glass = {
            var g = Glass.regular
            if let tint {
                g = g.tint(tint)
            }
            if interactive {
                g = g.interactive()
            }
            return g
        }()
        return self.glassEffect(baseGlass, in: .capsule)
    }
}
