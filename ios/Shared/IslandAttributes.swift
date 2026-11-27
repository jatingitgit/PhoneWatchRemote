import ActivityKit
import Foundation

struct IslandItem: Codable, Hashable {
    var kind: String
    var text: String
    var progress: Double
    var symbol: String = ""
    var icon: Data? = nil
    var scale: Double = 1.0
}

/// Shared by the app and the Dynamic Island extension.
struct IslandAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var connected: Bool
        var watchName: String
        var editing: Bool
        var tool: String
        var items: [IslandItem]
        var updated: Date
        var intervalMin: Int
    }

    var name: String
}
