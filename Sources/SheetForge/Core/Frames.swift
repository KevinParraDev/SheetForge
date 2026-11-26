import Accelerate
import CoreGraphics
import Foundation
import ImageIO

// Rectángulo en píxeles enteros, origen arriba a la izquierda (como la imagen en memoria)
struct IRect: Equatable, Codable, Sendable {
    var x: Int
    var y: Int
    var w: Int
    var h: Int

    var maxX: Int { x + w }
    var maxY: Int { y + h }

    func intersects(_ o: IRect) -> Bool {
        x < o.maxX && o.x < maxX && y < o.maxY && o.y < maxY
    }

    func contains(_ o: IRect) -> Bool {
        o.x >= x && o.y >= y && o.maxX <= maxX && o.maxY <= maxY
    }

    func union(_ o: IRect) -> IRect {
        let nx = min(x, o.x), ny = min(y, o.y)
        return IRect(x: nx, y: ny, w: max(maxX, o.maxX) - nx, h: max(maxY, o.maxY) - ny)
    }

    func clamped(width: Int, height: Int) -> IRect? {
        let nx = max(0, x), ny = max(0, y)
        let nw = min(maxX, width) - nx, nh = min(maxY, height) - ny
        return nw > 0 && nh > 0 ? IRect(x: nx, y: ny, w: nw, h: nh) : nil
    }
}

struct PackError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// Un frame cargado del zip: píxeles RGBA de 8 bits con alfa sin premultiplicar
final class SourceFrame: Identifiable, @unchecked Sendable {
    let id = UUID()
    let name: String        // nombre del archivo
    let path: String        // ruta dentro del zip
    let zipIndex: Int       // posición dentro del zip
    let width: Int
    let height: Int
    let pixels: [UInt8]
    let opaqueBounds: IRect?   // nil = frame totalmente transparente
    let image: CGImage?        // para las vistas previas

    init(name: String, path: String, zipIndex: Int, width: Int, height: Int, pixels: [UInt8]) {
        self.name = name
        self.path = path
        self.zipIndex = zipIndex
        self.width = width
        self.height = height
        self.pixels = pixels
        self.opaqueBounds = SourceFrame.findOpaqueBounds(pixels, width: width, height: height)
        self.image = SheetWriter.makeImage(pixels, width: width, height: height)
    }

    private static func findOpaqueBounds(_ px: [UInt8], width: Int, height: Int) -> IRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1

        px.withUnsafeBufferPointer { p in
            for y in 0..<height {
                let row = y * width * 4
                var rowMin = -1, rowMax = -1

                for x in 0..<width where p[row + x * 4 + 3] != 0 {
                    if rowMin < 0 { rowMin = x }
                    rowMax = x
                }

                if rowMin >= 0 {
                    minX = min(minX, rowMin)
                    maxX = max(maxX, rowMax)
                    if minY > y { minY = y }
                    maxY = y
                }
            }
        }

        return maxX < 0 ? nil : IRect(x: minX, y: minY, w: maxX - minX + 1, h: maxY - minY + 1)
    }
}

enum FrameLoader {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "tga", "tif", "tiff", "bmp", "gif", "webp", "psd", "heic"]

    static func isSupported(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return false }
        let ext = url.pathExtension.lowercased()
        return isDir.boolValue || ext == "zip" || imageExtensions.contains(ext)
    }

    // Acepta un .zip, una carpeta, varias imágenes sueltas o cualquier mezcla de ellos
    static func load(from urls: [URL]) throws -> [SourceFrame] {
        guard !urls.isEmpty else { throw PackError("No hay nada que abrir") }

        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("SheetForge", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }

        var files: [(url: URL, rel: String, order: Int)] = []

        for (sourceIndex, url) in urls.enumerated() {
            var isDir: ObjCBool = false

            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
                throw PackError("No existe \(url.lastPathComponent)")
            }

            let base = sourceIndex * 1_000_000
            let prefix = urls.count > 1 ? url.lastPathComponent + "/" : ""

            if isDir.boolValue {
                for f in imagesInFolder(url) {
                    files.append((f.url, prefix + f.rel, base + 500_000 + files.count))
                }
            } else if url.pathExtension.lowercased() == "zip" {
                let dest = temp.appendingPathComponent("\(sourceIndex)", isDirectory: true)
                let order = try unzip(url, to: dest)
                for f in imagesInFolder(dest) {
                    files.append((f.url, prefix + f.rel, base + (order[f.rel] ?? 500_000 + files.count)))
                }
            } else if imageExtensions.contains(url.pathExtension.lowercased()) {
                files.append((url, url.lastPathComponent, base + files.count))
            }
        }

        if files.isEmpty { throw PackError("No hay imágenes: arrastra un .zip, una carpeta o archivos PNG") }

        return try files.map { f in
            let (w, h, px) = try decode(f.url)
            return SourceFrame(name: f.url.lastPathComponent, path: f.rel, zipIndex: f.order, width: w, height: h, pixels: px)
        }
    }

    // Descomprime y devuelve el orden de las entradas dentro del zip
    private static func unzip(_ zip: URL, to dest: URL) throws -> [String: Int] {
        try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)

        let listing = try run("/usr/bin/unzip", ["-Z1", zip.path])
        var order: [String: Int] = [:]
        for (i, line) in listing.split(separator: "\n").enumerated() { order[String(line)] = i }

        try run("/usr/bin/unzip", ["-qq", "-o", zip.path, "-d", dest.path])
        // Algunos zips guardan los archivos sin permisos (----------): sin esto no se pueden leer
        try run("/bin/chmod", ["-R", "u+rwX", dest.path])
        return order
    }

    private static func imagesInFolder(_ folder: URL) -> [(url: URL, rel: String)] {
        let base = folder.standardizedFileURL.resolvingSymlinksInPath().path
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return []
        }

        var files: [(url: URL, rel: String)] = []

        for case let file as URL in walker {
            let full = file.standardizedFileURL.resolvingSymlinksInPath().path
            let rel = full.hasPrefix(base + "/") ? String(full.dropFirst(base.count + 1)) : file.lastPathComponent

            // Basura de macOS y archivos ocultos
            if rel.split(separator: "/").contains(where: { $0.hasPrefix(".") || $0 == "__MACOSX" }) { continue }
            guard imageExtensions.contains(file.pathExtension.lowercased()) else { continue }

            files.append((file, rel))
        }

        return files
    }

    // Nombre sugerido: el del zip o la carpeta; con imágenes sueltas, su prefijo común sin el número
    static func suggestedName(for urls: [URL]) -> String {
        if urls.count == 1 {
            let url = urls[0]
            let ext = url.pathExtension.lowercased()
            if !imageExtensions.contains(ext) { return url.deletingPathExtension().lastPathComponent }
        }

        let names = urls.map { $0.deletingPathExtension().lastPathComponent }
        var prefix = names.first ?? "spritesheet"
        for n in names.dropFirst() { while !n.hasPrefix(prefix) { prefix.removeLast() } }

        let trimmed = prefix.trimmingCharacters(in: CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "_- .")))
        if !trimmed.isEmpty { return trimmed }
        return urls.first?.deletingLastPathComponent().lastPathComponent ?? "spritesheet"
    }

    // Decodifica a RGBA8 sRGB con alfa sin premultiplicar (exacto, sin pérdidas en bordes semitransparentes)
    static func decode(_ url: URL) throws -> (Int, Int, [UInt8]) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw PackError("No se pudo leer \(url.lastPathComponent)")
        }

        guard let format = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32,
                                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)) else {
            throw PackError("Formato de imagen no soportado")
        }

        let buffer = try vImage_Buffer(cgImage: image, format: format)
        defer { buffer.free() }

        let w = Int(buffer.width), h = Int(buffer.height), rowBytes = buffer.rowBytes
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let src = buffer.data.assumingMemoryBound(to: UInt8.self)

        pixels.withUnsafeMutableBufferPointer { dst in
            for y in 0..<h {
                memcpy(dst.baseAddress! + y * w * 4, src + y * rowBytes, w * 4)
            }
        }

        return (w, h, pixels)
    }

    @discardableResult
    static func run(_ exe: String, _ args: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: exe)
        process.arguments = args
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw PackError("No se pudo descomprimir el zip (\(process.terminationStatus))")
        }

        return String(decoding: data, as: UTF8.self)
    }
}
