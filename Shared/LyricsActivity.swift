import ActivityKit
import Foundation
struct LyricsActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var line: String
        var reading: String
        var translation: String
        var next: String
    }
    var title: String
    var artist: String
}
