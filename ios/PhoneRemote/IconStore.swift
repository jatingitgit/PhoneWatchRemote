import SwiftUI
import UIKit

struct IconDesign: Identifiable, Hashable {
    let id: String
    let label: String
}

/// Remembers which icon design, own image and size each number uses on the island.
final class IconStore: ObservableObject {

    static let shared = IconStore()

    @Published var version = 0

    private let defaults = UserDefaults.standard

    static let defaultDesign: [String: String] = [
        "battery": "sf:battery.100",
        "heart": "sf:heart.fill",
        "steps": "sf:shoeprints.fill",
        "calories": "sf:flame.fill",
        "distance": "sf:location.fill",
        "floors": "sf:mountain.2.fill"
    ]

    static func designs(for key: String) -> [IconDesign] {
        switch key {
        case "battery":
            return [
                IconDesign(id: "sf:battery.100", label: "Battery"),
                IconDesign(id: "sf:bolt.fill", label: "Bolt"),
                IconDesign(id: "sf:bolt.circle.fill", label: "Bolt circle"),
                IconDesign(id: "sf:powerplug.fill", label: "Plug"),
                IconDesign(id: "emoji:🔋", label: "Battery"),
                IconDesign(id: "emoji:⚡", label: "Lightning")
            ]
        case "heart":
            return [
                IconDesign(id: "sf:heart.fill", label: "Heart"),
                IconDesign(id: "sf:heart.circle.fill", label: "Heart circle"),
                IconDesign(id: "sf:waveform.path.ecg", label: "Pulse line"),
                IconDesign(id: "sf:suit.heart.fill", label: "Card heart"),
                IconDesign(id: "emoji:❤️", label: "Red heart"),
                IconDesign(id: "emoji:💓", label: "Beating heart"),
                IconDesign(id: "emoji:💗", label: "Growing heart"),
                IconDesign(id: "emoji:🫀", label: "Anatomical heart")
            ]
        case "steps":
            return [
                IconDesign(id: "sf:shoeprints.fill", label: "Footprints"),
                IconDesign(id: "sf:figure.walk", label: "Walking"),
                IconDesign(id: "sf:figure.run", label: "Running"),
                IconDesign(id: "sf:figure.hiking", label: "Hiking"),
                IconDesign(id: "emoji:👟", label: "Sneaker"),
                IconDesign(id: "emoji:🥾", label: "Boot"),
                IconDesign(id: "emoji:👣", label: "Footprints"),
                IconDesign(id: "emoji:🦶", label: "Foot")
            ]
        case "calories":
            return [
                IconDesign(id: "sf:flame.fill", label: "Flame"),
                IconDesign(id: "sf:flame.circle.fill", label: "Flame circle"),
                IconDesign(id: "sf:fork.knife", label: "Fork and knife"),
                IconDesign(id: "emoji:🔥", label: "Fire"),
                IconDesign(id: "emoji:🍎", label: "Apple")
            ]
        case "distance":
            return [
                IconDesign(id: "sf:location.fill", label: "Arrow"),
                IconDesign(id: "sf:map.fill", label: "Map"),
                IconDesign(id: "sf:signpost.right.fill", label: "Signpost"),
                IconDesign(id: "sf:figure.walk.circle.fill", label: "Walker"),
                IconDesign(id: "emoji:📍", label: "Pin"),
                IconDesign(id: "emoji:🗺️", label: "World map"),
                IconDesign(id: "emoji:🧭", label: "Compass")
            ]
        case "floors":
            return [
                IconDesign(id: "sf:mountain.2.fill", label: "Mountains"),
                IconDesign(id: "sf:building.2.fill", label: "Buildings"),
                IconDesign(id: "sf:arrow.up.right.circle.fill", label: "Up arrow"),
                IconDesign(id: "sf:chevron.up.2", label: "Chevrons"),
                IconDesign(id: "emoji:🪜", label: "Ladder"),
                IconDesign(id: "emoji:⛰️", label: "Mountain"),
                IconDesign(id: "emoji:🏢", label: "Office")
            ]
        default:
            return []
        }
    }

    func design(for key: String) -> String {
        return defaults.string(forKey: "icon_design_" + key) ?? (IconStore.defaultDesign[key] ?? "sf:circle.fill")
    }

    func setDesign(_ key: String, _ id: String) {
        defaults.set(id, forKey: "icon_design_" + key)
        defaults.set(false, forKey: "icon_custom_" + key)
        version += 1
    }

    func scale(for key: String) -> Double {
        let v = defaults.double(forKey: "icon_scale_" + key)
        if v == 0 { return 1.0 }
        return min(1.6, max(0.6, v))
    }

    func setScale(_ key: String, _ value: Double) {
        defaults.set(value, forKey: "icon_scale_" + key)
        version += 1
    }

    private func folder() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func file(_ key: String) -> URL {
        return folder().appendingPathComponent(key + ".png")
    }

    func hasCustom(_ key: String) -> Bool {
        return FileManager.default.fileExists(atPath: file(key).path)
    }

    func useCustom(_ key: String) -> Bool {
        return defaults.bool(forKey: "icon_custom_" + key) && hasCustom(key)
    }

    func customImage(_ key: String) -> UIImage? {
        return UIImage(contentsOfFile: file(key).path)
    }

    private func resized(_ image: UIImage, side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { _ in
            let w = max(image.size.width, 1)
            let h = max(image.size.height, 1)
            let f = min(side / w, side / h)
            let dw = w * f
            let dh = h * f
            image.draw(in: CGRect(x: (side - dw) / 2, y: (side - dh) / 2, width: dw, height: dh))
        }
    }

    func setCustom(_ key: String, data: Data) -> Bool {
        guard let img = UIImage(data: data) else { return false }
        guard let png = resized(img, side: 192).pngData() else { return false }
        do {
            try png.write(to: file(key), options: .atomic)
        } catch {
            return false
        }
        defaults.set(true, forKey: "icon_custom_" + key)
        version += 1
        return true
    }

    func removeCustom(_ key: String) {
        try? FileManager.default.removeItem(at: file(key))
        defaults.set(false, forKey: "icon_custom_" + key)
        version += 1
    }

    /// The user's image at a small size for the island.
    func islandIconData(_ key: String, px: Int) -> Data? {
        guard useCustom(key), let img = customImage(key) else { return nil }
        return resized(img, side: CGFloat(px)).pngData()
    }
}
