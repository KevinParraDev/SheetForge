import Foundation

// Todo lo que la app sabe de un proyecto Unity: dónde está y si tiene el importador de SheetForge
struct UnityProject: Equatable {
    let root: URL
    let assetPath: String   // carpeta destino relativa al proyecto ("Assets/...")

    var name: String { root.lastPathComponent }

    // El proyecto Unity que contiene la carpeta (el que tiene Assets/ y ProjectSettings/)
    static func containing(_ folder: URL) -> UnityProject? {
        var dir = folder.standardizedFileURL
        let fm = FileManager.default

        while dir.path != "/" {
            if fm.fileExists(atPath: dir.appendingPathComponent("ProjectSettings").path),
               fm.fileExists(atPath: dir.appendingPathComponent("Assets").path) {
                let rel = folder.standardizedFileURL.path == dir.path ? "" :
                    String(folder.standardizedFileURL.path.dropFirst(dir.path.count + 1))
                return rel == "Assets" || rel.hasPrefix("Assets/") ? UnityProject(root: dir, assetPath: rel) : nil
            }
            dir.deleteLastPathComponent()
        }

        return nil
    }
}

enum ImporterStatus: Equatable {
    case checking
    case installed(version: Int, path: String)
    case outdated(version: Int, path: String)
    case missing
    case missingSpritePackage   // sin com.unity.2d.sprite el importador no compila

    var isReady: Bool {
        if case .installed = self { return true }
        if case .outdated = self { return true }
        return false
    }
}

enum ImporterInstaller {
    static let fileName = "SheetForgeImporter.cs"
    static let asmdefName = "SheetForge.Editor.asmdef"
    static let defaultFolder = "Assets/SheetForge/Editor"

    // Los archivos van dentro de la app (Contents/Resources/Unity); en desarrollo, junto al paquete Swift
    static func bundledFile(_ name: String) -> URL? {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("Unity/\(name)"),
           FileManager.default.fileExists(atPath: url.path) {
            return url
        }

        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<6 {
            let candidate = dir.appendingPathComponent("Unity/\(name)")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            dir.deleteLastPathComponent()
        }
        return nil
    }

    static var bundledVersion: Int {
        guard let url = bundledFile(fileName), let text = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        return version(in: text)
    }

    private static func version(in text: String) -> Int {
        guard let range = text.range(of: #"Version\s*=\s*(\d+)"#, options: .regularExpression) else { return 0 }
        return Int(text[range].filter(\.isNumber)) ?? 0
    }

    static func hasSpritePackage(_ project: UnityProject) -> Bool {
        for file in ["Packages/manifest.json", "Packages/packages-lock.json"] {
            let url = project.root.appendingPathComponent(file)
            if let text = try? String(contentsOf: url, encoding: .utf8), text.contains("\"com.unity.2d.sprite\"") {
                return true
            }
        }
        return false
    }

    static func findInstalled(in project: UnityProject) -> URL? {
        let assets = project.root.appendingPathComponent("Assets")
        guard let walker = FileManager.default.enumerator(at: assets, includingPropertiesForKeys: nil,
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return nil
        }

        for case let file as URL in walker where file.lastPathComponent == fileName {
            return file
        }
        return nil
    }

    static func status(of project: UnityProject) -> ImporterStatus {
        if let file = findInstalled(in: project) {
            let rel = String(file.path.dropFirst(project.root.path.count + 1))
            let installed = (try? String(contentsOf: file, encoding: .utf8)).map(version(in:)) ?? 0
            return installed < bundledVersion ? .outdated(version: installed, path: rel) : .installed(version: installed, path: rel)
        }
        return hasSpritePackage(project) ? .missing : .missingSpritePackage
    }

    // Copia el importador (y su asmdef) al proyecto. Si ya existe, lo reemplaza en su sitio
    @discardableResult
    static func install(into project: UnityProject, folder: String? = nil) throws -> String {
        guard let cs = bundledFile(fileName), let asmdef = bundledFile(asmdefName) else {
            throw PackError("La app no lleva el importador de Unity: vuelve a compilarla con build.sh")
        }

        let target: URL
        if let existing = findInstalled(in: project) {
            target = existing.deletingLastPathComponent()
        } else {
            target = project.root.appendingPathComponent(folder ?? defaultFolder, isDirectory: true)
        }

        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)

        for (src, name) in [(cs, fileName), (asmdef, asmdefName)] {
            let dest = target.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: src, to: dest)
        }

        return String(target.path.dropFirst(project.root.path.count + 1))
    }
}
