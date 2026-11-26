import SwiftUI

struct SettingsSidebar: View {
    @ObservedObject var model: ForgeModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                orderCard
                layoutCard
                canvasCard
                pivotCard
                unityCard
            }
            .padding(.bottom, 8)
        }
    }

    private var s: Binding<PackSettings> { $model.settings }

    private var orderCard: some View {
        Card(title: "Orden", icon: "arrow.up.arrow.down") {
            Dropdown(title: "Ordenar", selection: s.sort, options: [
                (.natural, "Natural"),
                (.alphabetical, "Alfabético"),
                (.zipOrder, "Como en el zip"),
                (.manual, "Manual"),
            ])
            Toggle("Invertir", isOn: s.reverse)
                .toggleStyle(NeonToggleStyle())
                .disabled(model.settings.sort == .manual)
                .opacity(model.settings.sort == .manual ? 0.4 : 1)
            Text(model.settings.sort == .manual
                 ? "Arrastra las miniaturas de la tira de frames para reordenar"
                 : model.settings.sort == .natural ? "frame_2 va antes que frame_10" : "Arrastra miniaturas para ordenar a mano")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)
        }
    }

    private var layoutCard: some View {
        Card(title: "Distribución", icon: "square.grid.2x2") {
            PillPicker(selection: s.layout, options: [(.grid, "Cuadrícula"), (.packed, "Empaquetado")])

            if model.settings.layout == .grid {
                PillPicker(selection: s.gridMode, options: [(.auto, "Auto"), (.columns, "Columnas"), (.rows, "Filas")])
                    .transition(.opacity.combined(with: .move(edge: .top)))
                if model.settings.gridMode != .auto {
                    NumberStepper(title: model.settings.gridMode == .columns ? "Columnas" : "Filas",
                                  value: s.gridCount, range: 1...512)
                        .transition(.opacity)
                }
            }

            Divider().overlay(Theme.stroke)

            Text("Recorte de transparencia")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text.opacity(0.9))
            PillPicker(selection: s.trim, options: [(.none, "Ninguno"), (.perFrame, "Por frame"), (.uniform, "Común")])
        }
        .animation(Theme.spring, value: model.settings.layout)
        .animation(Theme.spring, value: model.settings.gridMode)
    }

    private var canvasCard: some View {
        Card(title: "Lienzo", icon: "square.dashed") {
            PillPicker(selection: s.sizeMode, options: [(.auto, "Ajustar"), (.fixed, "Tamaño fijo")])

            if model.settings.sizeMode == .auto {
                Dropdown(title: "Máximo", selection: s.maxSize,
                         options: PackSettings.powerOfTwoSizes.map { ($0, "\($0) px") })
                Toggle("Potencias de 2", isOn: s.powerOfTwo)
                    .toggleStyle(NeonToggleStyle())
            } else {
                sizeRow("Ancho", value: s.fixedWidth)
                sizeRow("Alto", value: s.fixedHeight)
            }

            Divider().overlay(Theme.stroke)

            NumberStepper(title: "Margen exterior", value: s.margin, range: 0...512, suffix: "px")
            NumberStepper(title: "Padding", value: s.padding, range: 0...256, suffix: "px")
        }
        .animation(Theme.spring, value: model.settings.sizeMode)
    }

    private func sizeRow(_ title: String, value: Binding<Int>) -> some View {
        HStack(spacing: 6) {
            NumberStepper(title: title, value: value, range: 1...16384, step: 32)
            Menu {
                ForEach(PackSettings.powerOfTwoSizes, id: \.self) { size in
                    Button("\(size)") { value.wrappedValue = size }
                }
            } label: {
                Text("2ⁿ")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Potencias de 2")
        }
    }

    private var pivotCard: some View {
        Card(title: "Pivote", icon: "scope") {
            PivotPicker(settings: s)
        }
    }

    private var unityCard: some View {
        Card(title: "Unity", icon: "cube") {
            HStack {
                Text("Pixels Per Unit")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.text.opacity(0.9))
                Spacer()
                TextField("", value: s.ppu, format: .number)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .frame(width: 64)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.28)))
                    .overlay(Capsule().strokeBorder(Theme.stroke))
            }
            Text("Filtro")
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text.opacity(0.9))
            PillPicker(selection: s.filter, options: [(.point, "Point"), (.bilinear, "Bilinear"), (.trilinear, "Trilinear")])
            Dropdown(title: "Compresión", selection: s.compression,
                     options: CompressionOption.allCases.map { ($0, $0.label) })
        }
    }
}
