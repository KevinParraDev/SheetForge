import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Lo que lee SheetForgeImporter.cs dentro de Unity (mismos nombres de campo)
struct SheetMeta: Codable {
    struct Frame: Codable {
        let name: String
        let x: Int
        let y: Int        // origen abajo a la izquierda, como Unity
        let w: Int
        let h: Int
        let px: Double
        let py: Double
        let source: String
    }

    var version = 1
    var generator = "SheetForge"
    let name: String
    let width: Int
    let height: Int
    let ppu: Double
    let filter: String
    let compression: String
    let frames: [Frame]
}

enum SheetWriter {
    static let chunkType = "sfMd"

    // MARK: Imagen

    static func compose(_ result: PackResult) -> [UInt8] {
        let w = result.width, h = result.height
        var out = [UInt8](repeating: 0, count: w * h * 4)

        out.withUnsafeMutableBufferPointer { dst in
            for f in result.frames {
                f.source.pixels.withUnsafeBufferPointer { src in
                    for row in 0..<f.crop.h {
                        let s = ((f.crop.y + row) * f.source.width + f.crop.x) * 4
                        let d = ((f.dest.y + row) * w + f.dest.x) * 4
                        memcpy(dst.baseAddress! + d, src.baseAddress! + s, f.crop.w * 4)
                    }
                }
            }
        }

        return out
    }

    static func makeImage(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }

        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    // MARK: Datos para Unity

    static func metadata(_ result: PackResult, settings: PackSettings, name: String) throws -> Data {
        let meta = SheetMeta(
            name: name, width: result.width, height: result.height,
            ppu: settings.ppu, filter: settings.filter.rawValue, compression: settings.compression.rawValue,
            frames: result.frames.map {
                SheetMeta.Frame(name: $0.name, x: $0.dest.x, y: result.height - $0.dest.maxY,
                                w: $0.dest.w, h: $0.dest.h, px: $0.pivotX, py: $0.pivotY, source: $0.source.path)
            })

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]  // mismo contenido = mismos bytes (Unity no reimporta en balde)
        return try encoder.encode(meta)
    }

    // Mete un chunk propio justo después de IHDR (los visores de imágenes lo ignoran)
    static func insertChunk(into png: Data, payload: Data) throws -> Data {
        let bytes = [UInt8](png)

        guard bytes.count > 33, bytes[0] == 0x89, String(bytes: bytes[12..<16], encoding: .ascii) == "IHDR" else {
            throw PackError("PNG inválido")
        }

        let ihdrLength = Int(bytes[8]) << 24 | Int(bytes[9]) << 16 | Int(bytes[10]) << 8 | Int(bytes[11])
        let insertAt = 8 + 12 + ihdrLength

        var chunk = Data()
        let length = UInt32(payload.count)
        chunk.append(contentsOf: [UInt8(length >> 24), UInt8(length >> 16 & 0xFF), UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF)])
        var body = Data(chunkType.utf8)
        body.append(payload)
        chunk.append(body)
        let crc = crc32(body)
        chunk.append(contentsOf: [UInt8(crc >> 24), UInt8(crc >> 16 & 0xFF), UInt8(crc >> 8 & 0xFF), UInt8(crc & 0xFF)])

        var out = Data(bytes[0..<insertAt])
        out.append(chunk)
        out.append(contentsOf: bytes[insertAt...])
        return out
    }

    // Devuelve el JSON si el PNG lo creó esta app
    static func readChunk(at url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        guard let sig = try? handle.read(upToCount: 8), sig.count == 8, sig.first == 0x89 else { return nil }

        while let header = try? handle.read(upToCount: 8), header.count == 8 {
            let b = [UInt8](header)
            let length = Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
            let type = String(bytes: b[4..<8], encoding: .ascii)

            if type == chunkType { return try? handle.read(upToCount: length) }
            if type == "IDAT" || type == "IEND" { return nil }

            guard let offset = try? handle.offset() else { return nil }
            try? handle.seek(toOffset: offset + UInt64(length) + 4)
        }

        return nil
    }

    private static let crcTable: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for byte in data { c = crcTable[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }

    // MARK: Guardar

    enum WriteOutcome { case created, updated }

    struct ForeignFileError: LocalizedError {
        let url: URL
        var errorDescription: String? { "\(url.lastPathComponent) ya existe y no lo creó SheetForge" }
    }

    static func write(_ result: PackResult, settings: PackSettings, name rawName: String,
                      folder: URL, overwriteForeign: Bool) throws -> (URL, WriteOutcome) {
        if let error = result.error { throw PackError(error) }

        let name = Packer.sanitizeName(rawName)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name + ".png")
        let exists = FileManager.default.fileExists(atPath: url.path)

        if exists && !overwriteForeign && readChunk(at: url) == nil {
            throw ForeignFileError(url: url)
        }

        guard let image = makeImage(compose(result), width: result.width, height: result.height),
              let png = pngData(image) else {
            throw PackError("No se pudo generar el PNG")
        }

        let data = try insertChunk(into: png, payload: metadata(result, settings: settings, name: name))
        try data.write(to: url, options: .atomic)
        return (url, exists ? .updated : .created)
    }
}
