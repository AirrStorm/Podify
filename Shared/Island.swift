import ActivityKit
import AppIntents

struct PodAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String, artist: String, playing: Bool
        var start: Date, end: Date
        var tint: [Double]
        var art: Data?
    }
}

enum PodRemote { static var run: ((String) async -> Void)? }

struct PodButtonIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "iPod control"
    @Parameter(title: "Command") var command: String
    init() {}
    init(_ command: String) { self.command = command }
    func perform() async throws -> some IntentResult { await PodRemote.run?(command); return .result() }
}
