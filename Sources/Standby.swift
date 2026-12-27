import SwiftUI

final class Orientation: NSObject, UIApplicationDelegate {
    static var mask: UIInterfaceOrientationMask = .portrait
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { Orientation.mask }
    @MainActor static func turn(_ new: UIInterfaceOrientationMask) {
        mask = new
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: new)) { _ in }
        }
    }
}

struct Look { var name: String; var back: Int?; var buttons: Int; var text: Int; var bar: Int }
let looks = [Look(name: "Match Cover", back: nil, buttons: 0xFFFFFF, text: 0xFFFFFF, bar: 0xFFFFFF),
    Look(name: "Cover + Red", back: nil, buttons: 0xE0453A, text: 0xFFFFFF, bar: 0xE0453A),
    Look(name: "Midnight", back: 0x000000, buttons: 0xFFFFFF, text: 0xDCE4FF, bar: 0x7A5CFF),
    Look(name: "Retro Tape", back: 0xBFD1A0, buttons: 0x344A22, text: 0x172410, bar: 0x344A22),
    Look(name: "Golden", back: 0x000000, buttons: 0xFFB000, text: 0xFFB000, bar: 0x8A5A00),
    Look(name: "Rose Night", back: 0x3A1524, buttons: 0xD6336C, text: 0xFFD9E4, bar: 0xD6336C),
    Look(name: "Teal Depths", back: 0x0E2A2F, buttons: 0x4FD0D0, text: 0xD9F2F2, bar: 0x1F8A8A)]

func hexColour(_ stored: Binding<Int>) -> Binding<Color> {
    Binding(get: { rgb(stored.wrappedValue) }, set: { colour in
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(colour).getRed(&r, green: &g, blue: &b, alpha: &a)
        let red = Int(max(0, min(1, r)) * 255), green = Int(max(0, min(1, g)) * 255), blue = Int(max(0, min(1, b)) * 255)
        stored.wrappedValue = red << 16 | green << 8 | blue
    })
}

struct Queued: Identifiable { let id: Int; var name: String; var art: String }

struct Standby: View {
    @ObservedObject var model: Model
    @AppStorage("sbLook") private var look = 0
    @AppStorage("sbStyle") private var style = 0
    @AppStorage("sbLabels") private var labels = false
    @AppStorage("sbDim") private var dimAfter = 30
    @AppStorage("sbMatch") private var match = true
    @AppStorage("sbBack") private var back = 0x101014
    @AppStorage("sbButtons") private var buttons = 0xFFFFFF
    @AppStorage("sbText") private var text = 0xFFFFFF
    @AppStorage("sbBar") private var bar = 0xFFFFFF
    @Environment(\.scenePhase) private var phase
    @State private var queueOpen = false
    @State private var queue: [Queued] = []
    @State private var touched = Date()
    @State private var dim = false
    @State private var brightness: CGFloat = 0.5
    private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var chosen: Look {
        look < looks.count ? looks[look] : Look(name: "Custom", back: match ? nil : back, buttons: buttons, text: text, bar: bar)
    }
    private var ground: Color { chosen.back.map { rgb($0) } ?? model.coverTheme.bar }

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.height * 0.72, g.size.width * 0.36)
            HStack(spacing: 24) {
                picture(side).frame(width: side, height: side)
                    .overlay { if model.showLyrics { lyrics } }
                    .frame(width: g.size.width * 0.43)
                VStack(spacing: 8) {
                    top
                    Spacer(minLength: 0)
                    if queueOpen { queueList } else { controls }
                    Spacer(minLength: 0)
                    bottom
                }.frame(maxWidth: .infinity)
            }
            .padding(.leading, 34).padding(.trailing, 8).padding(.vertical, 8)
            .frame(width: g.size.width, height: g.size.height)
        }
        .overlay(alignment: .topLeading) {
            Button { model.standby = false } label: { Image(systemName: "xmark").font(.footnote.bold()).frame(width: 32, height: 32) }
        }
        .foregroundStyle(rgb(chosen.text))
        .background {
            ZStack {
                ground
                if style == 4 { AsyncImage(url: URL(string: model.track.art)) { $0.resizable().scaledToFill() } placeholder: { Color.clear }.blur(radius: 40).overlay(.black.opacity(0.45)) }
            }.ignoresSafeArea()
        }
        .simultaneousGesture(TapGesture().onEnded { touched = Date() })
        .overlay { if dim { Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { wake() } } }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            Orientation.turn(.landscape)
            brightness = UIScreen.main.brightness
            UIApplication.shared.isIdleTimerDisabled = true
            touched = Date()
        }
        .onDisappear {
            if dim { UIScreen.main.brightness = brightness }
            UIApplication.shared.isIdleTimerDisabled = false
            Orientation.turn(.portrait)
        }
        .onReceive(clockTimer) { _ in
            if !dim && phase == .active && dimAfter > 0 && Date().timeIntervalSince(touched) > Double(dimAfter) {
                brightness = UIScreen.main.brightness
                UIScreen.main.brightness = min(brightness, 0.2)
                withAnimation(.easeInOut(duration: 1)) { dim = true }
            }
        }
        .onChange(of: phase) { if phase != .active && dim { wake() } }
        .onChange(of: model.track.uri) { if queueOpen { Task { await loadQueue() } } }
    }
    private func wake() {
        UIScreen.main.brightness = brightness
        withAnimation { dim = false }
        touched = Date()
    }
    private var top: some View {
        HStack {
            TimelineView(.everyMinute) { c in Text(c.date.formatted(date: .omitted, time: .shortened)) }
            Spacer()
            Text("\(Int(max(0, UIDevice.current.batteryLevel) * 100))%")
            Image(systemName: UIDevice.current.batteryState == .charging ? "battery.100percent.bolt" : "battery.75percent")
        }.font(.footnote.bold())
    }
    private var controls: some View {
        VStack(spacing: 14) {
            HStack { Spacer(); chip("Lyrics", "quote.bubble", model.showLyrics) { model.showLyrics.toggle(); Task { await model.loadLyrics() } } }
            Text(model.track.name).font(.title2.bold()).lineLimit(2).multilineTextAlignment(.center)
            Text(model.track.artist).font(.headline).opacity(0.7).lineLimit(1)
            HStack(spacing: 34) {
                Button { Task { await model.command("previous", "POST") } } label: { Image(systemName: "backward.fill").font(.title) }
                Button { Task { await model.playPause() } } label: { Image(systemName: model.track.playing ? "pause.fill" : "play.fill").font(.system(size: 44)).frame(width: 60, height: 54) }
                Button { Task { await model.command("next", "POST") } } label: { Image(systemName: "forward.fill").font(.title) }
            }.foregroundStyle(rgb(chosen.buttons))
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let at = model.track.live
                VStack(spacing: 3) {
                    ProgressView(value: min(1, max(0, at / max(1, model.track.duration)))).tint(rgb(chosen.bar))
                    HStack { Text(clock(at)); Spacer(); Text("-" + clock(max(0, model.track.duration - at))) }.font(.caption.bold()).monospacedDigit()
                }
            }
        }
    }
    private var bottom: some View {
        HStack(spacing: 10) {
            chip("Shuffle", "shuffle", model.shuffling) { Task { let on = !model.shuffling; if await model.command("shuffle?state=\(on)") { model.shuffling = on } } }
            chip("Repeat", "repeat.1", model.repeating) { Task { let on = !model.repeating; if await model.command("repeat?state=\(on ? "track" : "off")") { model.repeating = on } } }
            chip("Queue", "list.bullet", queueOpen) { queueOpen.toggle(); if queueOpen { Task { await loadQueue() } } }
        }
    }
    private func chip(_ title: String, _ icon: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { touched = Date(); action() } label: {
            HStack(spacing: 5) { Image(systemName: icon); if labels { Text(title) } }
                .font(.subheadline.bold()).padding(.horizontal, 14).frame(height: 36)
                .background(rgb(chosen.buttons).opacity(on ? 0.4 : 0.14), in: Capsule())
        }
    }
    private var queueList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text(queue.isEmpty ? "Queue is empty" : "Up Next").font(.footnote.bold()).opacity(0.7)
                ForEach(queue) { q in
                    HStack { Art(url: q.art).frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 5)); Text(q.name).font(.subheadline.bold()).lineLimit(1) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func loadQueue() async {
        let found = (try? await model.api("/me/player/queue"))?["queue"] as? [JSON] ?? []
        queue = found.enumerated().map { Queued(id: $0.offset, name: $0.element["name"] as? String ?? "", art: model.cover($0.element["album"] as? JSON) ?? "") }
    }
    @ViewBuilder private func picture(_ side: CGFloat) -> some View {
        if style == 1 {
            TimelineView(.animation(paused: !model.track.playing || dim)) { _ in
                ZStack {
                    Circle().fill(.black)
                    Art(url: model.track.art).frame(width: side * 0.6, height: side * 0.6).clipShape(Circle())
                        .rotationEffect(.degrees((model.track.live * 0.2).truncatingRemainder(dividingBy: 360)))
                    Circle().fill(ground).frame(width: 14, height: 14)
                }
            }
        } else if style == 2 {
            VStack(spacing: 14) {
                VStack { Text(model.track.name).font(.headline); Text(model.track.artist).font(.caption) }
                    .lineLimit(1).foregroundStyle(.black).padding(8).frame(maxWidth: .infinity).background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                TimelineView(.animation(paused: !model.track.playing || dim)) { _ in
                    HStack(spacing: 40) {
                        ForEach(0..<2, id: \.self) { _ in
                            Image(systemName: "gearshape.fill").font(.system(size: 54)).foregroundStyle(.white)
                                .rotationEffect(.degrees((model.track.live / 12).truncatingRemainder(dividingBy: 360)))
                        }
                    }.padding(14).background(.black.opacity(0.35), in: Capsule())
                }
            }.padding(18).frame(width: side, height: side * 0.72).background(model.cover3, in: RoundedRectangle(cornerRadius: 18))
        } else if style == 0 {
            // tilted with a reflection, like Classic on the iPod screen
            VStack(spacing: 2) {
                Art(url: model.track.art).frame(width: side * 0.82, height: side * 0.82)
                Art(url: model.track.art).frame(width: side * 0.82, height: side * 0.82).scaleEffect(x: 1, y: -1)
                    .mask(shade(.black.opacity(0.4), .clear))
                    .frame(height: side * 0.2, alignment: .top).clipped()
            }.rotation3DEffect(.degrees(14), axis: (x: 0, y: 1, z: 0))
        } else {
            Art(url: model.track.art).frame(width: style == 3 ? side : side * 0.9, height: style == 3 ? side : side * 0.9)
                .clipShape(RoundedRectangle(cornerRadius: 14)).shadow(radius: 12)
        }
    }
    private var lyrics: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            let at = model.track.live
            let current = model.lyrics.lastIndex(where: { $0.time >= 0 && $0.time <= at }) ?? 0
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(model.lyrics.indices, id: \.self) { n in
                            Text(model.lyrics[n].text).font(.title3.bold()).multilineTextAlignment(.center)
                                .opacity(model.lyrics[n].time < 0 || n == current ? 1 : 0.4).id(n)
                        }
                    }.frame(maxWidth: .infinity).padding(14)
                }
                .onChange(of: current) { withAnimation { proxy.scrollTo(current, anchor: .center) } }
            }
        }
        .foregroundStyle(.white).background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct StandbySettings: View {
    @AppStorage("sbLook") private var look = 0
    @AppStorage("sbStyle") private var style = 0
    @AppStorage("sbLabels") private var labels = false
    @AppStorage("sbDim") private var dimAfter = 30
    @AppStorage("sbMatch") private var match = true
    @AppStorage("sbBack") private var back = 0x101014
    @AppStorage("sbButtons") private var buttons = 0xFFFFFF
    @AppStorage("sbText") private var text = 0xFFFFFF
    @AppStorage("sbBar") private var bar = 0xFFFFFF
    @AppStorage("autoplay") private var autoplay = false

    var body: some View {
        Section("Standby Mode") {
            Picker("Art style", selection: $style) {
                Text("Classic").tag(0); Text("Vinyl").tag(1); Text("Cassette").tag(2); Text("Big art").tag(3); Text("Backdrop").tag(4)
            }
            Picker("Theme", selection: $look) {
                ForEach(looks.indices, id: \.self) { Text(looks[$0].name).tag($0) }
                Text("Custom").tag(looks.count)
            }
            Toggle("Button text labels", isOn: $labels)
            Picker("Dim after", selection: $dimAfter) {
                Text("10 seconds").tag(10); Text("30 seconds").tag(30); Text("1 minute").tag(60)
                Text("2 minutes").tag(120); Text("5 minutes").tag(300); Text("Never").tag(0)
            }
            if look == looks.count { custom }
        }
        Section("After a searched song") {
            Toggle("Leave it to Spotify Autoplay", isOn: $autoplay)
        }
    }
    @ViewBuilder private var custom: some View {
        Toggle("Background matches cover", isOn: $match)
        if !match { ColorPicker("Background", selection: hexColour($back), supportsOpacity: false) }
        ColorPicker("Buttons", selection: hexColour($buttons), supportsOpacity: false)
        ColorPicker("Text", selection: hexColour($text), supportsOpacity: false)
        ColorPicker("Progress bar", selection: hexColour($bar), supportsOpacity: false)
    }
}
