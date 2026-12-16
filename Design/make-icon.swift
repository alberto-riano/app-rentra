// Genera el icono de Rentra. Uso: swift Design/make-icon.swift Rentra/Assets.xcassets/AppIcon.appiconset/icon.png
import AppKit
import CoreText

let size = 1024
let out = CommandLine.arguments[1]
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ h: UInt32) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255)/255, green: CGFloat(h >> 8 & 255)/255, blue: CGFloat(h & 255)/255, alpha: 1) }

// Fondo azul marino, en la línea de Trackaria y Gastos.
let grad = CGGradient(colorsSpace: cs, colors: [rgb(0x23364D), rgb(0x111E2E)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 0, y: 0), options: [])

// Casa blanca: tejado a dos aguas y cuerpo.
let house = CGMutablePath()
house.move(to: CGPoint(x: 512, y: 830))
house.addLine(to: CGPoint(x: 830, y: 540))
house.addLine(to: CGPoint(x: 740, y: 540))
house.addLine(to: CGPoint(x: 740, y: 200))
house.addLine(to: CGPoint(x: 284, y: 200))
house.addLine(to: CGPoint(x: 284, y: 540))
house.addLine(to: CGPoint(x: 194, y: 540))
house.closeSubpath()
ctx.addPath(house)
ctx.setLineJoin(.round)
ctx.setLineWidth(60)
ctx.setStrokeColor(rgb(0xF4F6F8))
ctx.setFillColor(rgb(0xF4F6F8))
ctx.drawPath(using: .fillStroke)

// € azul marino dentro de la casa.
let base = NSFont.systemFont(ofSize: 290, weight: .black)
let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: 290)!
let attr = NSAttributedString(string: "€", attributes: [.font: font, .foregroundColor: NSColor(cgColor: rgb(0x1A2B40))!])
let line = CTLineCreateWithAttributedString(attr)
let b = CTLineGetImageBounds(line, ctx)
ctx.textPosition = CGPoint(x: 470 - b.midX, y: 440 - b.midY)
CTLineDraw(line, ctx)

// Acento menta: marca de «cobrado» en la esquina, con contorno marino para separarla de la casa.
let check = [CGPoint(x: 640, y: 290), CGPoint(x: 730, y: 200), CGPoint(x: 900, y: 370)]
ctx.setLineCap(.round)
for (color, width) in [(rgb(0x18273A), CGFloat(130)), (rgb(0x5ED6B4), CGFloat(72))] {
    ctx.setStrokeColor(color)
    ctx.setLineWidth(width)
    ctx.addLines(between: check)
    ctx.strokePath()
}

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
