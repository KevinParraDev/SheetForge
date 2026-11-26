import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Dibuja el icono de la app (1024x1024): baldosa redondeada con degradado y una cuadrícula de frames
let size = 1024
let out = CommandLine.arguments[1]
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Sombra y fondo oscuro
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0x000000, 0.45))
ctx.addPath(tilePath)
ctx.setFillColor(color(0x0E1126))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [color(0x1A1F45), color(0x0B0D1C)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])

// Brillo de color detrás
let glow = CGGradient(colorsSpace: cs, colors: [color(0x9B6BFF, 0.55), color(0x9B6BFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 330, y: 760), startRadius: 0, endCenter: CGPoint(x: 330, y: 760), endRadius: 520, options: [])
let glow2 = CGGradient(colorsSpace: cs, colors: [color(0x38E1FF, 0.45), color(0x38E1FF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow2, startCenter: CGPoint(x: 760, y: 260), startRadius: 0, endCenter: CGPoint(x: 760, y: 260), endRadius: 480, options: [])

// Cuadrícula 3x3 de frames con degradado; uno resaltado
let accent = CGGradient(colorsSpace: cs, colors: [color(0x38E1FF), color(0x9B6BFF)] as CFArray, locations: [0, 1])!
let cell: CGFloat = 170, gap: CGFloat = 34
let origin = CGPoint(x: 512 - (cell * 3 + gap * 2) / 2, y: 512 - (cell * 3 + gap * 2) / 2)
for row in 0..<3 {
    for col in 0..<3 {
        let r = CGRect(x: origin.x + CGFloat(col) * (cell + gap), y: origin.y + CGFloat(row) * (cell + gap), width: cell, height: cell)
        let p = CGPath(roundedRect: r, cornerWidth: 34, cornerHeight: 34, transform: nil)
        let highlighted = row == 1 && col == 1
        ctx.saveGState()
        if highlighted { ctx.setShadow(offset: .zero, blur: 50, color: color(0x38E1FF, 0.9)) }
        ctx.addPath(p)
        ctx.clip()
        if highlighted || (row + col) % 2 == 0 {
            ctx.drawLinearGradient(accent, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [])
            if !highlighted {
                ctx.setFillColor(color(0x0B0D1C, 0.45))
                ctx.fill(r)
            }
        } else {
            ctx.setFillColor(color(0xFFFFFF, 0.1))
            ctx.fill(r)
        }
        ctx.restoreGState()
    }
}

// Pivote en el frame central
ctx.setFillColor(color(0xFF5C7A))
ctx.fillEllipse(in: CGRect(x: 512 - 26, y: origin.y + cell + gap - 26 + 8, width: 52, height: 52))
ctx.setStrokeColor(color(0xFFFFFF))
ctx.setLineWidth(9)
ctx.strokeEllipse(in: CGRect(x: 512 - 26, y: origin.y + cell + gap - 26 + 8, width: 52, height: 52))
ctx.restoreGState()

// Borde fino
ctx.addPath(tilePath)
ctx.setStrokeColor(color(0xFFFFFF, 0.14))
ctx.setLineWidth(4)
ctx.strokePath()

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
