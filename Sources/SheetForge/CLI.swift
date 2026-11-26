import Foundation

// Modo línea de comandos (mismo código que el botón Save de la app):
//   SheetForge pack <zip|carpeta|imágenes...> --out <carpeta> [opciones]
//   SheetForge inspect <png>                    muestra los datos que leerá Unity
//   SheetForge install-importer <proyecto Unity> [--folder Assets/...]
enum CLI {
    static let usage = """
    Uso:
      SheetForge pack <zip|carpeta|imágenes...> --out <carpeta> [opciones]
      SheetForge inspect <png>
      SheetForge install-importer <proyecto Unity> [--folder Assets/...]
      SheetForge check <carpeta destino>        dice si Unity lo cortará solo

    Opciones de pack:
      --name <nombre>             nombre del PNG y prefijo de los sprites (por defecto, el del zip o carpeta)
      --layout grid|packed        cuadrícula o empaquetado automático (grid)
      --columns <n> | --rows <n>  cuadrícula con columnas o filas fijas (automático si no se da)
      --max <px>                  tamaño máximo del lienzo en modo ajustar (4096)
      --pot                       lienzo en potencias de 2
      --size <W>x<H>              lienzo de tamaño fijo
      --margin <px> --padding <px>
      --trim none|frame|uniform
      --sort natural|alpha|zip    --reverse
      --pivot bottomCenter|center|topCenter|...|<x>,<y>
      --ppu <n> --filter point|bilinear|trilinear --compression none|low|normal|high
      --force                     reemplaza un PNG que no creó esta herramienta
    """

    static func run(_ args: [String]) -> Int32 {
        guard let command = args.first else {
            print(usage)
            return 2
        }

        do {
            switch command {
            case "pack": return try pack(Array(args.dropFirst()))
            case "inspect": return inspect(Array(args.dropFirst()))
            case "install-importer": return try installImporter(Array(args.dropFirst()))
            case "check": return check(Array(args.dropFirst()))
            default:
                print(usage)
                return 2
            }
        } catch {
            FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
            return 1
        }
    }

    private static func inspect(_ args: [String]) -> Int32 {
        guard let path = args.first, let data = SheetWriter.readChunk(at: URL(fileURLWithPath: path)) else {
            FileHandle.standardError.write(Data("Ese PNG no tiene datos de SheetForge\n".utf8))
            return 1
        }
        print(String(decoding: data, as: UTF8.self))
        return 0
    }

    private static func check(_ args: [String]) -> Int32 {
        guard let path = args.first else {
            print(usage)
            return 2
        }

        guard let project = UnityProject.containing(URL(fileURLWithPath: path)) else {
            print("Fuera de un proyecto Unity (o fuera de Assets/)")
            return 1
        }

        print("Proyecto: \(project.name) · \(project.assetPath)")
        switch ImporterInstaller.status(of: project) {
        case .installed(let v, let p): print("Importador v\(v) instalado en \(p)")
        case .outdated(let v, let p): print("Importador v\(v) antiguo en \(p) (la app trae v\(ImporterInstaller.bundledVersion))")
        case .missing: print("Sin importador: SheetForge install-importer \(project.root.path)")
        case .missingSpritePackage: print("Falta el paquete 2D Sprite (com.unity.2d.sprite)")
        case .checking: break
        }
        return 0
    }

    private static func installImporter(_ args: [String]) throws -> Int32 {
        guard let path = args.first else {
            print(usage)
            return 2
        }

        let assets = URL(fileURLWithPath: path).appendingPathComponent("Assets")
        guard let project = UnityProject.containing(assets) else { throw PackError("\(path) no es un proyecto Unity") }
        if !ImporterInstaller.hasSpritePackage(project) { print("Aviso: el proyecto no tiene el paquete 2D Sprite (com.unity.2d.sprite)") }

        let folder = args.firstIndex(of: "--folder").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        let installedAt = try ImporterInstaller.install(into: project, folder: folder)
        print("Importador v\(ImporterInstaller.bundledVersion) instalado en \(installedAt)")
        return 0
    }

    private static func pack(_ args: [String]) throws -> Int32 {
        var inputs: [String] = []
        var options: [String: String] = [:]
        var flags: Set<String> = []
        var i = 0

        while i < args.count {
            let a = args[i]
            if ["--pot", "--reverse", "--force"].contains(a) {
                flags.insert(a)
            } else if a.hasPrefix("--") {
                guard i + 1 < args.count else { throw PackError("Falta el valor de \(a)") }
                options[a] = args[i + 1]
                i += 1
            } else {
                inputs.append(a)
            }
            i += 1
        }

        guard !inputs.isEmpty, let out = options["--out"] else {
            print(usage)
            return 2
        }

        var s = PackSettings()

        func int(_ key: String) throws -> Int? {
            guard let v = options[key] else { return nil }
            guard let n = Int(v) else { throw PackError("\(key) espera un número") }
            return n
        }

        if let v = options["--layout"] { s.layout = v == "packed" ? .packed : .grid }
        if let n = try int("--columns") { s.gridMode = .columns; s.gridCount = n }
        if let n = try int("--rows") { s.gridMode = .rows; s.gridCount = n }
        if let n = try int("--max") { s.maxSize = n }
        if let n = try int("--margin") { s.margin = n }
        if let n = try int("--padding") { s.padding = n }
        s.powerOfTwo = flags.contains("--pot")
        s.reverse = flags.contains("--reverse")

        if let v = options["--size"] {
            let parts = v.lowercased().split(separator: "x").compactMap { Int($0) }
            guard parts.count == 2 else { throw PackError("--size espera WxH") }
            s.sizeMode = .fixed
            s.fixedWidth = parts[0]
            s.fixedHeight = parts[1]
        }

        if let v = options["--trim"] { s.trim = v == "frame" ? .perFrame : v == "uniform" ? .uniform : .none }
        if let v = options["--sort"] { s.sort = v == "alpha" ? .alphabetical : v == "zip" ? .zipOrder : .natural }

        if let v = options["--pivot"] {
            if let preset = PivotPreset(rawValue: v) {
                s.pivot = preset
            } else {
                let parts = v.split(separator: ",").compactMap { Double($0) }
                guard parts.count == 2 else { throw PackError("--pivot no válido") }
                s.pivot = .custom
                s.pivotX = parts[0]
                s.pivotY = parts[1]
            }
        }

        if let v = options["--ppu"] { s.ppu = Double(v) ?? s.ppu }
        if let v = options["--filter"], let f = FilterOption(rawValue: v) { s.filter = f }
        if let v = options["--compression"], let c = CompressionOption(rawValue: v) { s.compression = c }

        let urls = inputs.map { URL(fileURLWithPath: $0) }
        let name = options["--name"] ?? FrameLoader.suggestedName(for: urls)
        let frames = Packer.ordered(try FrameLoader.load(from: urls), sort: s.sort, reverse: s.reverse, manual: [])
        let result = Packer.pack(frames, settings: s, name: name)

        let (url, outcome) = try SheetWriter.write(result, settings: s, name: name,
                                                   folder: URL(fileURLWithPath: out),
                                                   overwriteForeign: flags.contains("--force"))

        print("\(outcome == .updated ? "Actualizado" : "Creado") \(url.path)")
        print("\(result.width)x\(result.height), \(result.frames.count) frames, \(Int(result.efficiency * 100))% ocupado")
        for w in result.warnings { print("Aviso: \(w)") }
        return 0
    }
}
