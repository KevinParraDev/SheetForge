import SwiftUI

struct MainView: View {
    @ObservedObject var model: ForgeModel
    @State private var dropTargeted = false

    var body: some View {
        ZStack {
            AnimatedBackground()

            VStack(spacing: 0) {
                HeaderBar(model: model)

                ZStack {
                    if model.frames.isEmpty {
                        DropZone(model: model, targeted: dropTargeted)
                            .padding(.horizontal, 22)
                            .padding(.bottom, 22)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97)),
                                                    removal: .opacity.combined(with: .scale(scale: 1.03))))
                    } else {
                        workspace
                            .transition(.opacity.combined(with: .offset(y: 24)))
                    }
                }
                .animation(Theme.layoutSpring, value: model.frames.isEmpty)
            }

            if model.isLoading { LoadingOverlay() }

            if dropTargeted && !model.frames.isEmpty { DropHighlight() }

            ToastView(model: model)
        }
        .frame(minWidth: 1180, minHeight: 740)
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            model.open(urls)
            return true
        } isTargeted: { targeted in
            withAnimation(Theme.spring) { dropTargeted = targeted }
        }
    }

    private var workspace: some View {
        HStack(alignment: .top, spacing: 14) {
            SettingsSidebar(model: model)
                .frame(width: 300)

            AtlasView(model: model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 14) {
                PlayerView(model: model)
                ExportPanel(model: model)
            }
            .frame(width: 340)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

// MARK: - Cabecera

struct HeaderBar: View {
    @ObservedObject var model: ForgeModel

    var body: some View {
        HStack(spacing: 14) {
            Logo()

            VStack(alignment: .leading, spacing: 1) {
                Text("SheetForge")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.text)
                Text("Frames → spritesheet para Unity")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.muted)
            }

            if !model.sources.isEmpty {
                sourceChip
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            Spacer()

            if let r = model.result, r.error == nil {
                HStack(spacing: 8) {
                    Chip(text: "\(r.width) × \(r.height)", icon: "square.dashed", color: Theme.accent)
                    Chip(text: "\(r.frames.count) frames", icon: "film.stack", color: Theme.accent2)
                    EfficiencyRing(value: r.efficiency)
                }
                .transition(.opacity)
            }

            Button {
                model.showOpenPanel()
            } label: {
                Label("Abrir", systemImage: "plus")
            }
            .buttonStyle(GhostButtonStyle())
        }
        .padding(.leading, 84)   // deja sitio a los botones de la ventana
        .padding(.trailing, 18)
        .frame(height: 60)
        .background(WindowDragArea())
        .animation(Theme.spring, value: model.sources)
    }

    private var sourceChip: some View {
        HStack(spacing: 8) {
            Image(systemName: model.sourceKind == .zip ? "doc.zipper" : model.sourceKind == .folder ? "folder.fill" : "photo.stack")
                .foregroundStyle(Theme.gradient)
            Text(verbatim: model.sourceTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 220, alignment: .leading)
            Text(verbatim: "\(model.frames.count)")
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .foregroundStyle(Color(hex: 0x0B0D1C))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Theme.gradient))
            IconButton(symbol: "arrow.clockwise", size: 22, help: "Recargar (⌘R): vuelve a leer los archivos") { model.reload() }
            IconButton(symbol: "xmark", size: 22, help: "Cerrar") { model.close() }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}

struct Logo: View {
    @State private var glow = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.gradient)
                .frame(width: 34, height: 34)
                .shadow(color: Theme.accent.opacity(glow ? 0.7 : 0.35), radius: glow ? 14 : 8)
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color(hex: 0x0B0D1C))
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

struct EfficiencyRing: View {
    let value: Double

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(Theme.stroke, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: value)
                    .stroke(Theme.gradient, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 16, height: 16)
            .animation(Theme.layoutSpring, value: value)
            Text(verbatim: "\(Int((value * 100).rounded())) %")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.text.opacity(0.85))
                .contentTransition(.numericText())
                .animation(Theme.spring, value: Int(value * 100))
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .help("Parte del lienzo ocupada por los frames")
    }
}

// Con la barra de título oculta, arrastrar la cabecera mueve la ventana
struct WindowDragArea: View {
    var body: some View {
        if #available(macOS 15.0, *) {
            Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture())
        } else {
            Color.clear
        }
    }
}

// MARK: - Zona para soltar (sin frames cargados)

struct DropZone: View {
    @ObservedObject var model: ForgeModel
    let targeted: Bool
    @State private var phase: CGFloat = 0
    @State private var bob = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Theme.surface.opacity(targeted ? 2.2 : 1))
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(targeted ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.accent.opacity(0.35)),
                              style: StrokeStyle(lineWidth: targeted ? 3 : 2, dash: [12, 9], dashPhase: phase))
                .shadow(color: Theme.accent.opacity(targeted ? 0.5 : 0), radius: 24)

            VStack(spacing: 22) {
                FannedCards(spread: targeted ? 1.6 : 1)
                    .offset(y: bob ? -6 : 6)

                VStack(spacing: 8) {
                    Text(targeted ? "¡Suéltalos!" : "Suelta tus frames aquí")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.text)
                        .contentTransition(.opacity)
                    Text("Un .zip, una carpeta o varias imágenes (PNG, JPG, TGA, PSD…)")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                }

                Button {
                    model.showOpenPanel()
                } label: {
                    Label("Elegir archivos…", systemImage: "folder.badge.plus")
                }
                .buttonStyle(GlowButtonStyle(compact: true))
                .controlSize(.large)

                HStack(spacing: 18) {
                    hint("arrow.up.arrow.down", "Orden natural: frame_2 antes de frame_10")
                    hint("scissors", "Recorte de transparencia")
                    hint("scope", "Pivote listo para Unity")
                }
                .padding(.top, 8)
            }
            .scaleEffect(targeted ? 1.04 : 1)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = -42 }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { bob = true }
        }
        .animation(Theme.spring, value: targeted)
    }

    private func hint(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 11.5))
            .foregroundStyle(Theme.muted)
    }
}

// Tres "frames" en abanico
struct FannedCards: View {
    let spread: CGFloat

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let angle = Double(i - 1) * 12 * spread
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.85 - Double(i) * 0.15), Theme.accent2.opacity(0.9)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 74, height: 92)
                    .overlay(
                        Image(systemName: ["flame.fill", "sparkles", "hare.fill"][i])
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.9))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                    .shadow(color: Theme.accent2.opacity(0.4), radius: 14, y: 6)
                    .rotationEffect(.degrees(angle), anchor: .bottom)
                    .offset(x: CGFloat(i - 1) * 44 * spread)
            }
        }
        .frame(height: 120)
        .animation(Theme.spring, value: spread)
    }
}

struct DropHighlight: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Theme.gradient, lineWidth: 3)
                .shadow(color: Theme.accent.opacity(0.6), radius: 20)
                .padding(10)
            VStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down.on.square.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.gradient)
                Text("Suelta para cargar estos frames")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.text)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

struct LoadingOverlay: View {
    @State private var spin = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                Circle()
                    .trim(from: 0.1, to: 0.8)
                    .stroke(Theme.gradient, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 42, height: 42)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .shadow(color: Theme.accent.opacity(0.6), radius: 10)
                Text("Leyendo frames…")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
            }
            .padding(28)
            .background(GlassBackground(corner: 20))
        }
        .onAppear {
            withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true }
        }
        .transition(.opacity)
    }
}

struct ToastView: View {
    @ObservedObject var model: ForgeModel

    var body: some View {
        VStack {
            if let toast = model.toast {
                let (icon, color): (String, Color) = {
                    switch toast.kind {
                    case .info: return ("info.circle.fill", Theme.accent)
                    case .success: return ("checkmark.circle.fill", Theme.good)
                    case .warning: return ("exclamationmark.triangle.fill", Theme.warn)
                    case .error: return ("xmark.octagon.fill", Theme.danger)
                    }
                }()

                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                        .font(.system(size: 15, weight: .bold))
                    Text(verbatim: toast.text)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Capsule().fill(Color(hex: 0x1A1E3D).opacity(0.95)))
                .overlay(Capsule().strokeBorder(color.opacity(0.5)))
                .shadow(color: color.opacity(0.35), radius: 16, y: 4)
                .onTapGesture { withAnimation(Theme.spring) { model.toast = nil } }
                .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                .id(toast.id)
            }
            Spacer()
        }
        .padding(.top, 14)
        .animation(Theme.spring, value: model.toast)
    }
}
