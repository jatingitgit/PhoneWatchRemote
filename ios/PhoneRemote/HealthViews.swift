import SwiftUI

/// The card on the main screen that opens the Health screen.
struct HealthLinkCard: View {
    @EnvironmentObject var health: HealthStore

    private var summary: String {
        let n = HealthStore.metrics.filter { health.isOn($0.id) }.count
        return "\(n) of 6 shown on the Dynamic Island. Tap to choose."
    }

    var body: some View {
        NavigationLink {
            HealthScreen()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.black)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Health")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.black)
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.gray)
            }
            .padding(14)
            .background(Color(white: 0.96))
            .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }
}

struct HealthScreen: View {
    @EnvironmentObject var health: HealthStore
    @EnvironmentObject var ble: BluetoothManager
    @EnvironmentObject var island: IslandManager

    private var lastText: String {
        guard let t = health.snapshot.time else { return "nothing yet" }
        let f = DateFormatter()
        f.timeStyle = .medium
        return f.string(from: t)
    }

    private func statusLine(_ title: String, _ value: String, _ ok: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(ok ? Color.green : Color.orange)
                .frame(width: 9, height: 9)
                .padding(.top, 5)
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(.black)
            Spacer()
            Text(value)
                .font(.system(size: 13))
                .foregroundColor(.gray)
                .multilineTextAlignment(.trailing)
        }
    }

    private var previewStrip: some View {
        let items = health.islandItems()
        return VStack(alignment: .leading, spacing: 6) {
            Text("What the island shows now")
                .font(.system(size: 13))
                .foregroundColor(.gray)
            HStack(spacing: 14) {
                if items.isEmpty {
                    Text("Nothing selected")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                }
                ForEach(items, id: \.kind) { item in
                    HStack(spacing: 5) {
                        Image(systemName: HealthStore.symbol(for: item.kind))
                            .foregroundColor(HealthStore.color(for: item.kind))
                        Text(item.text)
                            .foregroundColor(.white)
                            .font(.system(size: 14, weight: .semibold))
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color.black)
            .clipShape(Capsule())
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            statusLine("Watch", ble.connectedName ?? "not connected", ble.connectedName != nil)
            statusLine("Data link", ble.linkReady ? "ready" : "not ready", ble.linkReady)
            statusLine("Last numbers from the watch", lastText, health.snapshot.time != nil)
            statusLine("Dynamic Island", island.statusText, island.isRunning)
            HStack(spacing: 10) {
                Button("Ask the watch now") {
                    health.requestNow()
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black)
                .cornerRadius(10)
                if !island.isRunning {
                    Button("Start island") {
                        island.restart()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(white: 0.85))
                    .cornerRadius(10)
                }
            }
            if health.snapshot.time == nil {
                Text("Nothing received yet. On the watch: open the app, tap the heart circle and allow both pop-ups. Then press Ask the watch now.")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            }
        }
        .padding(14)
        .background(Color(white: 0.96))
        .cornerRadius(14)
    }

    private func metricRow(_ m: HealthMetric) -> some View {
        HStack(spacing: 12) {
            Image(systemName: m.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(HealthStore.color(for: m.key))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.black)
                Text(health.valueText(m.key))
                    .font(.system(size: 15))
                    .foregroundColor(.gray)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { health.isOn(m.id) },
                set: { _ in health.toggle(m.id) }
            ))
            .labelsHidden()
            .tint(.black)
        }
        .padding(14)
        .background(Color(white: 0.96))
        .cornerRadius(14)
    }

    private var refreshRow: some View {
        HStack {
            Text("Refresh every")
                .font(.system(size: 15))
                .foregroundColor(.black)
            Spacer()
            Menu {
                ForEach(HealthStore.intervals, id: \.self) { m in
                    Button("\(m) min") {
                        health.setMinutes(m)
                    }
                }
            } label: {
                Text("\(health.minutes) min")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.black)
                    .cornerRadius(10)
            }
        }
        .padding(14)
        .background(Color(white: 0.96))
        .cornerRadius(14)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                previewStrip
                statusCard
                Text("Turn a number on to show it on the Dynamic Island.")
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
                ForEach(HealthStore.metrics) { m in
                    metricRow(m)
                }
                refreshRow
                Text("build " + appBuildNumber)
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
            }
            .padding(20)
        }
        .background(Color.white)
        .navigationTitle("Health")
        .onAppear {
            health.requestNow()
        }
    }
}
