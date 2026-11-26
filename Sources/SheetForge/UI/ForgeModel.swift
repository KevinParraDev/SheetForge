import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct Toast: Identifiable, Equatable {
    enum Kind { case info, success, warning, error }
    let id = UUID()
    let text: String
    let kind: Kind
}

enum SourceKind { case zip, folder, images }

@MainActor
final class ForgeModel: ObservableObject {
    static let shared = ForgeModel()

    private let settingsKey = "settings.v1"
    private let destinationKey = "destination"
    private let fpsKey = "fps"

    // MARK: Estado

    @Published var settings: PackSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(data, forKey: settingsKey) }
            schedulePack()
        }
    }

    @Published var destination: URL? {
        didSet {
            UserDefaults.standard.set(destination?.path, forKey: destinationKey)
            refreshImporterStatus()
        }
    }

    @Published var sheetName = "" {
        didSet { if sheetName != oldValue { schedulePack() } }
    }

    @Published private(set) var frames: [SourceFrame] = []
    @Published private(set) var sources: [URL] = []
    @Published private(set) var result: PackResult?
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var justSaved = false
    @Published private(set) var importerStatus: ImporterStatus = .missing
    @Published var toast: Toast?

    // Reproducción
    @Published var playhead = 0
    @Published var isPlaying = true
    @Published var pingPong = false
    @Published var onionSkin = false
    @Published var fps: Double = 12 {
        didSet { UserDefaults.standard.set(fps, forKey: fpsKey) }
    }

    private var manualOrder: [UUID] = []
    private var packTask: Task<Void, Never>?
    private var playTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var direction = 1
    private var importerCheck = 0

    private init() {
        let defaults = UserDefaults.standard

        if let data = defaults.data(forKey: settingsKey),
           let saved = try? JSONDecoder().decode(PackSettings.self, from: data) {
            settings = saved
        } else {
            settings = PackSettings()
        }

        if let path = defaults.string(forKey: destinationKey) {
            destination = URL(fileURLWithPath: path, isDirectory: true)
        }

        let savedFps = defaults.double(forKey: fpsKey)
        if savedFps > 0 { fps = savedFps }

        refreshImporterStatus()
        startPlayback()
    }

    var orderedFrames: [SourceFrame] {
        Packer.ordered(frames, sort: settings.sort, reverse: settings.reverse, manual: manualOrder)
    }

    var unityProject: UnityProject? { destination.flatMap(UnityProject.containing) }

    var canSave: Bool { (result.map { $0.error == nil } ?? false) && !isSaving && !isLoading }

    var sourceKind: SourceKind {
        if sources.count == 1 {
            if sources[0].pathExtension.lowercased() == "zip" { return .zip }
            if FrameLoader.imageExtensions.contains(sources[0].pathExtension.lowercased()) { return .images }
            return .folder
        }
        return .images
    }

    var sourceTitle: String {
        switch sources.count {
        case 0: return ""
        case 1: return sources[0].lastPathComponent
        default: return "\(sources.count) elementos"
        }
    }

    // MARK: Abrir

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Elige un .zip, una carpeta o varias imágenes"
        panel.allowedContentTypes = [.zip, .folder, .image]
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK, !panel.urls.isEmpty { open(panel.urls) }
    }

    func open(_ urls: [URL], keepName: Bool = false) {
        let usable = urls.filter(FrameLoader.isSupported)
        guard !usable.isEmpty else {
            show("Eso no es un .zip, una carpeta ni una imagen", .error)
            return
        }

        isLoading = true

        Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) { try FrameLoader.load(from: usable) }.value
                withAnimation(Theme.layoutSpring) {
                    frames = loaded
                    sources = usable
                }
                manualOrder = Packer.ordered(loaded, sort: .natural, reverse: false, manual: []).map(\.id)
                if settings.sort == .manual { settings.sort = .natural }
                if !keepName || sheetName.isEmpty {
                    sheetName = Packer.sanitizeName(FrameLoader.suggestedName(for: usable))
                }
                playhead = 0
                isLoading = false
                show("\(loaded.count) frames cargados", .success)
                schedulePack(immediate: true)
            } catch {
                isLoading = false
                show(error.localizedDescription, .error)
            }
        }
    }

    func reload() {
        if !sources.isEmpty { open(sources, keepName: true) }
    }

    func close() {
        withAnimation(Theme.layoutSpring) {
            frames = []
            sources = []
            result = nil
        }
    }

    // Reordenar arrastrando en la tira de frames
    func moveFrame(_ id: UUID, before target: UUID) {
        guard id != target else { return }
        var ids = orderedFrames.map(\.id)
        guard let from = ids.firstIndex(of: id) else { return }
        ids.remove(at: from)
        guard let to = ids.firstIndex(of: target) else { return }
        ids.insert(id, at: to)
        manualOrder = ids
        settings.reverse = false
        if settings.sort != .manual { settings.sort = .manual } else { schedulePack(immediate: true) }
    }

    // MARK: Empaquetar

    func schedulePack(immediate: Bool = false) {
        packTask?.cancel()
        guard !frames.isEmpty else { return }

        let input = orderedFrames, s = settings, name = sheetName

        packTask = Task {
            if !immediate { try? await Task.sleep(nanoseconds: 90_000_000) }
            if Task.isCancelled { return }

            let packed = await Task.detached(priority: .userInitiated) { Packer.pack(input, settings: s, name: name) }.value
            if Task.isCancelled { return }

            withAnimation(Theme.layoutSpring) { result = packed }
            if playhead >= packed.frames.count { playhead = 0 }
        }
    }

    // MARK: Reproducción

    private func startPlayback() {
        playTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = 1.0 / max(1, self?.fps ?? 12)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                self?.tick()
            }
        }
    }

    private func tick() {
        guard isPlaying, let n = result?.frames.count, n > 1 else { return }

        if pingPong {
            if playhead + direction >= n || playhead + direction < 0 { direction = -direction }
            playhead += direction
        } else {
            playhead = (playhead + 1) % n
        }
    }

    func step(_ delta: Int) {
        guard let n = result?.frames.count, n > 0 else { return }
        isPlaying = false
        playhead = (playhead + delta + n) % n
    }

    func select(_ index: Int) {
        isPlaying = false
        playhead = index
    }

    // MARK: Destino e importador

    func chooseDestination() {
        let panel = NSOpenPanel()
        panel.title = "Carpeta destino (dentro de Assets de un proyecto Unity)"
        panel.prompt = "Usar esta carpeta"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = destination
        if panel.runModal() == .OK, let url = panel.url { destination = url }
    }

    func refreshImporterStatus() {
        guard let project = unityProject else {
            importerStatus = .missing
            return
        }

        importerStatus = .checking
        importerCheck += 1
        let check = importerCheck

        Task {
            let status = await Task.detached { ImporterInstaller.status(of: project) }.value
            // Si mientras tanto se pidió otra comprobación, manda la más nueva
            guard check == importerCheck else { return }
            withAnimation(Theme.spring) { importerStatus = status }
        }
    }

    func installImporter() {
        guard let project = unityProject else { return }

        do {
            let path = try ImporterInstaller.install(into: project)
            show("Importador instalado en \(path)", .success)
        } catch {
            show(error.localizedDescription, .error)
        }
        refreshImporterStatus()
    }

    // MARK: Guardar

    func save() {
        guard canSave else { return }

        if destination == nil { chooseDestination() }
        guard let folder = destination else { return }

        if unityProject == nil {
            let alert = NSAlert()
            alert.messageText = "La carpeta no está dentro de Assets de un proyecto Unity"
            alert.informativeText = "El PNG se guardará igual, pero Unity no lo cortará solo."
            alert.addButton(withTitle: "Guardar igualmente")
            alert.addButton(withTitle: "Cancelar")
            if alert.runModal() != .alertFirstButtonReturn { return }
        }

        write(to: folder, overwriteForeign: false)
    }

    private func write(to folder: URL, overwriteForeign: Bool) {
        let input = orderedFrames, s = settings, name = sheetName
        isSaving = true

        Task {
            do {
                let (url, outcome, count) = try await Task.detached(priority: .userInitiated) { () -> (URL, SheetWriter.WriteOutcome, Int) in
                    let r = Packer.pack(input, settings: s, name: name)
                    let (url, outcome) = try SheetWriter.write(r, settings: s, name: name, folder: folder, overwriteForeign: overwriteForeign)
                    return (url, outcome, r.frames.count)
                }.value

                isSaving = false
                withAnimation(Theme.spring) { justSaved = true }
                Task {
                    try? await Task.sleep(nanoseconds: 2_200_000_000)
                    withAnimation(Theme.spring) { justSaved = false }
                }

                let verb = outcome == .updated ? "Actualizado" : "Guardado"
                if unityProject != nil && !importerStatus.isReady {
                    show("\(verb) \(url.lastPathComponent), pero falta el importador en este proyecto", .warning)
                } else {
                    show("\(verb) \(url.lastPathComponent) · \(count) sprites", .success)
                }
            } catch let error as SheetWriter.ForeignFileError {
                isSaving = false
                let alert = NSAlert()
                alert.messageText = error.localizedDescription
                alert.informativeText = "¿Reemplazarlo? Los sprites que tenga se perderán."
                alert.addButton(withTitle: "Reemplazar")
                alert.addButton(withTitle: "Cancelar")
                if alert.runModal() == .alertFirstButtonReturn { write(to: folder, overwriteForeign: true) }
            } catch {
                isSaving = false
                show(error.localizedDescription, .error)
            }
        }
    }

    // MARK: Avisos

    func show(_ text: String, _ kind: Toast.Kind) {
        toastTask?.cancel()
        withAnimation(Theme.spring) { toast = Toast(text: text, kind: kind) }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: kind == .error ? 6_000_000_000 : 3_200_000_000)
            if Task.isCancelled { return }
            withAnimation(Theme.spring) { toast = nil }
        }
    }
}

extension PackResult {
    // Cambia cuando cambia la distribución: dispara la animación del atlas
    var signature: Int {
        var h = Hasher()
        h.combine(width)
        h.combine(height)
        for f in frames {
            h.combine(f.source.id)
            h.combine(f.dest.x); h.combine(f.dest.y); h.combine(f.dest.w); h.combine(f.dest.h)
        }
        return h.finalize()
    }
}
