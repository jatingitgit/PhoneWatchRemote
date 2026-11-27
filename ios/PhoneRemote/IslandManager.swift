import SwiftUI
import ActivityKit
import Combine

/// Starts the Dynamic Island activity and keeps it up to date with the watch.
final class IslandManager: ObservableObject {

    @Published var statusText = "not started"
    @Published var isRunning = false

    private var activity: Activity<IslandAttributes>?
    private var cancellables = Set<AnyCancellable>()
    private weak var ble: BluetoothManager?
    private weak var remote: RemoteModel?
    private weak var health: HealthStore?
    private var settings: FeatureSettings?
    private var lastSent: IslandAttributes.ContentState?
    private var pending = false
    private var timer: Timer?

    func attach(ble: BluetoothManager, remote: RemoteModel, settings: FeatureSettings, health: HealthStore) {
        if !cancellables.isEmpty { return }
        self.ble = ble
        self.remote = remote
        self.settings = settings
        self.health = health

        let triggers: [AnyPublisher<Void, Never>] = [
            ble.$connectedName.map { _ in () }.eraseToAnyPublisher(),
            remote.$mode.map { _ in () }.eraseToAnyPublisher(),
            remote.$lastEditIndex.map { _ in () }.eraseToAnyPublisher(),
            remote.$editValues.map { _ in () }.eraseToAnyPublisher(),
            health.$snapshot.map { _ in () }.eraseToAnyPublisher(),
            health.$mask.map { _ in () }.eraseToAnyPublisher(),
            health.$minutes.map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(triggers)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.scheduleUpdate() }
            .store(in: &cancellables)

        settings.$values
            .map { $0["island"] ?? true }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.push(force: true) }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.push(force: true)
        }
        timer = Timer.scheduledTimer(withTimeInterval: 240, repeats: true) { [weak self] _ in
            self?.push(force: true)
        }
        DispatchQueue.main.async { [weak self] in
            self?.push(force: true)
        }
    }

    func restart() {
        statusText = "starting..."
        push(force: true)
    }

    private func scheduleUpdate() {
        if pending { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.pending = false
            self?.push(force: false)
        }
    }

    private func number(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func buildItems() -> [IslandItem] {
        guard let h = health else { return [] }
        let s = h.snapshot
        var out: [IslandItem] = []
        if h.isOn(HealthStore.bitBattery) {
            out.append(IslandItem(
                kind: "battery",
                text: s.battery >= 0 ? "\(s.battery)%" : "--",
                progress: s.battery >= 0 ? Double(s.battery) / 100.0 : -1
            ))
        }
        if h.isOn(HealthStore.bitHeart) {
            out.append(IslandItem(kind: "heart", text: s.heartRate > 0 ? "\(s.heartRate)" : "--", progress: -1))
        }
        if h.isOn(HealthStore.bitSteps) {
            out.append(IslandItem(kind: "steps", text: s.steps >= 0 ? number(s.steps) : "--", progress: -1))
        }
        if h.isOn(HealthStore.bitCalories) {
            out.append(IslandItem(kind: "calories", text: s.calories >= 0 ? "\(s.calories) kcal" : "--", progress: -1))
        }
        if h.isOn(HealthStore.bitDistance) {
            let km = s.distance >= 0 ? String(format: "%.1f km", Double(s.distance) / 1000.0) : "--"
            out.append(IslandItem(kind: "distance", text: km, progress: -1))
        }
        if h.isOn(HealthStore.bitFloors) {
            out.append(IslandItem(kind: "floors", text: s.floors >= 0 ? "\(s.floors)" : "--", progress: -1))
        }
        return out
    }

    private func currentState() -> IslandAttributes.ContentState {
        let connected = ble?.connectedName != nil
        var items = buildItems()
        var editing = false
        var tool = ""
        if let r = remote, r.mode == .edit, connected {
            editing = true
            let idx = r.lastEditIndex
            tool = EditAttribute(rawValue: idx)?.title ?? ""
            var value = 0
            if idx >= 0 && idx < r.editValues.count {
                value = Int(r.editValues[idx])
            }
            items = [IslandItem(kind: "edit", text: value > 0 ? "+\(value)" : "\(value)", progress: -1)]
        }
        return IslandAttributes.ContentState(
            connected: connected,
            watchName: ble?.connectedName ?? "Watch",
            editing: editing,
            tool: tool,
            items: items,
            updated: health?.snapshot.time ?? Date(),
            intervalMin: health?.minutes ?? 5
        )
    }

    private func staleDate() -> Date {
        let minutes = max(25, Int(Double(health?.minutes ?? 5) * 2.2))
        return Date().addingTimeInterval(Double(minutes) * 60)
    }

    private func alive(_ a: Activity<IslandAttributes>) -> Bool {
        return a.activityState != .ended && a.activityState != .dismissed
    }

    private func ensureStarted() {
        if let a = activity, alive(a) {
            isRunning = true
            return
        }
        activity = nil
        if let existing = Activity<IslandAttributes>.activities.first(where: { alive($0) }) {
            activity = existing
            isRunning = true
            statusText = "running"
            return
        }
        isRunning = false
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            statusText = "Live Activities are off. Turn them on in Settings > Phone Remote > Live Activities."
            return
        }
        guard UIApplication.shared.applicationState == .active else {
            statusText = "Open the app to start the island."
            return
        }
        do {
            let content = ActivityContent(state: currentState(), staleDate: staleDate())
            activity = try Activity.request(
                attributes: IslandAttributes(name: "Watch"),
                content: content,
                pushType: nil
            )
            isRunning = true
            statusText = "running"
        } catch {
            statusText = "could not start: \(error.localizedDescription)"
        }
    }

    private func endActivity() {
        isRunning = false
        statusText = "off"
        let list = Activity<IslandAttributes>.activities
        activity = nil
        lastSent = nil
        for a in list {
            Task {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func push(force: Bool) {
        guard settings?.isOn("island") ?? true else {
            endActivity()
            return
        }
        ensureStarted()
        guard let activity = activity else { return }
        let state = currentState()
        if !force && state == lastSent { return }
        lastSent = state
        let content = ActivityContent(state: state, staleDate: staleDate())
        Task {
            await activity.update(content)
        }
    }
}
