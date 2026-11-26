import SwiftUI

// Selector en forma de pastillas; la opción elegida se desliza con un resorte
struct PillPicker<T: Hashable>: View {
    @Binding var selection: T
    let options: [(value: T, label: String)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Text(option.label)
                    .font(.system(size: 11.5, weight: selected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(selected ? Color(hex: 0x0B0D1C) : Theme.text.opacity(0.75))
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Theme.gradient)
                                .shadow(color: Theme.accent.opacity(0.45), radius: 8)
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(Theme.spring) { selection = option.value }
                    }
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.black.opacity(0.28)))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}

// Número con botones - y +
struct NumberStepper: View {
    let title: String
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...9999
    var step = 1
    var suffix = ""

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text.opacity(0.9))
            Spacer(minLength: 6)
            HStack(spacing: 0) {
                stepButton("minus") { value = max(range.lowerBound, value - step) }
                TextField("", value: Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) }),
                          format: .number.grouping(.never))
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .frame(width: 50)
                if !suffix.isEmpty {
                    Text(suffix).font(.system(size: 10.5)).foregroundStyle(Theme.muted).padding(.trailing, 2)
                }
                stepButton("plus") { value = min(range.upperBound, value + step) }
            }
            .padding(2)
            .background(Capsule().fill(Color.black.opacity(0.28)))
            .overlay(Capsule().strokeBorder(Theme.stroke))
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        HoverCircleButton(symbol: symbol, action: action)
    }
}

struct HoverCircleButton: View {
    let symbol: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(hover ? Theme.accent : Theme.text.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(Circle().fill(hover ? Theme.accent.opacity(0.15) : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(Theme.spring, value: hover)
    }
}

// Interruptor con relleno degradado
struct NeonToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text.opacity(0.9))
            Spacer()
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.black.opacity(0.35)))
                    .overlay(Capsule().strokeBorder(Theme.stroke))
                    .frame(width: 36, height: 20)
                    .shadow(color: configuration.isOn ? Theme.accent.opacity(0.45) : .clear, radius: 6)
                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .padding(2)
                    .shadow(radius: 1.5)
            }
            .onTapGesture { withAnimation(Theme.spring) { configuration.isOn.toggle() } }
        }
    }
}

// Menú desplegable con aspecto de la app
struct Dropdown<T: Hashable>: View {
    let title: String
    @Binding var selection: T
    let options: [(value: T, label: String)]

    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text.opacity(0.9))
            Spacer(minLength: 6)
            Menu {
                ForEach(options, id: \.value) { option in
                    Button {
                        withAnimation(Theme.spring) { selection = option.value }
                    } label: {
                        if option.value == selection { Label(option.label, systemImage: "checkmark") } else { Text(option.label) }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(options.first { $0.value == selection }?.label ?? "")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.black.opacity(0.28)))
                .overlay(Capsule().strokeBorder(Theme.stroke))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }
}

// Pivote: cuadrícula 3x3 de presets y un punto que se puede arrastrar (personalizado)
struct PivotPicker: View {
    @Binding var settings: PackSettings

    private let grid: [[PivotPreset]] = [
        [.topLeft, .topCenter, .topRight],
        [.leftCenter, .center, .rightCenter],
        [.bottomLeft, .bottomCenter, .bottomRight],
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            GeometryReader { geo in
                let size = geo.size
                let (px, py) = settings.pivotPoint
                let inset: CGFloat = 12
                let box = CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2)

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.3))
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Theme.accent.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(width: box.width, height: box.height)
                        .offset(x: box.minX, y: box.minY)

                    ForEach(0..<3, id: \.self) { row in
                        ForEach(0..<3, id: \.self) { col in
                            let preset = grid[row][col]
                            Circle()
                                .fill(Theme.text.opacity(settings.pivot == preset ? 0 : 0.25))
                                .frame(width: 7, height: 7)
                                .position(x: box.minX + box.width * CGFloat(col) / 2, y: box.minY + box.height * CGFloat(row) / 2)
                        }
                    }

                    // El pivote actual
                    Circle()
                        .fill(Theme.gradient)
                        .frame(width: 14, height: 14)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                        .shadow(color: Theme.accent.opacity(0.8), radius: 8)
                        .position(x: box.minX + box.width * px, y: box.minY + box.height * (1 - py))
                        .animation(Theme.spring, value: settings.pivotX)
                        .animation(Theme.spring, value: settings.pivot)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let x = min(max((g.location.x - box.minX) / box.width, 0), 1)
                    let y = min(max(1 - (g.location.y - box.minY) / box.height, 0), 1)
                    // Se pega a los presets si está cerca
                    if let snap = PivotPreset.allCases.first(where: { p in
                        guard let pt = p.point else { return false }
                        return abs(pt.0 - x) < 0.07 && abs(pt.1 - y) < 0.07
                    }) {
                        settings.pivot = snap
                    } else {
                        settings.pivot = .custom
                        settings.pivotX = (x * 1000).rounded() / 1000
                        settings.pivotY = (y * 1000).rounded() / 1000
                    }
                })
            }
            .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: 8) {
                Text(settings.pivot.label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                let (px, py) = settings.pivotPoint
                Text(verbatim: String(format: "X %.2f   Y %.2f", px, py))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                Text("Toca un punto o arrastra para un pivote libre")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Abajo centro") { withAnimation(Theme.spring) { settings.pivot = .bottomCenter } }
                    .buttonStyle(GhostButtonStyle())
            }
        }
    }
}
