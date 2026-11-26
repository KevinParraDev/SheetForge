import SwiftUI

struct AtlasView: View {
    @ObservedObject var model: ForgeModel
    @State private var zoom: CGFloat = 1
    @State private var zoomAtGestureStart: CGFloat = 1
    @State private var fit = true
    @State private var showGuides = true
    @State private var hovered: UUID?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))

            if let result = model.result {
                if let error = result.error {
                    ErrorBadge(text: error)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    canvas(result)
                }
            }

            VStack {
                HStack {
                    Label("Atlas", systemImage: "square.grid.3x3")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if let info = hoveredInfo {
                        Chip(text: info, icon: "cursorarrow.rays", color: Theme.text)
                            .transition(.opacity)
                    }
                }
                Spacer()
                toolbar
            }
            .padding(14)
            .animation(Theme.spring, value: hovered)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var hoveredInfo: String? {
        guard let hovered, let frames = model.result?.frames,
              let i = frames.firstIndex(where: { $0.source.id == hovered }) else { return nil }
        let f = frames[i]
        return "\(f.name) · \(f.dest.w)×\(f.dest.h) · \(f.source.path)"
    }

    private func canvas(_ result: PackResult) -> some View {
        GeometryReader { geo in
            let w = CGFloat(result.width), h = CGFloat(result.height)
            let fitScale = min(4, min((geo.size.width - 90) / w, (geo.size.height - 130) / h))
            let s = max(0.02, fit ? fitScale : zoom)

            ScrollView([.horizontal, .vertical], showsIndicators: true) {
                ZStack(alignment: .topLeading) {
                    Checkerboard()
                    ForEach(Array(result.frames.enumerated()), id: \.element.source.id) { i, f in
                        FrameTile(frame: f, index: i, scale: s, showGuides: showGuides,
                                  isCurrent: i == model.playhead, isHovered: hovered == f.source.id)
                            .offset(x: CGFloat(f.dest.x) * s, y: CGFloat(f.dest.y) * s)
                            .onHover { inside in
                                if inside { hovered = f.source.id } else if hovered == f.source.id { hovered = nil }
                            }
                            .onTapGesture { model.select(i) }
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
                .frame(width: w * s, height: h * s, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.accent.opacity(0.4), lineWidth: 1))
                .shadow(color: Theme.accent.opacity(0.18), radius: 28)
                .animation(Theme.layoutSpring, value: result.signature)
                .padding(.horizontal, 45)
                .padding(.vertical, 60)
                .frame(minWidth: geo.size.width, minHeight: geo.size.height)
            }
            .scrollDisabled(fit)
            .gesture(MagnifyGesture()
                .onChanged { value in
                    if fit { zoom = fitScale; zoomAtGestureStart = fitScale; fit = false }
                    zoom = min(16, max(0.05, zoomAtGestureStart * value.magnification))
                }
                .onEnded { _ in zoomAtGestureStart = zoom })
            .onChange(of: fit) { _, isFit in
                if !isFit && zoom <= 0.02 { zoom = fitScale }
                zoomAtGestureStart = isFit ? fitScale : zoom
            }
            .background(Color.clear.onAppear { zoom = fitScale })
        }
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            IconButton(symbol: "minus.magnifyingglass", help: "Alejar") { setZoom(zoom / 1.4) }
            Text(fit ? "Ajustado" : "\(Int(zoom * 100)) %")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.text.opacity(0.85))
                .frame(width: 62)
                .contentTransition(.numericText())
            IconButton(symbol: "plus.magnifyingglass", help: "Acercar") { setZoom(zoom * 1.4) }
            Divider().frame(height: 16).overlay(Theme.stroke)
            IconButton(symbol: "arrow.up.left.and.down.right.magnifyingglass", active: fit, help: "Ajustar a la ventana") {
                withAnimation(Theme.layoutSpring) { fit = true }
            }
            IconButton(symbol: "1.magnifyingglass", help: "Tamaño real (100 %)") { setZoom(1) }
            Divider().frame(height: 16).overlay(Theme.stroke)
            IconButton(symbol: "scope", active: showGuides, help: "Mostrar rects y pivotes") {
                withAnimation(Theme.spring) { showGuides.toggle() }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color(hex: 0x14183A).opacity(0.92)))
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
    }

    private func setZoom(_ value: CGFloat) {
        withAnimation(Theme.layoutSpring) {
            zoom = min(16, max(0.05, value))
            zoomAtGestureStart = zoom
            fit = false
        }
    }
}

struct FrameTile: View {
    let frame: PackedFrame
    let index: Int
    let scale: CGFloat
    let showGuides: Bool
    let isCurrent: Bool
    let isHovered: Bool

    var body: some View {
        let w = CGFloat(frame.dest.w) * scale, h = CGFloat(frame.dest.h) * scale

        ZStack(alignment: .topLeading) {
            if let image = frame.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(scale >= 2 ? .none : .high)
                    .frame(width: w, height: h)
            }

            if showGuides || isCurrent || isHovered {
                Rectangle()
                    .strokeBorder(isCurrent ? AnyShapeStyle(Theme.gradient)
                                  : AnyShapeStyle(isHovered ? Color.white.opacity(0.9) : Theme.accent.opacity(0.35)),
                                  lineWidth: isCurrent ? 2 : 1)
                    .frame(width: w, height: h)
            }

            if showGuides {
                Circle()
                    .fill(Theme.danger)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.2))
                    .frame(width: 7, height: 7)
                    .position(x: frame.pivotX * w, y: (1 - frame.pivotY) * h)

                if w > 34 && h > 22 {
                    Text(verbatim: "\(index)")
                        .font(.system(size: 9, weight: .heavy).monospacedDigit())
                        .foregroundStyle(isCurrent ? Color(hex: 0x0B0D1C) : Theme.accent)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(isCurrent ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.black.opacity(0.55))))
                        .padding(3)
                }
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .background(isHovered ? Color.white.opacity(0.06) : Color.clear)
        .shadow(color: isCurrent ? Theme.accent.opacity(0.75) : .clear, radius: 10)
        .zIndex(isCurrent || isHovered ? 1 : 0)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.12), value: isCurrent)
    }
}

struct ErrorBadge: View {
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Theme.warn)
                .shadow(color: Theme.warn.opacity(0.5), radius: 12)
            Text(verbatim: text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("Cambia el tamaño del lienzo, el máximo o activa el recorte")
                .font(.system(size: 12))
                .foregroundStyle(Theme.muted)
        }
        .padding(26)
        .background(GlassBackground(corner: 20))
    }
}
