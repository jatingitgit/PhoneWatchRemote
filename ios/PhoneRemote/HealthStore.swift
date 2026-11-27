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

/// Holds which numbers to show and how often, and the latest numbers from the watch.
final class HealthStore: ObservableObject {

    static let bitBattery = 1
    static let bitHeart = 2
    static let bitSteps = 4
    static let bitCalories = 8
    static let bitDistance = 16
    static let bitFloors = 32
    static let intervals = [1, 2, 5, 10, 15, 30, 60]

    @Published var snapshot = HealthSnapshot()
    @Published var mask: Int
    @Published var minutes: Int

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
        sendSettings()
    }

    func setMinutes(_ m: Int) {
        minutes = m
        save()
        sendSettings()
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(mask, forKey: "health_mask")
        d.set(minutes, forKey: "health_minutes")
    }

    func sendSettings() {
        ble?.send("HS \(mask) \(minutes)")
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
