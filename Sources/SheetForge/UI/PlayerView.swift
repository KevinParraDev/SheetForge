import SwiftUI

// Los frames alineados por su pivote: si el personaje "baila", el pivote está mal
struct PlayerView: View {
    @ObservedObject var model: ForgeModel

    var body: some View {
        Card(title: "Animación", icon: "play.rectangle.fill", trailing: AnyView(frameCounter)) {
            if let result = model.result, result.error == nil, !result.frames.isEmpty {
                VStack(spacing: 12) {
                    stage(result)
                        .frame(height: 230)
                    controls
                    FilmStrip(model: model, frames: result.frames)
                }
            } else {
                Text("Sin frames")
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 230)
            }
        }
    }

    private var frameCounter: some View {
        let n = model.result?.frames.count ?? 0
        return Text(verbatim: n > 0 ? "\(model.playhead + 1) / \(n)" : "")
            .font(.system(size: 11, weight: .bold).monospacedDigit())
            .foregroundStyle(Theme.accent)
    }

    private func stage(_ result: PackResult) -> some View {
        // Extensión de todos los frames respecto al pivote, para que la escala no cambie entre frames
        var left = 0.0, right = 0.0, up = 0.0, down = 0.0
        for f in result.frames {
            left = max(left, f.pivotX * Double(f.dest.w))
            right = max(right, (1 - f.pivotX) * Double(f.dest.w))
            down = max(down, f.pivotY * Double(f.dest.h))
            up = max(up, (1 - f.pivotY) * Double(f.dest.h))
        }

        let index = min(model.playhead, result.frames.count - 1)
        let previous = (index - 1 + result.frames.count) % result.frames.count

        return GeometryReader { geo in
            let size = geo.size
            let s = min(6, min(size.width / max(left + right, 1), size.height / max(up + down, 1)) * 0.82)
            let anchor = CGPoint(x: size.width / 2 + (left - right) * s / 2, y: size.height / 2 + (up - down) * s / 2)

            ZStack(alignment: .topLeading) {
                Checkerboard()
                    .opacity(0.55)

                // Suelo y cruz del pivote
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Theme.accent.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size.width, height: 1)
                    .offset(y: anchor.y)
                    .shadow(color: Theme.accent, radius: 4)

                if model.onionSkin && result.frames.count > 1 {
                    sprite(result.frames[previous], anchor: anchor, scale: s)
                        .opacity(0.28)
                        .colorMultiply(Theme.accent2)
                }

                sprite(result.frames[index], anchor: anchor, scale: s)

                Circle()
                    .fill(Theme.danger)
                    .frame(width: 7, height: 7)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.2))
                    .shadow(color: Theme.danger, radius: 5)
                    .position(anchor)
            }
            .frame(width: size.width, height: size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func sprite(_ f: PackedFrame, anchor: CGPoint, scale s: CGFloat) -> some View {
        let w = CGFloat(f.dest.w) * s, h = CGFloat(f.dest.h) * s
        return Group {
            if let image = f.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(s >= 2 ? .none : .high)
                    .frame(width: w, height: h)
                    .offset(x: anchor.x - f.pivotX * w, y: anchor.y - (1 - f.pivotY) * h)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            IconButton(symbol: "backward.frame.fill", size: 30, help: "Frame anterior (⌘[)") { model.step(-1) }

            Button {
                withAnimation(Theme.spring) { model.isPlaying.toggle() }
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(Color(hex: 0x0B0D1C))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.gradient))
                    .shadow(color: Theme.accent.opacity(0.55), radius: 10)
            }
            .buttonStyle(.plain)
            .help("Reproducir / pausa (⌘P)")

            IconButton(symbol: "forward.frame.fill", size: 30, help: "Frame siguiente (⌘])") { model.step(1) }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(Int(model.fps)) fps")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                Slider(value: $model.fps, in: 1...60, step: 1)
                    .controlSize(.mini)
                    .tint(Theme.accent)
            }

            IconButton(symbol: "arrow.left.arrow.right", active: model.pingPong, help: "Ida y vuelta") {
                withAnimation(Theme.spring) { model.pingPong.toggle() }
            }
            IconButton(symbol: "square.on.square.dashed", active: model.onionSkin, help: "Papel cebolla (frame anterior)") {
                withAnimation(Theme.spring) { model.onionSkin.toggle() }
            }
        }
    }
}

struct FilmStrip: View {
    @ObservedObject var model: ForgeModel
    let frames: [PackedFrame]
    @State private var dropTarget: UUID?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(frames.enumerated()), id: \.element.source.id) { i, f in
                        thumbnail(f, index: i)
                            .id(f.source.id)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
            .onChange(of: model.playhead) { _, i in
                guard i < frames.count else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(frames[i].source.id, anchor: .center) }
            }
        }
        .frame(height: 62)
    }

    private func thumbnail(_ f: PackedFrame, index: Int) -> some View {
        let current = index == model.playhead
        return ZStack(alignment: .bottomTrailing) {
            Checkerboard().opacity(0.5)
            if let image = f.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fit)
                    .padding(3)
            }
            Text(verbatim: "\(index)")
                .font(.system(size: 8.5, weight: .heavy).monospacedDigit())
                .foregroundStyle(current ? Color(hex: 0x0B0D1C) : Theme.text.opacity(0.8))
                .padding(.horizontal, 3)
                .background(Capsule().fill(current ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.black.opacity(0.5))))
                .padding(2)
        }
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(current ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.stroke), lineWidth: current ? 2 : 1)
        )
        .overlay(alignment: .leading) {
            if dropTarget == f.source.id {
                Capsule().fill(Theme.accent).frame(width: 3).offset(x: -5).shadow(color: Theme.accent, radius: 4)
            }
        }
        .scaleEffect(current ? 1.08 : 1)
        .shadow(color: current ? Theme.accent.opacity(0.5) : .clear, radius: 6)
        .animation(Theme.spring, value: current)
        .onTapGesture { model.select(index) }
        .draggable(f.source.id.uuidString) {
            if let image = f.image {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fit).frame(width: 56, height: 56)
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let id = UUID(uuidString: raw) else { return false }
            withAnimation(Theme.layoutSpring) { model.moveFrame(id, before: f.source.id) }
            return true
        } isTargeted: { inside in
            withAnimation(Theme.spring) {
                if inside { dropTarget = f.source.id } else if dropTarget == f.source.id { dropTarget = nil }
            }
        }
        .help("\(f.source.path) · arrastra para reordenar")
    }
}
