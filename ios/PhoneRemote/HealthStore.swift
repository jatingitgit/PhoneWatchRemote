import SwiftUI
import Combine

struct HealthSnapshot: Equatable {
    var battery = -1
    var charging = false
    var heartRate = -1
    var heartAgeMin = 0
    var steps = -1
    var calories = -1
    var distance = -1
    var floors = -1
    var time: Date? = nil
}

struct HealthMetric: Identifiable {
    let id: Int
    let key: String
    let title: String
    let symbol: String
}

/// Holds which numbers the island shows, how often they refresh, and the latest numbers from the watch.
final class HealthStore: ObservableObject {

    static let intervals = [1, 2, 5, 10, 15, 30, 60]

    static let metrics: [HealthMetric] = [
        HealthMetric(id: 1, key: "battery", title: "Watch battery", symbol: "battery.100"),
        HealthMetric(id: 2, key: "heart", title: "Heart rate", symbol: "heart.fill"),
        HealthMetric(id: 4, key: "steps", title: "Footsteps", symbol: "shoeprints.fill"),
        HealthMetric(id: 8, key: "calories", title: "Calories burned", symbol: "flame.fill"),
        HealthMetric(id: 16, key: "distance", title: "Distance", symbol: "location.fill"),
        HealthMetric(id: 32, key: "floors", title: "Floors climbed", symbol: "mountain.2.fill")
    ]

    @Published var snapshot = HealthSnapshot()
    @Published var mask: Int
    @Published var minutes: Int
    @Published var rotate: Bool = (UserDefaults.standard.object(forKey: "rotate_on") as? Bool) ?? true
    @Published var rotateSec: Int = (UserDefaults.standard.object(forKey: "rotate_sec") as? Int) ?? 8
    static let rotateOptions = [5, 8, 10, 15, 30, 60]

    private weak var ble: BluetoothManager?
    private var cancellables = Set<AnyCancellable>()

    init() {
        let d = UserDefaults.standard
        mask = (d.object(forKey: "health_mask") as? Int) ?? 7
        minutes = (d.object(forKey: "health_minutes") as? Int) ?? 5
    }

    func attach(ble: BluetoothManager) {
        if !cancellables.isEmpty { return }
        self.ble = ble
        ble.frameObservers.append { [weak self] type, payload in
            guard type == 0x48, let text = String(data: payload, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                self?.parse(text)
            }
        }
        ble.$linkReady
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ready in
                if ready {
                    self?.sendSettings()
                }
            }
            .store(in: &cancellables)
    }

    func isOn(_ bit: Int) -> Bool {
        return (mask & bit) != 0
    }

    func toggle(_ bit: Int) {
        mask ^= bit
        save()
    }

    func setMinutes(_ m: Int) {
        minutes = m
        save()
        sendSettings()
    }

    func setRotate(_ on: Bool) {
        rotate = on
        UserDefaults.standard.set(on, forKey: "rotate_on")
        sendSettings()
    }

    func setRotateSec(_ s: Int) {
        rotateSec = s
        UserDefaults.standard.set(s, forKey: "rotate_sec")
        sendSettings()
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(mask, forKey: "health_mask")
        d.set(minutes, forKey: "health_minutes")
    }

    /// The watch always sends every number, so this screen can show them all. The toggles only choose what the island shows.
    func sendSettings() {
        ble?.send("HS 63 \(minutes)")
        ble?.send("IR \(rotate ? rotateSec : 0)")
    }

    func requestNow() {
        sendSettings()
    }

    private func formatted(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    func valueText(_ key: String) -> String {
        let s = snapshot
        switch key {
        case "battery":
            if s.battery < 0 { return "--" }
            return "\(s.battery)%" + (s.charging ? " (charging)" : "")
        case "heart":
            return s.heartRate > 0 ? "\(s.heartRate) bpm" : "--"
        case "steps":
            return s.steps >= 0 ? formatted(s.steps) : "--"
        case "calories":
            return s.calories >= 0 ? "\(s.calories) kcal" : "--"
        case "distance":
            return s.distance >= 0 ? String(format: "%.2f km", Double(s.distance) / 1000.0) : "--"
        case "floors":
            return s.floors >= 0 ? "\(s.floors)" : "--"
        default:
            return "--"
        }
    }

    func islandItems() -> [IslandItem] {
        let s = snapshot
        var out: [IslandItem] = []
        for m in HealthStore.metrics where isOn(m.id) {
            switch m.key {
            case "battery":
                out.append(IslandItem(
                    kind: "battery",
                    text: s.battery >= 0 ? "\(s.battery)%" : "--",
                    progress: s.battery >= 0 ? Double(s.battery) / 100.0 : -1
                ))
            case "heart":
                out.append(IslandItem(kind: "heart", text: s.heartRate > 0 ? "\(s.heartRate)" : "--", progress: -1))
            case "steps":
                out.append(IslandItem(kind: "steps", text: s.steps >= 0 ? formatted(s.steps) : "--", progress: -1))
            case "calories":
                out.append(IslandItem(kind: "calories", text: s.calories >= 0 ? "\(s.calories) kcal" : "--", progress: -1))
            case "distance":
                let km = s.distance >= 0 ? String(format: "%.1f km", Double(s.distance) / 1000.0) : "--"
                out.append(IslandItem(kind: "distance", text: km, progress: -1))
            case "floors":
                out.append(IslandItem(kind: "floors", text: s.floors >= 0 ? "\(s.floors)" : "--", progress: -1))
            default:
                break
            }
        }
        return out
    }

    static func color(for key: String) -> Color {
        switch key {
        case "heart": return Color(red: 1.0, green: 0.25, blue: 0.35)
        case "steps": return Color(red: 0.15, green: 0.72, blue: 0.33)
        case "calories": return Color.orange
        case "distance": return Color(red: 0.2, green: 0.55, blue: 0.95)
        case "floors": return Color(red: 0.6, green: 0.4, blue: 0.95)
        default: return Color.green
        }
    }

    static func symbol(for key: String) -> String {
        for m in metrics where m.key == key {
            return m.symbol
        }
        return "circle.fill"
    }

    private func parse(_ text: String) {
        var s = HealthSnapshot()
        for part in text.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map { String($0) }
            guard kv.count == 2 else { continue }
            let nums = kv[1].split(separator: ",").map { Double($0) ?? -1 }
            let first = nums.first ?? -1
            switch kv[0] {
            case "b":
                s.battery = Int(first)
                s.charging = nums.count > 1 && nums[1] == 1
            case "h":
                s.heartRate = Int(first)
                s.heartAgeMin = nums.count > 1 ? Int(nums[1]) : 0
            case "s": s.steps = Int(first)
            case "c": s.calories = Int(first)
            case "d": s.distance = Int(first)
            case "f": s.floors = Int(first)
            default: break
            }
        }
        s.time = Date()
        snapshot = s
    }
}
