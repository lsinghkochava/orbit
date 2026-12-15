// Renders the 1024px Orbit app icon: usage `swift scripts/render-icon.swift <out.png>`.
import AppKit
import SwiftUI

func hex(_ value: UInt32, _ alpha: Double = 1) -> Color {
    Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255).opacity(alpha)
}

struct Icon: View {
    let ringWidth: CGFloat = 620, ringHeight: CGFloat = 190, tilt = -22.0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(RadialGradient(colors: [hex(0x2A44B8), hex(0x1D2E80), hex(0x060708)], center: UnitPoint(x: 0.5, y: 0.62), startRadius: 20, endRadius: 560))
                .frame(width: 824, height: 824)
            stars.frame(width: 824, height: 824).clipShape(RoundedRectangle(cornerRadius: 186, style: .continuous))

            ring.trim(from: 0.5, to: 1).stroke(hex(0xD3E3FD, 0.55), style: StrokeStyle(lineWidth: 20, lineCap: .butt))
                .frame(width: ringWidth, height: ringHeight).rotationEffect(.degrees(tilt))

            Circle()
                .fill(RadialGradient(colors: [hex(0xD3E3FD), hex(0x8AB4F8), hex(0x0B57D0), hex(0x062E6F)], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 4, endRadius: 260))
                .frame(width: 340, height: 340)
                .shadow(color: hex(0x8AB4F8, 0.6), radius: 50)

            ring.trim(from: 0, to: 0.5).stroke(hex(0xFFFFFF, 0.95), style: StrokeStyle(lineWidth: 22, lineCap: .butt))
                .frame(width: ringWidth, height: ringHeight).rotationEffect(.degrees(tilt))

            moon.offset(moonOffset)
        }
        .frame(width: 1024, height: 1024)
    }

    var ring: Ellipse { Ellipse() }

    /// A point on the front half of the tilted ellipse, at 58 degrees past its rightmost point.
    var moonOffset: CGSize {
        let angle = 58.0 * .pi / 180, rad = tilt * .pi / 180
        let x = ringWidth / 2 * cos(angle), y = ringHeight / 2 * sin(angle)
        return CGSize(width: x * cos(rad) - y * sin(rad), height: x * sin(rad) + y * cos(rad))
    }

    var moon: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [hex(0x8FF0C4), hex(0x5ED9A6), hex(0x079669)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "checkmark").font(.system(size: 64, weight: .black)).foregroundStyle(hex(0x062E2A))
        }
        .frame(width: 150, height: 150)
        .shadow(color: hex(0x5ED9A6, 0.7), radius: 30)
    }

    var stars: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x0B17
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 11) / Double(1 << 53)
            }
            for _ in 0..<70 {
                let s = 2 + next() * 5
                context.opacity = 0.25 + next() * 0.65
                context.fill(Path(ellipseIn: CGRect(x: next() * size.width, y: next() * size.height, width: s, height: s)), with: .color(.white))
            }
        }
    }
}

let out = CommandLine.arguments.dropFirst().first ?? "icon.png"
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("render failed")
    }
    try! png.write(to: URL(fileURLWithPath: out))
}
