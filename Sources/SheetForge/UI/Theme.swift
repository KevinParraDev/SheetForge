import SwiftUI

// Todos los colores y formas de la app salen de aquí
enum Theme {
    static let bgTop = Color(hex: 0x0B0D1C)
    static let bgBottom = Color(hex: 0x141834)
    static let surface = Color.white.opacity(0.045)
    static let surfaceHi = Color.white.opacity(0.085)
    static let stroke = Color.white.opacity(0.09)
    static let text = Color(hex: 0xEEF0FF)
    static let muted = Color(hex: 0x8B91BA)
    static let accent = Color(hex: 0x38E1FF)
    static let accent2 = Color(hex: 0x9B6BFF)
    static let good = Color(hex: 0x3DF5A6)
    static let warn = Color(hex: 0xFFB547)
    static let danger = Color(hex: 0xFF5C7A)

    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.78)
    static let layoutSpring = Animation.spring(response: 0.55, dampingFraction: 0.8)
    static let corner: CGFloat = 16
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

// MARK: - Fondo con manchas de luz que se mueven despacio

struct AnimatedBackground: View {
    @State private var drift = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)

            // Degradados radiales en vez de círculos desenfocados: mismo efecto, más baratos
            RadialGradient(colors: [Theme.accent2.opacity(0.30), .clear], center: .center, startRadius: 0, endRadius: 420)
                .frame(width: 900, height: 900)
                .offset(x: drift ? -260 : -120, y: drift ? -180 : -280)

            RadialGradient(colors: [Theme.accent.opacity(0.20), .clear], center: .center, startRadius: 0, endRadius: 400)
                .frame(width: 860, height: 860)
                .offset(x: drift ? 380 : 240, y: drift ? 300 : 180)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

// MARK: - Tarjeta

struct Card<Content: View>: View {
    let title: String
    let icon: String
    var trailing: AnyView? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.gradient)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Theme.accent.opacity(0.12)))
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.muted)
                Spacer()
                trailing
            }
            content
        }
        .padding(14)
        .background(GlassBackground())
    }
}

struct GlassBackground: View {
    var corner: CGFloat = Theme.corner

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Theme.surface)
            .background(.ultraThinMaterial.opacity(0.35), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.03)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }
}

// MARK: - Botones

struct GlowButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        GlowButtonBody(configuration: configuration, compact: compact)
    }

    private struct GlowButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let compact: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: compact ? 12 : 14, weight: .bold))
                .foregroundStyle(Color(hex: 0x0B0D1C))
                .padding(.horizontal, compact ? 12 : 18)
                .padding(.vertical, compact ? 6 : 11)
                .frame(maxWidth: compact ? nil : .infinity)
                .background(Capsule().fill(Theme.gradient))
                .overlay(Capsule().fill(Color.white.opacity(hover ? 0.14 : 0)))
                .shadow(color: Theme.accent.opacity(enabled ? (hover ? 0.6 : 0.35) : 0), radius: hover ? 16 : 10)
                .scaleEffect(configuration.isPressed ? 0.96 : (hover ? 1.015 : 1))
                .opacity(enabled ? 1 : 0.35)
                .animation(Theme.spring, value: hover)
                .animation(Theme.spring, value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GhostBody(configuration: configuration)
    }

    private struct GhostBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(hover ? Theme.surfaceHi.opacity(1.6) : Theme.surfaceHi))
                .overlay(Capsule().strokeBorder(Theme.stroke))
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .opacity(enabled ? 1 : 0.4)
                .animation(Theme.spring, value: hover)
                .animation(Theme.spring, value: configuration.isPressed)
                .onHover { hover = $0 }
        }
    }
}

struct IconButton: View {
    let symbol: String
    var size: CGFloat = 28
    var active = false
    var help: String = ""
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.43, weight: .semibold))
                .foregroundStyle(active ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.text.opacity(hover ? 1 : 0.8)))
                .frame(width: size, height: size)
                .background(Circle().fill(hover || active ? Theme.surfaceHi : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
        .animation(Theme.spring, value: hover)
    }
}

// Etiqueta pequeña con icono
struct Chip: View {
    let text: String
    var icon: String? = nil
    var color: Color = Theme.muted

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(verbatim: text).font(.system(size: 11, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.12)))
        .overlay(Capsule().strokeBorder(color.opacity(0.25)))
    }
}

// Damero de fondo para ver la transparencia
struct Checkerboard: View {
    var dark = true

    static func tile(dark: Bool) -> Image {
        let size = 16
        var px = [UInt8](repeating: 0, count: size * size * 4)
        let (a, b): (UInt8, UInt8) = dark ? (38, 30) : (205, 160)
        for y in 0..<size {
            for x in 0..<size {
                let v = ((x / 8 + y / 8) % 2 == 0) ? a : b
                let i = (y * size + x) * 4
                px[i] = v; px[i + 1] = v; px[i + 2] = v + (dark ? 6 : 0); px[i + 3] = 255
            }
        }
        return Image(decorative: SheetWriter.makeImage(px, width: size, height: size)!, scale: 1)
    }

    static let darkTile = tile(dark: true)
    static let lightTile = tile(dark: false)

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .tiledImage(dark ? Self.darkTile : Self.lightTile))
        }
    }
}
