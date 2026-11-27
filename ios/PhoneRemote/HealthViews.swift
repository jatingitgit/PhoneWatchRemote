import SwiftUI

struct HealthRow: Identifiable {
    let id: Int
    let title: String
    let symbol: String
}

struct HealthCard: View {
    @EnvironmentObject var health: HealthStore

    private let rows: [HealthRow] = [
        HealthRow(id: HealthStore.bitBattery, title: "Watch battery", symbol: "battery.100"),
        HealthRow(id: HealthStore.bitHeart, title: "Heart rate", symbol: "heart.fill"),
        HealthRow(id: HealthStore.bitSteps, title: "Steps", symbol: "shoeprints.fill"),
        HealthRow(id: HealthStore.bitCalories, title: "Calories", symbol: "flame.fill"),
        HealthRow(id: HealthStore.bitDistance, title: "Distance", symbol: "location.fill"),
        HealthRow(id: HealthStore.bitFloors, title: "Floors", symbol: "mountain.2.fill")
    ]

    private var lastText: String {
        guard let t = health.snapshot.time else { return "No data from the watch yet" }
        let f = DateFormatter()
        f.timeStyle = .short
        return "Last data from the watch: " + f.string(from: t)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Health on the island")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.black)
            Text("Choose what the island shows. The watch sends these numbers over Bluetooth only.")
                .font(.system(size: 13))
                .foregroundColor(.gray)
            ForEach(rows) { row in
                Toggle(isOn: Binding(
                    get: { health.isOn(row.id) },
                    set: { _ in health.toggle(row.id) }
                )) {
                    Label(row.title, systemImage: row.symbol)
                        .font(.system(size: 15))
                        .foregroundColor(.black)
                }
                .tint(.black)
            }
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
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black)
                        .cornerRadius(10)
                }
            }
            Text(lastText)
                .font(.system(size: 12))
                .foregroundColor(.gray)
        }
        .padding(14)
        .background(Color(white: 0.96))
        .cornerRadius(14)
    }
}
