import AppKit
import SwiftUI

// Dibuja la ventana fuera de pantalla y la guarda como PNG (capturas para la documentación):
//   SheetForge snapshot [zip|carpeta|imágenes...] --out captura.png [--size 1440x900] [--wait 3]
@MainActor
enum Snapshot {
    static func run(_ args: [String]) -> Int32 {
        var inputs: [URL] = []
        var out: String?
        var width: CGFloat = 1440, height: CGFloat = 900
        var wait = 3.0
        var i = 0

        while i < args.count {
            let a = args[i]
            let next = i + 1 < args.count ? args[i + 1] : nil

            switch a {
            case "--out": out = next; i += 1
            case "--wait": wait = Double(next ?? "") ?? wait; i += 1
            case "--size":
                let parts = (next ?? "").lowercased().split(separator: "x").compactMap { Double($0) }
                if parts.count == 2 { width = parts[0]; height = parts[1] }
                i += 1
            default: inputs.append(URL(fileURLWithPath: a))
            }
            i += 1
        }

        guard let out else {
            print("Uso: SheetForge snapshot [entradas...] --out captura.png [--size 1440x900] [--wait 3]")
            return 2
        }

        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)

        let model = ForgeModel.shared
        if !inputs.isEmpty { model.open(inputs) }

        let root = MainView(model: model)
            .preferredColorScheme(.dark)
            .frame(width: width, height: height)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)

        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting

        // Dejar que terminen la carga, el empaquetado y las animaciones
        pump(seconds: wait)
        model.toast = nil
        pump(seconds: 0.8)

        hosting.layoutSubtreeIfNeeded()
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return 1 }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else { return 1 }
        do {
            try png.write(to: URL(fileURLWithPath: out))
        } catch {
            print("Error: \(error.localizedDescription)")
            return 1
        }

        print("Captura guardada en \(out)")
        return 0
    }

    private static func pump(seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.03))
        }
    }
}
