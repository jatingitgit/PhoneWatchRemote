import ActivityKit
import WidgetKit
import SwiftUI

@main
struct IslandBundle: WidgetBundle {
    var body: some Widget {
        IslandLiveActivity()
    }
}

private func symbolName(_ kind: String) -> String {
    switch kind {
    case "battery": return "battery.100"
    case "heart": return "heart.fill"
    case "steps": return "shoeprints.fill"
    case "calories": return "flame.fill"
    case "distance": return "location.fill"
    case "floors": return "mountain.2.fill"
    case "edit": return "slider.horizontal.3"
    default: return "circle.fill"
    }
}

private func islandItemColor(_ item: IslandItem) -> Color {
    switch item.kind {
    case "battery":
        if item.progress < 0 { return Color.gray }
        if item.progress >= 0.5 { return Color.green }
        if item.progress >= 0.2 { return Color.yellow }
        return Color.red
    case "heart": return Color(red: 1.0, green: 0.25, blue: 0.35)
    case "steps": return Color(red: 0.2, green: 0.85, blue: 0.4)
    case "calories": return Color.orange
    case "distance": return Color(red: 0.3, green: 0.7, blue: 1.0)
    case "floors": return Color(red: 0.7, green: 0.5, blue: 1.0)
    case "edit": return Color.orange
    default: return Color.white
    }
}

private func isWide(_ item: IslandItem) -> Bool {
    return item.icon != nil && item.w > 120
}

private func clamped(_ item: IslandItem, _ maxScale: Double) -> IslandItem {
    var c = item
    c.scale = min(c.scale, maxScale)
    return c
}

/// In the small compact and minimal views a wide image is replaced by the built-in symbol.
private func compactItem(_ item: IslandItem) -> IslandItem {
    var c = clamped(item, 1.15)
    if isWide(item) {
        c.icon = nil
    }
    return c
}

/// A built-in symbol, an emoji, or the user's own image.
struct ItemIcon: View {
    let item: IslandItem
    let live: Bool
    let base: CGFloat
    let maxW: CGFloat
    let maxH: CGFloat

    var body: some View {
        let s = base * CGFloat(item.scale)
        if let data = item.icon, let ui = UIImage(data: data) {
            let bw = min(maxW, CGFloat(item.w > 0 ? item.w : Double(s)))
            let bh = min(maxH, CGFloat(item.h > 0 ? item.h : Double(s)))
            Image(uiImage: ui)
                .resizable()
                .interpolation(item.crisp ? Image.Interpolation.none : Image.Interpolation.high)
                .scaledToFit()
                .frame(width: bw, height: bh)
                .opacity(live ? 1.0 : 0.4)
        } else if item.symbol.hasPrefix("emoji:") {
            Text(String(item.symbol.dropFirst(6)))
                .font(.system(size: s * 0.9))
                .opacity(live ? 1.0 : 0.4)
        } else {
            Image(systemName: item.symbol.hasPrefix("sf:") ? String(item.symbol.dropFirst(3)) : symbolName(item.kind))
                .font(.system(size: s * 0.85, weight: .bold))
                .foregroundColor(live ? islandItemColor(item) : Color.gray)
        }
    }
}

struct ItemTile: View {
    let item: IslandItem
    let live: Bool

    var body: some View {
        VStack(spacing: 2) {
            ItemIcon(item: clamped(item, 1.4), live: live, base: 24, maxW: 110, maxH: 60)
            Text(live ? item.text : "--")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A wide image gets a whole row so it can use the full width of the island.
struct WideTile: View {
    let item: IslandItem
    let live: Bool

    var body: some View {
        VStack(spacing: 2) {
            ItemIcon(item: item, live: live, base: 24, maxW: 340, maxH: 80)
            Text(live ? item.text : "--")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

struct TileGrid: View {
    let items: [IslandItem]
    let live: Bool

    var body: some View {
        let wide = items.filter { isWide($0) }
        let normal = items.filter { !isWide($0) }
        let first = Array(normal.prefix(3))
        let second = Array(normal.dropFirst(3).prefix(3))
        VStack(spacing: 8) {
            if items.isEmpty {
                Text("Choose what to show in the Phone Remote app")
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
            }
            ForEach(wide, id: \.kind) { item in
                WideTile(item: item, live: live)
            }
            if !first.isEmpty {
                HStack(spacing: 6) {
                    ForEach(first, id: \.kind) { item in
                        ItemTile(item: item, live: live)
                    }
                }
            }
            if !second.isEmpty {
                HStack(spacing: 6) {
                    ForEach(second, id: \.kind) { item in
                        ItemTile(item: item, live: live)
                    }
                }
            }
        }
    }
}

struct FooterLine: View {
    let state: IslandAttributes.ContentState
    let stale: Bool

    var body: some View {
        if !state.connected {
            Text("Watch not connected")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        } else if state.editing {
            Text("Editing: \(state.tool)")
                .font(.system(size: 12))
                .foregroundColor(.orange)
        } else if stale {
            Text("No recent update")
                .font(.system(size: 12))
                .foregroundColor(.gray)
        } else {
            HStack(spacing: 4) {
                Text("Updated")
                Text(state.updated, style: .time)
                Text("- every \(state.intervalMin) min")
            }
            .font(.system(size: 12))
            .foregroundColor(Color(white: 0.75))
        }
    }
}

struct LockScreenView: View {
    let state: IslandAttributes.ContentState
    let stale: Bool

    var body: some View {
        VStack(spacing: 8) {
            TileGrid(items: state.items, live: state.connected && !stale)
            FooterLine(state: state, stale: stale)
        }
        .padding(14)
    }
}

struct IslandLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: IslandAttributes.self) { context in
            LockScreenView(state: context.state, stale: context.isStale)
        } dynamicIsland: { context in
            let live = context.state.connected && !context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Circle()
                        .fill(live ? Color.green : Color.gray)
                        .frame(width: 10, height: 10)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.watchName)
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        TileGrid(items: context.state.items, live: live)
                        FooterLine(state: context.state, stale: context.isStale)
                    }
                }
            } compactLeading: {
                if let first = context.state.items.first {
                    ItemIcon(item: compactItem(first), live: live, base: 18, maxW: 50, maxH: 34)
                } else {
                    Image(systemName: "applewatch")
                        .foregroundColor(.gray)
                }
            } compactTrailing: {
                Text(live ? (context.state.items.first?.text ?? "--") : "--")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
            } minimal: {
                if let first = context.state.items.first {
                    ItemIcon(item: compactItem(first), live: live, base: 16, maxW: 34, maxH: 34)
                } else {
                    Image(systemName: "applewatch")
                        .foregroundColor(.gray)
                }
            }
            .keylineTint(Color.green)
        }
    }
}
