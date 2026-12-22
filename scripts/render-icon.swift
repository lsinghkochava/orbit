// Renders the flat Orbit app icon: usage `swift scripts/render-icon.swift <out.png> [pixels]`.
// Same shapes as `OrbitMark` in Sources/Orbit/ContentView.swift, on a 1024 grid.
import AppKit
import SwiftUI

func hex(_ value: UInt32) -> Color {
    Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
}

struct Icon: View {
    let tile = hex(0x1E1F22)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous).fill(tile).frame(width: 824, height: 824)
            Circle().stroke(hex(0x8AB4F8), lineWidth: 92).frame(width: 420, height: 420).position(x: 500, y: 524)
            Circle().fill(tile).frame(width: 244, height: 244).position(x: 648, y: 376)
            Circle().fill(.white).frame(width: 160, height: 160).position(x: 648, y: 376)
        }
        .frame(width: 1024, height: 1024)
    }
}

let arguments = CommandLine.arguments
let out = arguments.count > 1 ? arguments[1] : "icon.png"
let pixels = arguments.count > 2 ? Int(arguments[2])! : 1024
MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = CGFloat(pixels) / 1024
    guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("render failed")
    }
    try! png.write(to: URL(fileURLWithPath: out))
}
