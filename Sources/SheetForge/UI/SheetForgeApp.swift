import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    // Soltar archivos sobre el icono del Dock o "Abrir con…" en Finder
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in ForgeModel.shared.open(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct SheetForgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = ForgeModel.shared

    var body: some Scene {
        Window("SheetForge", id: "main") {
            MainView(model: model)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Abrir…") { model.showOpenPanel() }
                    .keyboardShortcut("o")
                Button("Recargar") { model.reload() }
                    .keyboardShortcut("r")
                    .disabled(model.sources.isEmpty)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Guardar spritesheet") { model.save() }
                    .keyboardShortcut("s")
                    .disabled(!model.canSave)
            }
            CommandMenu("Animación") {
                Button(model.isPlaying ? "Pausa" : "Reproducir") { model.isPlaying.toggle() }
                    .keyboardShortcut("p")
                Button("Frame anterior") { model.step(-1) }
                    .keyboardShortcut("[")
                Button("Frame siguiente") { model.step(1) }
                    .keyboardShortcut("]")
            }
        }
    }
}
