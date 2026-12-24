import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main struct PodLive: WidgetBundle { var body: some Widget { PodIsland() } }

struct Record: View {
    let tint: Color
    let art: Data?
    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(.black)
                if let art, let image = UIImage(data: art) { Image(uiImage: image).resizable().clipShape(Circle()).padding(g.size.width * 0.09) }
                else { Circle().fill(tint).padding(g.size.width * 0.14) }
                Circle().stroke(.gray.opacity(0.6), lineWidth: 1)
                Circle().fill(.black).frame(width: g.size.width * 0.14, height: g.size.width * 0.14)
            }
        }
    }
}

typealias State_ = PodAttributes.ContentState
func colour(_ s: State_) -> Color { s.tint.count == 3 ? Color(red: s.tint[0], green: s.tint[1], blue: s.tint[2]) : .blue }

struct Controls: View {
    let playing: Bool
    var body: some View {
        HStack(spacing: 28) {
            Button(intent: PodButtonIntent("previous")) { Image(systemName: "backward.fill") }
            Button(intent: PodButtonIntent("toggle")) { Image(systemName: playing ? "pause.fill" : "play.fill") }
            Button(intent: PodButtonIntent("next")) { Image(systemName: "forward.fill") }
        }.buttonStyle(.plain).font(.title2).foregroundStyle(.white)
    }
}

struct Progress: View {
    let s: State_
    var body: some View {
        Group {
            if s.playing && s.end > s.start { ProgressView(timerInterval: s.start...s.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() } }
            else { Capsule().fill(.gray.opacity(0.4)).frame(height: 4) }
        }.tint(colour(s))
    }
}

struct PodIsland: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PodAttributes.self) { c in
            HStack(spacing: 12) {
                Record(tint: colour(c.state), art: c.state.art).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.state.title).font(.subheadline.bold())
                    Text(c.isStale ? "Open iPod to refresh" : c.state.artist).font(.caption).opacity(0.7)
                    Progress(s: c.state)
                }.lineLimit(1)
            }.padding(12).foregroundStyle(.white).activityBackgroundTint(.black.opacity(0.85))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Record(tint: colour(c.state), art: c.state.art).frame(width: 44, height: 44) }
                DynamicIslandExpandedRegion(.center) {
                    VStack { Text(c.state.title).font(.headline); Text(c.state.artist).font(.caption).opacity(0.7) }.lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) { VStack(spacing: 8) { Progress(s: c.state); Controls(playing: c.state.playing) } }
            } compactLeading: {
                Record(tint: colour(c.state), art: c.state.art).frame(width: 22, height: 22)
            } compactTrailing: {
                Image(systemName: c.state.playing ? "waveform" : "pause.fill").foregroundStyle(colour(c.state))
            } minimal: {
                Record(tint: colour(c.state), art: c.state.art).frame(width: 22, height: 22)
            }
        }
    }
}
