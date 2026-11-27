import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// How an icon looks in the app (built-in symbol, emoji or the user's image).
struct IconGlyph: View {
    let key: String
    let base: CGFloat
    @ObservedObject private var icons = IconStore.shared

    var body: some View {
        let s = base * CGFloat(icons.scale(for: key))
        if icons.useCustom(key), let img = icons.customImage(key) {
            Image(uiImage: img)
                .resizable()
                .scaledToFit()
                .frame(width: s, height: s)
        } else {
            let d = icons.design(for: key)
            if d.hasPrefix("emoji:") {
                Text(String(d.dropFirst(6)))
                    .font(.system(size: s * 0.9))
            } else {
                Image(systemName: String(d.dropFirst(3)))
                    .font(.system(size: s * 0.85, weight: .bold))
                    .foregroundColor(HealthStore.color(for: key))
            }
        }
    }
}

struct IconEditorSheet: View {
    let metric: HealthMetric
    let note: String
    @ObservedObject private var icons = IconStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var showFiles = false
    @State private var message = ""

    private func save(_ data: Data) {
        let ok = icons.setCustom(metric.key, data: data)
        message = ok ? "Saved. Your image is used on the island." : "Could not read that image."
    }

    private func buttonLabel(_ text: String, _ symbol: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Color.black)
        .cornerRadius(12)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 18) {
                        IconGlyph(key: metric.key, base: 40)
                        Text(icons.useCustom(metric.key) ? "Your image" : "Built-in design")
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(20)
                    .background(Color.black)
                    .cornerRadius(16)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Size")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.black)
                        Slider(
                            value: Binding(
                                get: { icons.scale(for: metric.key) },
                                set: { icons.setScale(metric.key, $0) }
                            ),
                            in: 0.6...1.6
                        )
                        .tint(.black)
                    }

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        buttonLabel("Choose from Photos", "photo")
                    }
                    Button {
                        showFiles = true
                    } label: {
                        buttonLabel("Choose from Files (PNG)", "folder")
                    }
                    if icons.hasCustom(metric.key) {
                        Button {
                            icons.removeCustom(metric.key)
                            message = "Back to the built-in design."
                        } label: {
                            Text("Remove my image")
                                .font(.system(size: 15))
                                .foregroundColor(.red)
                        }
                    }
                    if !message.isEmpty {
                        Text(message)
                            .font(.system(size: 14))
                            .foregroundColor(.black)
                    }
                    if !note.isEmpty {
                        Text("Island: " + note)
                            .font(.system(size: 13))
                            .foregroundColor(.gray)
                    }
                    Text("Apple limits the island's data to about 4 KB, so your images are shrunk together until they fit. Simple, bold PNGs with a transparent background work best.")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                }
                .padding(20)
            }
            .background(Color.white)
            .navigationTitle(metric.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .onChange(of: photoItem) { newItem in
                guard let newItem = newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        save(data)
                    } else {
                        message = "Could not load that image."
                    }
                    photoItem = nil
                }
            }
            .fileImporter(
                isPresented: $showFiles,
                allowedContentTypes: [.png, .image],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer {
                        if access {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    if let data = try? Data(contentsOf: url) {
                        save(data)
                    } else {
                        message = "Could not open that file."
                    }
                case .failure:
                    message = "Could not open that file."
                }
            }
        }
        .preferredColorScheme(.light)
    }
}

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
    @ObservedObject private var icons = IconStore.shared
    @State private var editing: HealthMetric?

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
                        IconGlyph(key: item.kind, base: 18)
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

    private func designMenu(_ m: HealthMetric) -> some View {
        Menu {
            ForEach(IconStore.designs(for: m.key)) { d in
                Button {
                    icons.setDesign(m.key, d.id)
                } label: {
                    if d.id.hasPrefix("emoji:") {
                        Text(String(d.id.dropFirst(6)) + "  " + d.label)
                    } else {
                        Label(d.label, systemImage: String(d.id.dropFirst(3)))
                    }
                }
            }
            Divider()
            Button {
                editing = m
            } label: {
                Label("Your own image and size...", systemImage: "photo.on.rectangle")
            }
        } label: {
            HStack(spacing: 4) {
                IconGlyph(key: m.key, base: 26)
                    .frame(minWidth: 30)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.gray)
            }
            .padding(8)
            .background(Color.white)
            .cornerRadius(10)
        }
    }

    private func metricRow(_ m: HealthMetric) -> some View {
        HStack(spacing: 12) {
            designMenu(m)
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
                Text("Turn a number on to show it on the Dynamic Island. Tap an icon's arrow to change its design.")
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
        .sheet(item: $editing) { m in
            IconEditorSheet(metric: m, note: island.iconNote)
        }
    }
}
