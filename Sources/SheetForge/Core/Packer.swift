import CoreGraphics
import Foundation

enum LayoutMode: String, Codable, CaseIterable, Sendable {
    case grid, packed
    var label: String { self == .grid ? "Cuadrícula" : "Empaquetado automático" }
}

enum GridMode: String, Codable, CaseIterable, Sendable {
    case auto, columns, rows
    var label: String {
        switch self {
        case .auto: return "Automático"
        case .columns: return "Columnas fijas"
        case .rows: return "Filas fijas"
        }
    }
}

enum SizeMode: String, Codable, CaseIterable, Sendable {
    case auto, fixed
    var label: String { self == .auto ? "Ajustar (con máximo)" : "Tamaño fijo" }
}

enum TrimMode: String, Codable, CaseIterable, Sendable {
    case none, perFrame, uniform
    var label: String {
        switch self {
        case .none: return "Sin recorte"
        case .perFrame: return "Recortar cada frame"
        case .uniform: return "Recorte común a todos"
        }
    }
}

enum SortMode: String, Codable, CaseIterable, Sendable {
    case natural, alphabetical, zipOrder, manual
    var label: String {
        switch self {
        case .natural: return "Natural (frame_2 antes de frame_10)"
        case .alphabetical: return "Alfabético estricto"
        case .zipOrder: return "Orden dentro del zip"
        case .manual: return "Manual (arrastrando)"
        }
    }
}

enum PivotPreset: String, Codable, CaseIterable, Sendable {
    case bottomCenter, center, topCenter, leftCenter, rightCenter, bottomLeft, bottomRight, topLeft, topRight, custom

    var label: String {
        switch self {
        case .bottomCenter: return "Abajo centro (personajes)"
        case .center: return "Centro"
        case .topCenter: return "Arriba centro"
        case .leftCenter: return "Izquierda centro"
        case .rightCenter: return "Derecha centro"
        case .bottomLeft: return "Abajo izquierda"
        case .bottomRight: return "Abajo derecha"
        case .topLeft: return "Arriba izquierda"
        case .topRight: return "Arriba derecha"
        case .custom: return "Personalizado"
        }
    }

    // Normalizado, origen abajo a la izquierda (como Unity)
    var point: (Double, Double)? {
        switch self {
        case .bottomCenter: return (0.5, 0)
        case .center: return (0.5, 0.5)
        case .topCenter: return (0.5, 1)
        case .leftCenter: return (0, 0.5)
        case .rightCenter: return (1, 0.5)
        case .bottomLeft: return (0, 0)
        case .bottomRight: return (1, 0)
        case .topLeft: return (0, 1)
        case .topRight: return (1, 1)
        case .custom: return nil
        }
    }
}

enum FilterOption: String, Codable, CaseIterable, Sendable {
    case point, bilinear, trilinear
    var label: String { self == .point ? "Point (pixel art)" : rawValue.capitalized }
}

enum CompressionOption: String, Codable, CaseIterable, Sendable {
    case none, low, normal, high
    var label: String {
        switch self {
        case .none: return "Sin compresión"
        case .low: return "Baja calidad"
        case .normal: return "Normal"
        case .high: return "Alta calidad"
        }
    }
}

struct PackSettings: Codable, Equatable, Sendable {
    var layout: LayoutMode = .grid
    var gridMode: GridMode = .auto
    var gridCount = 4

    var sizeMode: SizeMode = .auto
    var maxSize = 4096
    var powerOfTwo = false
    var fixedWidth = 2048
    var fixedHeight = 2048

    var margin = 0
    var padding = 2

    var trim: TrimMode = .none
    var sort: SortMode = .natural
    var reverse = false

    var pivot: PivotPreset = .bottomCenter
    var pivotX = 0.5
    var pivotY = 0.0

    var ppu = 100.0
    var filter: FilterOption = .bilinear
    var compression: CompressionOption = .normal

    var pivotPoint: (Double, Double) { pivot.point ?? (pivotX, pivotY) }

    // Tolera ajustes guardados por una versión anterior (campos que falten = valor por defecto)
    init() {}

    init(from decoder: Decoder) throws {
        let d = PackSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layout = (try? c.decode(LayoutMode.self, forKey: .layout)) ?? d.layout
        gridMode = (try? c.decode(GridMode.self, forKey: .gridMode)) ?? d.gridMode
        gridCount = (try? c.decode(Int.self, forKey: .gridCount)) ?? d.gridCount
        sizeMode = (try? c.decode(SizeMode.self, forKey: .sizeMode)) ?? d.sizeMode
        maxSize = (try? c.decode(Int.self, forKey: .maxSize)) ?? d.maxSize
        powerOfTwo = (try? c.decode(Bool.self, forKey: .powerOfTwo)) ?? d.powerOfTwo
        fixedWidth = (try? c.decode(Int.self, forKey: .fixedWidth)) ?? d.fixedWidth
        fixedHeight = (try? c.decode(Int.self, forKey: .fixedHeight)) ?? d.fixedHeight
        margin = (try? c.decode(Int.self, forKey: .margin)) ?? d.margin
        padding = (try? c.decode(Int.self, forKey: .padding)) ?? d.padding
        trim = (try? c.decode(TrimMode.self, forKey: .trim)) ?? d.trim
        sort = (try? c.decode(SortMode.self, forKey: .sort)) ?? d.sort
        reverse = (try? c.decode(Bool.self, forKey: .reverse)) ?? d.reverse
        pivot = (try? c.decode(PivotPreset.self, forKey: .pivot)) ?? d.pivot
        pivotX = (try? c.decode(Double.self, forKey: .pivotX)) ?? d.pivotX
        pivotY = (try? c.decode(Double.self, forKey: .pivotY)) ?? d.pivotY
        ppu = (try? c.decode(Double.self, forKey: .ppu)) ?? d.ppu
        filter = (try? c.decode(FilterOption.self, forKey: .filter)) ?? d.filter
        compression = (try? c.decode(CompressionOption.self, forKey: .compression)) ?? d.compression
    }

    static let powerOfTwoSizes = [128, 256, 512, 1024, 2048, 4096, 8192, 16384]
}

struct PackedFrame: Sendable {
    let source: SourceFrame
    let name: String
    let crop: IRect          // zona del frame original que se copia
    let dest: IRect          // posición en el sheet (origen arriba a la izquierda)
    let pivotX: Double       // normalizado dentro de dest, origen abajo a la izquierda
    let pivotY: Double
    let image: CGImage?      // el recorte, para las vistas previas
}

struct PackResult: Sendable {
    var width = 0
    var height = 0
    var frames: [PackedFrame] = []
    var warnings: [String] = []
    var error: String?

    var efficiency: Double {
        guard width > 0, height > 0 else { return 0 }
        let used = frames.reduce(0) { $0 + $1.dest.w * $1.dest.h }
        return Double(used) / Double(width * height)
    }
}

enum Packer {
    static func ordered(_ frames: [SourceFrame], sort: SortMode, reverse: Bool, manual: [UUID]) -> [SourceFrame] {
        var list: [SourceFrame]

        switch sort {
        case .natural:
            list = frames.sorted {
                let r = $0.name.localizedStandardCompare($1.name)
                return r == .orderedSame ? $0.path.localizedStandardCompare($1.path) == .orderedAscending : r == .orderedAscending
            }
        case .alphabetical:
            list = frames.sorted { $0.name == $1.name ? $0.path < $1.path : $0.name < $1.name }
        case .zipOrder:
            list = frames.sorted { $0.zipIndex < $1.zipIndex }
        case .manual:
            let index = Dictionary(uniqueKeysWithValues: manual.enumerated().map { ($1, $0) })
            list = frames.sorted { (index[$0.id] ?? Int.max, $0.zipIndex) < (index[$1.id] ?? Int.max, $1.zipIndex) }
        }

        return reverse && sort != .manual ? list.reversed() : list
    }

    static func sanitizeName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(".png") { name = String(name.dropLast(4)) }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        name = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return name.isEmpty ? "spritesheet" : name
    }

    static func pack(_ frames: [SourceFrame], settings s: PackSettings, name rawName: String) -> PackResult {
        var result = PackResult()
        let name = sanitizeName(rawName)

        guard !frames.isEmpty else {
            result.error = "No hay frames"
            return result
        }

        let margin = max(0, s.margin), padding = max(0, s.padding)
        let crops = cropRects(frames, trim: s.trim, pivot: s.pivotPoint)
        let sizes = crops.map { ($0.w, $0.h) }

        let layout: (Int, Int, [IRect])

        switch s.layout {
        case .grid: layout = gridLayout(sizes, s, margin, padding, &result)
        case .packed: layout = packedLayout(sizes, s, margin, padding, &result)
        }

        guard result.error == nil else { return result }

        result.width = layout.0
        result.height = layout.1

        let (px, py) = s.pivotPoint

        for (i, frame) in frames.enumerated() {
            let crop = crops[i]
            // El pivote se define sobre el frame original: con recorte se recalcula para que no "baile"
            let pivotPx = px * Double(frame.width) - Double(crop.x)
            let pivotPy = py * Double(frame.height) - Double(frame.height - crop.maxY)

            result.frames.append(PackedFrame(
                source: frame,
                name: "\(name)_\(i)",
                crop: crop,
                dest: layout.2[i],
                pivotX: (pivotPx / Double(crop.w) * 1_000_000).rounded() / 1_000_000,
                pivotY: (pivotPy / Double(crop.h) * 1_000_000).rounded() / 1_000_000,
                image: frame.image?.cropping(to: CGRect(x: crop.x, y: crop.y, width: crop.w, height: crop.h))))
        }

        if s.trim == .none, Set(frames.map { "\($0.width)x\($0.height)" }).count > 1 {
            result.warnings.append("Los frames no miden lo mismo")
        }

        if max(result.width, result.height) > 8192 {
            result.warnings.append("Más de 8192 px: no todos los dispositivos lo soportan")
        }

        return result
    }

    private static func cropRects(_ frames: [SourceFrame], trim: TrimMode, pivot: (Double, Double)) -> [IRect] {
        // Un frame totalmente transparente queda en 1x1 px justo en el pivote
        func empty(_ f: SourceFrame) -> IRect {
            IRect(x: min(f.width - 1, max(0, Int(pivot.0 * Double(f.width)))),
                  y: min(f.height - 1, max(0, Int((1 - pivot.1) * Double(f.height)))), w: 1, h: 1)
        }

        switch trim {
        case .none:
            return frames.map { IRect(x: 0, y: 0, w: $0.width, h: $0.height) }

        case .perFrame:
            return frames.map { $0.opaqueBounds ?? empty($0) }

        case .uniform:
            let union = frames.compactMap(\.opaqueBounds).reduce(nil as IRect?) { $0?.union($1) ?? $1 }
            return frames.map { f in
                union?.clamped(width: f.width, height: f.height) ?? empty(f)
            }
        }
    }

    private static func nextPow2(_ v: Int) -> Int {
        var p = 1
        while p < v { p <<= 1 }
        return p
    }

    // MARK: Cuadrícula

    private static func gridLayout(_ sizes: [(Int, Int)], _ s: PackSettings, _ m: Int, _ p: Int,
                                   _ result: inout PackResult) -> (Int, Int, [IRect]) {
        let n = sizes.count
        let cw = sizes.map(\.0).max()!, ch = sizes.map(\.1).max()!

        func needed(_ cols: Int) -> (Int, Int) {
            let rows = (n + cols - 1) / cols
            return (2 * m + cols * cw + (cols - 1) * p, 2 * m + rows * ch + (rows - 1) * p)
        }

        func canvas(_ cols: Int) -> (Int, Int) {
            let (w, h) = needed(cols)
            return s.powerOfTwo ? (nextPow2(w), nextPow2(h)) : (w, h)
        }

        let count = max(1, min(s.gridCount, n))
        var cols: Int
        var width: Int, height: Int

        switch s.sizeMode {
        case .fixed:
            let fitCols = max(1, (s.fixedWidth - 2 * m + p) / (cw + p))

            switch s.gridMode {
            case .auto: cols = min(n, fitCols)
            case .columns: cols = count
            case .rows: cols = (n + count - 1) / count
            }

            width = s.fixedWidth
            height = s.fixedHeight
            let (nw, nh) = needed(cols)

            if nw > width || nh > height {
                result.error = "No caben en \(width)×\(height): hacen falta \(nw)×\(nh)"
            }

        case .auto:
            switch s.gridMode {
            case .columns: cols = count
            case .rows: cols = (n + count - 1) / count
            case .auto:
                // Las columnas que dan el lienzo más cuadrado (y más pequeño) dentro del máximo
                var best = 1
                var bestKey = (Int.max, Int.max, Int.max)

                for c in 1...n {
                    let (w, h) = canvas(c)
                    let key = (max(w, h) <= s.maxSize ? 0 : 1, max(w, h), w * h)
                    if key < bestKey { bestKey = key; best = c }
                }

                cols = best
            }

            (width, height) = canvas(cols)

            if max(width, height) > s.maxSize {
                result.error = "El sheet (\(width)×\(height)) pasa del máximo de \(s.maxSize) px"
            }
        }

        var rects: [IRect] = []

        for (i, size) in sizes.enumerated() {
            let col = i % cols, row = i / cols
            // Dentro de la celda: centrado y apoyado abajo, como se ve en el juego
            rects.append(IRect(x: m + col * (cw + p) + (cw - size.0) / 2,
                               y: m + row * (ch + p) + (ch - size.1),
                               w: size.0, h: size.1))
        }

        return (width, height, rects)
    }

    // MARK: Empaquetado (MaxRects)

    private static func packedLayout(_ sizes: [(Int, Int)], _ s: PackSettings, _ m: Int, _ p: Int,
                                     _ result: inout PackResult) -> (Int, Int, [IRect]) {
        let order = sizes.indices.sorted {
            sizes[$0].1 != sizes[$1].1 ? sizes[$0].1 > sizes[$1].1 : sizes[$0].0 > sizes[$1].0
        }

        func tryPack(_ w: Int, _ h: Int) -> [IRect]? {
            var bin = MaxRectsBin(width: w - 2 * m + p, height: h - 2 * m + p)
            var rects = [IRect](repeating: IRect(x: 0, y: 0, w: 0, h: 0), count: sizes.count)

            for i in order {
                guard let r = bin.insert(width: sizes[i].0 + p, height: sizes[i].1 + p) else { return nil }
                rects[i] = IRect(x: m + r.x, y: m + r.y, w: sizes[i].0, h: sizes[i].1)
            }

            return rects
        }

        let maxW = sizes.map(\.0).max()! + 2 * m, maxH = sizes.map(\.1).max()! + 2 * m
        let area = sizes.reduce(0) { $0 + ($1.0 + p) * ($1.1 + p) }

        if s.sizeMode == .fixed {
            if let rects = tryPack(s.fixedWidth, s.fixedHeight) {
                return (s.fixedWidth, s.fixedHeight, rects)
            }
            result.error = "Los frames no caben en \(s.fixedWidth)×\(s.fixedHeight)"
            return (0, 0, [])
        }

        let limit = max(s.maxSize, 1)

        if s.powerOfTwo {
            let sides = (0...14).map { 1 << $0 }.filter { $0 <= limit }
            var pairs: [(Int, Int)] = []
            for w in sides where w >= maxW { for h in sides where h >= maxH && w * h >= area { pairs.append((w, h)) } }
            pairs.sort { ($0.0 * $0.1, max($0.0, $0.1), $1.0) < ($1.0 * $1.1, max($1.0, $1.1), $0.0) }

            for (w, h) in pairs {
                if let rects = tryPack(w, h) { return (w, h, rects) }
            }
        } else if maxW <= limit {
            // Probar anchos y quedarse con el lienzo más cuadrado (lado mayor más corto), luego el de menos área
            var best: (Int, Int, [IRect])?
            var bestKey = (Int.max, Int.max)
            let step = max(1, (limit - maxW) / 128)

            for w in Swift.stride(from: maxW, through: limit, by: step) {
                guard let rects = tryPack(w, limit) else { continue }
                let usedW = rects.map(\.maxX).max()! + m
                let usedH = rects.map(\.maxY).max()! + m
                let key = (max(usedW, usedH), usedW * usedH)

                if key < bestKey {
                    bestKey = key
                    best = (usedW, usedH, rects)
                }
            }

            if let best { return best }
        }

        result.error = "Los frames no caben en \(limit)×\(limit): sube el máximo o activa el recorte"
        return (0, 0, [])
    }
}

// MaxRects con la regla "lo más arriba posible": rápido y deja el sheet compacto
struct MaxRectsBin {
    private var free: [IRect]

    init(width: Int, height: Int) {
        free = width > 0 && height > 0 ? [IRect(x: 0, y: 0, w: width, h: height)] : []
    }

    mutating func insert(width: Int, height: Int) -> IRect? {
        var best: IRect?
        var bestKey = (Int.max, Int.max)

        for r in free where r.w >= width && r.h >= height {
            let key = (r.y + height, r.x)
            if key < bestKey {
                bestKey = key
                best = IRect(x: r.x, y: r.y, w: width, h: height)
            }
        }

        guard let placed = best else { return nil }

        var kept: [IRect] = []
        var created: [IRect] = []

        for r in free {
            guard r.intersects(placed) else {
                kept.append(r)
                continue
            }

            if placed.x > r.x { created.append(IRect(x: r.x, y: r.y, w: placed.x - r.x, h: r.h)) }
            if placed.maxX < r.maxX { created.append(IRect(x: placed.maxX, y: r.y, w: r.maxX - placed.maxX, h: r.h)) }
            if placed.y > r.y { created.append(IRect(x: r.x, y: r.y, w: r.w, h: placed.y - r.y)) }
            if placed.maxY < r.maxY { created.append(IRect(x: r.x, y: placed.maxY, w: r.w, h: r.maxY - placed.maxY)) }
        }

        // Quitar rectángulos libres contenidos en otros (solo hace falta comparar con los nuevos)
        var uniqueCreated: [IRect] = []

        for (i, c) in created.enumerated() {
            let insideOther = created.enumerated().contains { j, o in
                j != i && o.contains(c) && (o != c || j < i)
            }
            if !insideOther && !kept.contains(where: { $0.contains(c) }) { uniqueCreated.append(c) }
        }

        kept.removeAll { k in uniqueCreated.contains { $0.contains(k) } }
        free = kept + uniqueCreated
        return placed
    }
}
