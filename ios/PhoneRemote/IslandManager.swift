import SwiftUI
import ActivityKit
import Combine

/// Starts the Dynamic Island activity and keeps it up to date with the watch.
final class IslandManager: ObservableObject {

    @Published var statusText = "not started"
    @Published var isRunning = false
    @Published var iconNote = ""

    private var activity: Activity<IslandAttributes>?
    private var cancellables = Set<AnyCancellable>()
    private weak var ble: BluetoothManager?
    private weak var remote: RemoteModel?
    private weak var health: HealthStore?
    private var settings: FeatureSettings?
    private var lastSent: IslandAttributes.ContentState?
    private var pending = false
    private var timer: Timer?
    private var rotateTimer: Timer?
    private var rotationIndex = 0
    private var lastAdvance = Date.distantPast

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
            health.$minutes.map { _ in () }.eraseToAnyPublisher(),
            health.$rotate.map { _ in () }.eraseToAnyPublisher(),
            health.$rotateSec.map { _ in () }.eraseToAnyPublisher(),
            IconStore.shared.$version.map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(triggers)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.scheduleUpdate() }
            .store(in: &cancellables)

        health.$rotate.combineLatest(health.$rotateSec)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] on, seconds in
                self?.configureRotation(on: on, seconds: seconds)
            }
            .store(in: &cancellables)

        settings.$values
            .map { $0["island"] ?? true }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.push(force: true) }
            .store(in: &cancellables)

        /// The watch sends a small tick every few seconds while the numbers take turns. It wakes this app so the island can move on.
        ble.eventObservers.append { [weak self] text in
            if text == "TK" {
                DispatchQueue.main.async {
                    self?.advance()
                }
            }
        }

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

    private func configureRotation(on: Bool, seconds: Int) {
        rotateTimer?.invalidate()
        rotateTimer = nil
        lastAdvance = Date.distantPast
        guard on, seconds >= 5 else { return }
        rotateTimer = Timer.scheduledTimer(withTimeInterval: Double(seconds), repeats: true) { [weak self] _ in
            self?.advance()
        }
    }

    /// Moves to the next number. Called by the timer (app open) and by the watch's ticks (app in the background).
    private func advance() {
        guard let h = health, h.rotate else { return }
        let n = h.islandItems().count
        if n <= 1 { return }
        let now = Date()
        if now.timeIntervalSince(lastAdvance) < Double(h.rotateSec) * 0.7 { return }
        lastAdvance = now
        rotationIndex = (rotationIndex + 1) % n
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

    private func encodedSize(_ s: IslandAttributes.ContentState) -> Int {
        return (try? JSONEncoder().encode(s).count) ?? 0
    }

    /// Adds each number's design, size and the user's own images. Apple limits the island data to about 4 KB, so images are shrunk until everything fits.
    private func decorated(_ base: IslandAttributes.ContentState) -> IslandAttributes.ContentState {
        let store = IconStore.shared
        var designed = base
        designed.items = base.items.map { (item: IslandItem) -> IslandItem in
            var c = item
            if item.kind != "edit" {
                c.symbol = store.design(for: item.kind)
                c.scale = store.scale(for: item.kind)
            }
            return c
        }
        let wantsImage = designed.items.contains { $0.kind != "edit" && store.useCustom($0.kind) }
        if !wantsImage {
            iconNote = ""
            return designed
        }
        for px in [128, 112, 96, 80, 64, 56, 48, 40, 32, 24, 16] {
            var trial = designed
            trial.items = designed.items.map { (item: IslandItem) -> IslandItem in
                var c = item
                if item.kind != "edit", store.useCustom(item.kind), let d = store.islandIconData(item.kind, longest: px) {
                    c.icon = d
                    let b = store.box(item.kind)
                    c.w = b.w
                    c.h = b.h
                    c.crisp = store.crisp(item.kind)
                }
                return c
            }
            if encodedSize(trial) <= 3300 {
                iconNote = "your images are sent at up to \(px) px on the long side"
                return trial
            }
        }
        iconNote = "your images are too big for the island, so built-in designs are shown"
        return designed
    }

    private func currentState() -> IslandAttributes.ContentState {
        let connected = ble?.connectedName != nil
        var items = health?.islandItems() ?? []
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
        let n = items.count
        let rotate = (health?.rotate ?? false) && n > 1 && !editing
        let active = n > 0 ? rotationIndex % n : 0
        let state = IslandAttributes.ContentState(
            connected: connected,
            watchName: ble?.connectedName ?? "Watch",
            editing: editing,
            tool: tool,
            items: items,
            updated: health?.snapshot.time ?? Date(),
            intervalMin: health?.minutes ?? 5,
            activeIndex: active,
            rotate: rotate
        )
        return decorated(state)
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
