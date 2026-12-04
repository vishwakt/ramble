import AppKit
import SwiftUI

// Draws the Ramble app icon: sound bars that settle into lines of text.
// Regenerate the asset catalog and the 1024 px master after editing:
//   swift design/icon.swift
// Run from the repository root.

let canvas: CGFloat = 1024  // macOS icon grid: an 824 px rounded square centered on a 1024 px canvas
let radius: CGFloat = 185

struct RambleIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.33, blue: 0.96), Color(red: 0.52, green: 0.23, blue: 0.86)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.28), radius: 18, y: 12)
            HStack(alignment: .center, spacing: 34) {
                ForEach([150.0, 300, 420, 240], id: \.self) { height in
                    Capsule().fill(.white).frame(width: 58, height: height)
                }
                VStack(alignment: .leading, spacing: 44) {
                    Capsule().fill(.white.opacity(0.95)).frame(width: 210, height: 58)
                    Capsule().fill(.white.opacity(0.75)).frame(width: 150, height: 58)
                    Capsule().fill(.white.opacity(0.55)).frame(width: 190, height: 58)
                }
                .padding(.leading, 6)
            }
        }
        .frame(width: canvas, height: canvas)
    }
}

@MainActor func png(size: Int) -> Data {
    let renderer = ImageRenderer(content: RambleIcon().scaleEffect(CGFloat(size) / canvas).frame(width: CGFloat(size), height: CGFloat(size)))
    renderer.scale = 1
    return NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
}

MainActor.assumeIsolated {
    let set = URL(fileURLWithPath: "Ramble/Assets.xcassets/AppIcon.appiconset")
    try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
    var images: [[String: String]] = []
    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try! png(size: points * scale).write(to: set.appendingPathComponent(name))
            images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
        }
    }
    let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
        .write(to: set.appendingPathComponent("Contents.json"))
    try! #"{"info":{"author":"xcode","version":1}}"#.data(using: .utf8)!
        .write(to: URL(fileURLWithPath: "Ramble/Assets.xcassets/Contents.json"))
    try! png(size: 1024).write(to: URL(fileURLWithPath: "design/icon-1024.png"))
    print("Wrote Ramble/Assets.xcassets/AppIcon.appiconset and design/icon-1024.png")
}
