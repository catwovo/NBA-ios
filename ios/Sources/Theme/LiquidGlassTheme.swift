import SwiftUI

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
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFit()
            default:
                Circle()
                    .fill(TeamDirectory.accentColor(for: abbreviation).gradient)
                    .overlay {
                        Text(abbreviation.prefix(3))
                            .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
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
