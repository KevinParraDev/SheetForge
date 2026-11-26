import SwiftUI

struct ExportPanel: View {
    @ObservedObject var model: ForgeModel

    var body: some View {
        Card(title: "Exportar", icon: "square.and.arrow.down.fill") {
            destination
            importerRow
            Divider().overlay(Theme.stroke)
            nameField
            saveButton
        }
    }

    private var destination: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill")
                .font(.system(size: 15))
                .foregroundStyle(Theme.gradient)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.12)))

            VStack(alignment: .leading, spacing: 2) {
                if let project = model.unityProject {
                    HStack(spacing: 5) {
                        Image(systemName: "cube.fill").font(.system(size: 9))
                        Text(verbatim: project.name).font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Theme.good)
                    Text(verbatim: project.assetPath)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.head)
                } else if let dest = model.destination {
                    Text("Fuera de un proyecto Unity")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.warn)
                    Text(verbatim: dest.path)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.head)
                } else {
                    Text("Sin carpeta destino")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.muted)
                    Text("Elige una carpeta dentro de Assets/")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text.opacity(0.8))
                }
            }
            .help(model.destination?.path ?? "")

            Spacer(minLength: 4)
            Button("Cambiar") { model.chooseDestination() }
                .buttonStyle(GhostButtonStyle())
        }
    }

    @ViewBuilder
    private var importerRow: some View {
        if model.unityProject != nil {
            HStack(spacing: 8) {
                switch model.importerStatus {
                case .checking:
                    ProgressView().controlSize(.mini)
                    Text("Buscando el importador…").foregroundStyle(Theme.muted)
                case .installed(let version, _):
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.good)
                    Text("Importador v\(version) listo: Unity lo cortará solo").foregroundStyle(Theme.text.opacity(0.85))
                case .outdated(let version, _):
                    Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.warn)
                    Text("Importador v\(version) antiguo").foregroundStyle(Theme.text.opacity(0.85))
                    Spacer()
                    Button("Actualizar") { model.installImporter() }.buttonStyle(GlowButtonStyle(compact: true))
                case .missing:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warn)
                    Text("Este proyecto no tiene el importador").foregroundStyle(Theme.text.opacity(0.85))
                    Spacer()
                    Button("Instalar") { model.installImporter() }.buttonStyle(GlowButtonStyle(compact: true))
                case .missingSpritePackage:
                    Image(systemName: "xmark.octagon.fill").foregroundStyle(Theme.danger)
                    Text("Falta el paquete 2D Sprite en el proyecto").foregroundStyle(Theme.text.opacity(0.85))
                }
                if case .installed = model.importerStatus { Spacer() }
                if case .checking = model.importerStatus { Spacer() }
                if case .missingSpritePackage = model.importerStatus { Spacer() }
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.22)))
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                TextField("nombre", text: $model.sheetName)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(".png")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.3)))
            .overlay(Capsule().strokeBorder(Theme.stroke))

            if let count = model.result?.frames.count, count > 0 {
                let name = Packer.sanitizeName(model.sheetName)
                Text(verbatim: "Sprites: \(name)_0 … \(name)_\(count - 1)")
                    .font(.system(size: 10.5).monospaced())
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 6)
            }
        }
    }

    private var saveButton: some View {
        Button {
            model.save()
        } label: {
            HStack(spacing: 8) {
                if model.isSaving {
                    ProgressView().controlSize(.small).tint(Color(hex: 0x0B0D1C))
                } else {
                    Image(systemName: model.justSaved ? "checkmark.circle.fill" : "square.and.arrow.down.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: model.justSaved)
                }
                Text(model.isSaving ? "Guardando…" : model.justSaved ? "¡Guardado!" : "Guardar spritesheet")
                    .contentTransition(.opacity)
            }
        }
        .buttonStyle(GlowButtonStyle())
        .disabled(!model.canSave)
        .help("Guardar (⌘S)")
        .animation(Theme.spring, value: model.justSaved)
        .animation(Theme.spring, value: model.isSaving)
    }
}
