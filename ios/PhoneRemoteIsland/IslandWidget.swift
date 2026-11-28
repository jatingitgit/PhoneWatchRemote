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

/// The number that is showing right now (the first one, or the current one while taking turns).
private func activeItem(_ s: IslandAttributes.ContentState) -> IslandItem? {
    if s.items.isEmpty { return nil }
    if s.rotate && s.items.count > 1 {
        let n = s.items.count
        return s.items[((s.activeIndex % n) + n) % n]
    }
    return s.items.first
}

private let slideSpring = Animation.spring(response: 0.4, dampingFraction: 0.85)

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
            ItemIcon(item: item, live: live, base: 24, maxW: 400, maxH: 80)
            Text(live ? item.text : "--")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One number shown big, used while the numbers take turns.
struct BigTile: View {
    let item: IslandItem
    let live: Bool

    var body: some View {
        if isWide(item) {
            VStack(spacing: 4) {
                ItemIcon(item: item, live: live, base: 34, maxW: 400, maxH: 80)
                Text(live ? item.text : "--")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
            }
        } else {
            HStack(spacing: 12) {
                ItemIcon(item: clamped(item, 1.4), live: live, base: 38, maxW: 120, maxH: 70)
                Text(live ? item.text : "--")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
        }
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

/// Shows one number at a time. The next one slides in from the right.
struct RotatingTile: View {
    let state: IslandAttributes.ContentState
    let live: Bool

    var body: some View {
        let n = state.items.count
        let idx = n > 0 ? ((state.activeIndex % n) + n) % n : 0
        VStack(spacing: 8) {
            if n > 0 {
                ZStack {
                    BigTile(item: state.items[idx], live: live)
                        .id(state.items[idx].kind)
                        .transition(.push(from: .trailing))
                }
                .frame(maxWidth: .infinity)
                .clipped()
                .animation(slideSpring, value: idx)
                HStack(spacing: 6) {
                    ForEach(0..<n, id: \.self) { i in
                        Circle()
                            .fill(i == idx ? Color.white : Color.white.opacity(0.3))
                            .frame(width: 6, height: 6)
                    }
                }
            }
        }
    }
}

struct Panel: View {
    let state: IslandAttributes.ContentState
    let live: Bool

    var body: some View {
        if state.rotate && state.items.count > 1 && !state.editing {
            RotatingTile(state: state, live: live)
        } else {
            TileGrid(items: state.items, live: live)
        }
    }
}

struct CompactLead: View {
    let state: IslandAttributes.ContentState
    let live: Bool
    let base: CGFloat
    let maxW: CGFloat
    let maxH: CGFloat

    var body: some View {
        if let item = activeItem(state) {
            ItemIcon(item: compactItem(item), live: live, base: base, maxW: maxW, maxH: maxH)
                .id(item.kind)
                .transition(.push(from: .trailing))
                .animation(slideSpring, value: state.activeIndex)
        } else {
            Image(systemName: "applewatch")
                .foregroundColor(.gray)
        }
    }
}

struct CompactTrail: View {
    let state: IslandAttributes.ContentState
    let live: Bool

    var body: some View {
        if let item = activeItem(state) {
            Text(live ? item.text : "--")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .id(item.kind)
                .transition(.push(from: .trailing))
                .animation(slideSpring, value: state.activeIndex)
        } else {
            Text("--")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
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
            Panel(state: state, live: state.connected && !stale)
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
                        Panel(state: context.state, live: live)
                        FooterLine(state: context.state, stale: context.isStale)
                    }
                }
            } compactLeading: {
                CompactLead(state: context.state, live: live, base: 18, maxW: 58, maxH: 34)
            } compactTrailing: {
                CompactTrail(state: context.state, live: live)
            } minimal: {
                CompactLead(state: context.state, live: live, base: 16, maxW: 34, maxH: 34)
            }
            .keylineTint(Color.green)
        }
    }
}
