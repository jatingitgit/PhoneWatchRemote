import SwiftUI
import UIKit

struct IconDesign: Identifiable, Hashable {
    let id: String
    let label: String
}

/// Remembers which icon design, own image, size and length each number uses on the island.
final class IconStore: ObservableObject {

    static let shared = IconStore()

    /// About the full width of the expanded island: 376 pt on the large iPhones (Plus and Max), 340 pt on the others.
    static var maxLength: Double {
        let w = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen.bounds.width ?? 393
        return w >= 430 ? 376 : 340
    }
    static let maxHeight = 80.0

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

    // MARK: - Own image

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

    func aspect(_ key: String) -> Double {
        guard let img = customImage(key), img.size.height > 0 else { return 1.0 }
        return max(0.1, Double(img.size.width / img.size.height))
    }

    /// Keeps the image's shape (no square padding). Never enlarges.
    private func fitted(_ image: UIImage, longest: CGFloat) -> UIImage {
        let pw = max(image.size.width * image.scale, 1)
        let ph = max(image.size.height * image.scale, 1)
        let f = min(1, longest / max(pw, ph))
        let size = CGSize(width: max(1, (pw * f).rounded()), height: max(1, (ph * f).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    func setCustom(_ key: String, data: Data) -> Bool {
        guard let img = UIImage(data: data) else { return false }
        guard let png = fitted(img, longest: 512).pngData() else { return false }
        do {
            try png.write(to: file(key), options: .atomic)
        } catch {
            return false
        }
        defaults.set(true, forKey: "icon_custom_" + key)
        defaults.removeObject(forKey: "icon_w_" + key)
        defaults.removeObject(forKey: "icon_h_" + key)
        version += 1
        return true
    }

    func removeCustom(_ key: String) {
        try? FileManager.default.removeItem(at: file(key))
        defaults.set(false, forKey: "icon_custom_" + key)
        defaults.removeObject(forKey: "icon_w_" + key)
        defaults.removeObject(forKey: "icon_h_" + key)
        version += 1
    }

    /// The user's image at a small size for the island (longest side in pixels).
    func islandIconData(_ key: String, longest: Int) -> Data? {
        guard useCustom(key), let img = customImage(key) else { return nil }
        return fitted(img, longest: CGFloat(longest)).pngData()
    }

    // MARK: - Length and height on the island (points)

    func box(_ key: String) -> (w: Double, h: Double) {
        let a = aspect(key)
        var w = defaults.double(forKey: "icon_w_" + key)
        var h = defaults.double(forKey: "icon_h_" + key)
        if w == 0 && h == 0 {
            h = 28
            w = h * a
            if w > IconStore.maxLength {
                w = IconStore.maxLength
                h = w / a
            }
        } else if w == 0 {
            w = h * a
        } else if h == 0 {
            h = w / a
        }
        return (min(IconStore.maxLength, max(16, w)), min(IconStore.maxHeight, max(12, h)))
    }

    func setLength(_ key: String, _ value: Double) {
        let a = aspect(key)
        var w = min(IconStore.maxLength, max(16, value))
        var h = w / a
        if h > IconStore.maxHeight {
            h = IconStore.maxHeight
            w = h * a
        }
        defaults.set(w, forKey: "icon_w_" + key)
        defaults.set(h, forKey: "icon_h_" + key)
        version += 1
    }

    func setHeight(_ key: String, _ value: Double) {
        let a = aspect(key)
        var h = min(IconStore.maxHeight, max(12, value))
        var w = h * a
        if w > IconStore.maxLength {
            w = IconStore.maxLength
            h = w / a
        }
        defaults.set(w, forKey: "icon_w_" + key)
        defaults.set(h, forKey: "icon_h_" + key)
        version += 1
    }

    func crisp(_ key: String) -> Bool {
        return defaults.bool(forKey: "icon_crisp_" + key)
    }

    func setCrisp(_ key: String, _ value: Bool) {
        defaults.set(value, forKey: "icon_crisp_" + key)
        version += 1
    }
}
