import SwiftUI
import PhotosUI
import AuthenticationServices
import CryptoKit

@main struct PodApp: App {
    var body: some Scene { WindowGroup { PodView() } }
}

struct Row { var title: String; var art: String? = nil; var action: () async -> Void = {} }
struct Screen { enum Kind { case list, flow, now }; var title: String; var kind = Kind.list; var rows: [Row] = []; var index = 0 }
struct Track { var name = "Nothing playing", artist = "", art = "", position = 0.0, duration = 1.0, playing = false }
struct PodError: LocalizedError { var errorDescription: String? }
typealias JSON = [String: Any]

let redirect = "podipod://callback"
let bodies: [(String, Color)] = [("Silver", Color(white: 0.84)), ("Black", Color(white: 0.12)), ("Blue", .blue), ("Pink", .pink), ("Green", .green), ("Red", Color(red: 0.6, green: 0.05, blue: 0.1))]

@MainActor final class Model: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published var stack: [Screen] = []
    @Published var track = Track()
    @Published var message = ""
    @Published var loggedIn = UserDefaults.standard.string(forKey: "refresh") != nil
    @Published var photo: UIImage? = UIImage(contentsOfFile: Model.photoURL.path)
    static let photoURL = URL.documentsDirectory.appending(path: "bg.jpg")
    private var access = "", expires = Date.distantPast, session: ASWebAuthenticationSession?
    private let store = UserDefaults.standard

    override init() { super.init(); stack = [home()] }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    // MARK: Login (PKCE)
    func login(client: String) {
        store.set(client.trimmingCharacters(in: .whitespaces), forKey: "client")
        let verifier = (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        var url = URLComponents(string: "https://accounts.spotify.com/authorize")!
        url.queryItems = ["client_id": store.string(forKey: "client")!, "response_type": "code", "redirect_uri": redirect,
            "code_challenge_method": "S256", "code_challenge": challenge,
            "scope": "user-read-playback-state user-modify-playback-state playlist-read-private playlist-read-collaborative user-library-read"]
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        session = ASWebAuthenticationSession(url: url.url!, callbackURLScheme: "podipod") { back, _ in
            guard let back, let code = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else { return }
            Task { @MainActor in
                do { try await self.grant(["grant_type": "authorization_code", "code": code, "redirect_uri": redirect, "code_verifier": verifier]); self.loggedIn = true }
                catch { self.message = error.localizedDescription }
            }
        }
        session?.presentationContextProvider = self
        session?.start()
    }
    private func grant(_ params: [String: String]) async throws {
        var form = URLComponents()
        form.queryItems = params.merging(["client_id": store.string(forKey: "client") ?? ""]) { a, _ in a }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: request)
        let json = (try JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
        guard let token = json["access_token"] as? String else { throw PodError(errorDescription: json["error_description"] as? String ?? "Login failed") }
        access = token
        expires = Date().addingTimeInterval((json["expires_in"] as? Double ?? 3600) - 60)
        if let r = json["refresh_token"] as? String { store.set(r, forKey: "refresh") }
    }
    func logout() { store.removeObject(forKey: "refresh"); access = ""; expires = .distantPast; loggedIn = false; stack = [home()] }

    // MARK: Web API
    @discardableResult func api(_ path: String, _ method: String = "GET", body: JSON? = nil) async throws -> JSON {
        if Date() > expires { try await grant(["grant_type": "refresh_token", "refresh_token": store.string(forKey: "refresh") ?? ""]) }
        var request = URLRequest(url: URL(string: path.hasPrefix("http") ? path : "https://api.spotify.com/v1" + path)!)
        request.httpMethod = method
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
        let status = (response as! HTTPURLResponse).statusCode
        if status >= 400 { throw PodError(errorDescription: (json["error"] as? JSON)?["message"] as? String ?? "Spotify error \(status)") }
        return json
    }
    func phone() async throws -> String {
        let devices = try await api("/me/player/devices")["devices"] as? [JSON] ?? []
        let phones = devices.filter { $0["type"] as? String == "Smartphone" }
        if let id = (phones.first { $0["is_active"] as? Bool == true } ?? phones.first)?["id"] as? String { return id }
        if let url = URL(string: "spotify:") { await UIApplication.shared.open(url) }
        throw PodError(errorDescription: "Spotify opened. Come back and try again")
    }
    func command(_ path: String, _ method: String = "PUT", body: JSON? = nil) async {
        do {
            let id = try await phone()
            try await api("/me/player/\(path)\(path.contains("?") ? "&" : "?")device_id=\(id)", method, body: body)
            message = ""
            try? await Task.sleep(for: .milliseconds(500))
            await refresh()
        } catch { message = error.localizedDescription }
    }
    func refresh() async {
        guard loggedIn, let json = try? await api("/me/player"), let item = json["item"] as? JSON else { return }
        track = Track(name: item["name"] as? String ?? "", artist: (item["artists"] as? [JSON])?.first?["name"] as? String ?? "",
                      art: cover(item["album"] as? JSON) ?? "", position: json["progress_ms"] as? Double ?? 0,
                      duration: item["duration_ms"] as? Double ?? 1, playing: json["is_playing"] as? Bool ?? false)
    }
    func cover(_ json: JSON?) -> String? { (json?["images"] as? [JSON])?.first?["url"] as? String }

    // MARK: Menus
    func push(_ screen: Screen) { stack.append(screen) }
    func play(_ body: JSON) async { await command("play", body: body); push(Screen(title: "Now Playing", kind: .now)) }
    func load(_ title: String, _ path: String, kind: Screen.Kind = .list, first: [Row] = [], map: @escaping (JSON) -> Row?) async {
        do {
            var rows = first, next: String? = path
            while let p = next, rows.count < 200 {
                let json = try await api(p)
                rows += (json["items"] as? [JSON] ?? []).compactMap(map)
                next = json["next"] as? String
            }
            push(Screen(title: title, kind: kind, rows: rows.isEmpty ? [Row(title: "Nothing here")] : rows))
        } catch { message = error.localizedDescription }
    }
    func albums(_ kind: Screen.Kind) async {
        await load(kind == .flow ? "Cover Flow" : "Albums", "/me/albums?limit=50", kind: kind) { item in
            guard let a = item["album"] as? JSON, let id = a["id"] as? String, let uri = a["uri"] as? String, let name = a["name"] as? String else { return nil }
            return Row(title: name, art: self.cover(a)) {
                await self.load(name, "/albums/\(id)/tracks?limit=50") { t in
                    guard let track = t["uri"] as? String else { return nil }
                    return Row(title: t["name"] as? String ?? "") { await self.play(["context_uri": uri, "offset": ["uri": track]]) }
                }
            }
        }
    }
    func playlists() async {
        await load("Playlists", "/me/playlists?limit=50") { p in
            guard let id = p["id"] as? String, let uri = p["uri"] as? String, let name = p["name"] as? String else { return nil }
            return Row(title: name) {
                let all = Row(title: "Play playlist") { await self.play(["context_uri": uri]) }
                let before = self.stack.count
                await self.load(name, "/playlists/\(id)/items?limit=50", first: [all]) { x in
                    guard let t = (x["item"] ?? x["track"]) as? JSON, let track = t["uri"] as? String else { return nil }
                    return Row(title: t["name"] as? String ?? "") { await self.play(["context_uri": uri, "offset": ["uri": track]]) }
                }
                if self.stack.count == before { self.push(Screen(title: name, rows: [all])); self.message = "" }
            }
        }
    }
    func liked() async {
        var uris: [String] = []
        await load("Liked Songs", "/me/tracks?limit=50") { x in
            guard let t = x["track"] as? JSON, let uri = t["uri"] as? String else { return nil }
            uris.append(uri)
            let n = uris.count - 1
            return Row(title: t["name"] as? String ?? "") { await self.play(["uris": Array(uris[n...].prefix(100))]) }
        }
    }
    func home() -> Screen {
        Screen(title: "Pod", rows: [
            Row(title: "Cover Flow") { await self.albums(.flow) },
            Row(title: "Playlists") { await self.playlists() },
            Row(title: "Liked Songs") { await self.liked() },
            Row(title: "Albums") { await self.albums(.list) },
            Row(title: "Shuffle On") { await self.command("shuffle?state=true") },
            Row(title: "Shuffle Off") { await self.command("shuffle?state=false") },
            Row(title: "Repeat All") { await self.command("repeat?state=context") },
            Row(title: "Repeat Off") { await self.command("repeat?state=off") },
            Row(title: "Now Playing") { self.push(Screen(title: "Now Playing", kind: .now)) },
            Row(title: "Log Out") { self.logout() }])
    }

    // MARK: Wheel
    func scroll(_ step: Int) {
        let top = stack.count - 1
        if stack[top].kind == .now {
            track.position = min(track.duration, max(0, track.position + Double(step) * 5000))
            return
        }
        let new = min(stack[top].rows.count - 1, max(0, stack[top].index + step))
        if new != stack[top].index { stack[top].index = new; UISelectionFeedbackGenerator().selectionChanged() }
    }
    func seek() async { if stack.last?.kind == .now { await command("seek?position_ms=\(Int(track.position))") } }
    func select() async {
        guard let s = stack.last, s.rows.indices.contains(s.index) else { return }
        await s.rows[s.index].action()
    }
    func press(_ button: String) async {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch button {
        case "mid": await select()
        case "menu": if stack.count > 1 { stack.removeLast() }
        case "next": await command("next", "POST")
        case "prev": await command("previous", "POST")
        default: await command(track.playing ? "pause" : "play")
        }
    }
}

func shade(_ top: Color, _ bottom: Color) -> LinearGradient { LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom) }
let gloss = shade(Color(red: 0.42, green: 0.74, blue: 0.98), Color(red: 0.05, green: 0.38, blue: 0.85))
func clock(_ ms: Double) -> String { String(format: "%d:%02d", Int(ms) / 60000, Int(ms) / 1000 % 60) }

struct PodView: View {
    @StateObject private var model = Model()
    @AppStorage("body") private var body_ = 0
    @AppStorage("darkWheel") private var darkWheel = false
    @AppStorage("client") private var client = ""
    @State private var picked: PhotosPickerItem?
    @State private var picking = false
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            screen
                .frame(maxWidth: 350).frame(height: 290)
                .background(.white).foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(shade(.white.opacity(0.18), .clear).frame(height: 90).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false))
                .padding(7)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            Spacer()
            Wheel(model: model, dark: darkWheel)
            Spacer()
            Menu {
                Picker("Case colour", selection: $body_) {
                    ForEach(bodies.indices, id: \.self) { Text(bodies[$0].0).tag($0) }
                }.pickerStyle(.menu)
                Toggle("Black wheel", isOn: $darkWheel)
                Button("Choose photo") { picking = true }
                Button("Remove photo") { model.photo = nil; try? FileManager.default.removeItem(at: Model.photoURL) }
            } label: {
                Image(systemName: "paintpalette.fill").font(.title3).padding(10).background(.thinMaterial, in: Circle())
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                bodies[body_ % bodies.count].1
                if let photo = model.photo { Image(uiImage: photo).resizable().scaledToFill() }
                LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }.ignoresSafeArea()
        }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
        .onReceive(timer) { _ in Task { await model.refresh() } }
        .onChange(of: picked) {
            Task {
                if let data = try? await picked?.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    model.photo = image
                    try? image.jpegData(compressionQuality: 0.8)?.write(to: Model.photoURL)
                }
            }
        }
    }

    @ViewBuilder private var screen: some View {
        if !model.loggedIn {
            VStack(spacing: 14) {
                Text("Connect Spotify").font(.headline)
                TextField("Client ID", text: $client).textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                Text("Redirect URI: \(redirect)").font(.caption).textSelection(.enabled)
                Button("Log in") { model.login(client: client) }.buttonStyle(.borderedProminent).disabled(client.isEmpty)
                Text(model.message).font(.caption)
            }.padding()
        } else if let s = model.stack.last {
            VStack(spacing: 0) {
                status(s.title)
                switch s.kind {
                case .list:
                    if model.stack.count == 1 {
                        HStack(spacing: 0) {
                            list(s).frame(width: 175)
                            art(model.track.art, 175).frame(maxHeight: .infinity).background(.black).clipped()
                                .shadow(color: .black.opacity(0.5), radius: 5)
                        }
                    } else { list(s) }
                case .flow: flow(s)
                case .now: now
                }
            }
        }
    }
    private func status(_ title: String) -> some View {
        let level = UIDevice.current.batteryLevel
        return HStack {
            Image(systemName: model.track.playing ? "play.fill" : "pause.fill").foregroundStyle(.blue)
            Spacer()
            Text(model.message.isEmpty ? title : model.message).lineLimit(2).multilineTextAlignment(.center)
            Spacer()
            Image(systemName: level > 0.6 ? "battery.100percent" : level > 0.3 ? "battery.50percent" : "battery.25percent").foregroundStyle(.green)
        }
        .font(.footnote.bold()).padding(.horizontal, 8).frame(minHeight: 28)
        .background(shade(.white, Color(white: 0.72)))
        .overlay(alignment: .bottom) { Color.gray.frame(height: 1) }
    }
    private func list(_ s: Screen) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(s.rows.indices, id: \.self) { n in
                        let on = n == s.index
                        HStack {
                            Text(s.rows[n].title).lineLimit(1)
                            Spacer()
                            if on { Image(systemName: "chevron.right") }
                        }
                        .font(.system(size: 16, weight: .bold)).padding(.horizontal, 8).frame(height: 32)
                        .foregroundStyle(on ? Color.white : Color.black)
                        .background { if on { gloss } }
                        .id(n)
                    }
                }
            }
            .onChange(of: s.index) { proxy.scrollTo(s.index) }
            .onAppear { proxy.scrollTo(s.index) }
        }.id(s.title)
    }
    private func art(_ url: String?, _ size: CGFloat) -> some View {
        AsyncImage(url: URL(string: url ?? "")) { $0.resizable() } placeholder: {
            ZStack { shade(Color(white: 0.8), Color(white: 0.55)); Image(systemName: "music.note").font(.largeTitle).foregroundStyle(.white) }
        }.frame(width: size, height: size)
    }
    private func mirrored(_ url: String?, _ size: CGFloat) -> some View {
        VStack(spacing: 2) {
            art(url, size)
            art(url, size).scaleEffect(x: 1, y: -1)
                .mask(shade(.black.opacity(0.4), .clear))
                .frame(height: size * 0.3, alignment: .top).clipped()
        }
    }
    private func flow(_ s: Screen) -> some View {
        VStack(spacing: 4) {
            ZStack {
                ForEach(max(0, s.index - 3)...min(s.rows.count - 1, s.index + 3), id: \.self) { n in
                    let d = n - s.index
                    mirrored(s.rows[n].art, 140)
                        .rotation3DEffect(.degrees(d == 0 ? 0 : d > 0 ? -62 : 62), axis: (x: 0, y: 1, z: 0))
                        .offset(x: CGFloat(d) * 32 + CGFloat(d.signum()) * 72)
                        .zIndex(Double(-abs(d)))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped().animation(.snappy, value: s.index)
            Text(s.rows[s.index].title).font(.headline).lineLimit(1).padding([.horizontal, .bottom], 10)
        }.background(.black).foregroundStyle(.white)
    }
    private var now: some View {
        let t = model.track
        let fraction = min(1, max(0, t.position / max(1, t.duration)))
        return VStack(spacing: 10) {
            HStack(spacing: 14) {
                mirrored(t.art, 130).rotation3DEffect(.degrees(14), axis: (x: 0, y: 1, z: 0))
                VStack(alignment: .leading, spacing: 8) {
                    Text(t.name).font(.headline).lineLimit(3)
                    Text(t.artist).font(.subheadline.bold()).foregroundStyle(.gray).lineLimit(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: .infinity)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    shade(Color(white: 0.75), .white)
                    gloss.frame(width: g.size.width * fraction)
                }.clipShape(Capsule()).overlay(Capsule().stroke(.gray))
            }.frame(height: 12)
            HStack { Text(clock(t.position)); Spacer(); Text("-" + clock(max(0, t.duration - t.position))) }
                .font(.caption.bold()).monospacedDigit()
        }.padding(12)
    }
}

struct Wheel: View {
    let model: Model
    let dark: Bool
    @State private var last: Double?
    @State private var travelled = 0.0
    @State private var pending = 0.0
    @State private var started = Date()
    private let size = 290.0

    var body: some View {
        ZStack {
            Circle().fill(dark ? shade(Color(white: 0.2), Color(white: 0.1)) : shade(.white, Color(white: 0.9)))
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            Text("MENU").offset(y: -112)
            Image(systemName: "forward.end.alt.fill").offset(x: 112)
            Image(systemName: "backward.end.alt.fill").offset(x: -112)
            Image(systemName: "playpause.fill").offset(y: 112)
            Circle().fill(dark ? shade(Color(white: 0.12), Color(white: 0.3)) : shade(Color(white: 0.76), Color(white: 0.93)))
                .overlay(Circle().stroke(.black.opacity(0.25), lineWidth: 1))
                .frame(width: 112, height: 112)
        }
        .font(.system(size: 17, weight: .heavy))
        .foregroundStyle(dark ? Color(white: 0.75) : Color(white: 0.55))
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let c = size / 2
                let angle = atan2(v.location.y - c, v.location.x - c) * 180 / .pi
                guard let previous = last else { last = angle; travelled = 0; pending = 0; started = Date(); return }
                var delta = angle - previous
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }
                last = angle
                if hypot(v.startLocation.x - c, v.startLocation.y - c) < 56 { return }
                travelled += abs(delta); pending += delta
                while abs(pending) >= 20 {
                    let step = pending > 0 ? 1 : -1
                    pending -= Double(step) * 20
                    model.scroll(step)
                }
            }
            .onEnded { v in
                last = nil
                if travelled >= 10 { Task { await model.seek() }; return }
                let x = v.location.x - size / 2, y = v.location.y - size / 2
                let button = hypot(x, y) < 56 ? "mid" : abs(x) > abs(y) ? (x > 0 ? "next" : "prev") : (y < 0 ? "menu" : "play")
                if button == "menu" && Date().timeIntervalSince(started) > 0.6 { model.stack = [model.home()]; return }
                Task { await model.press(button) }
            })
    }
}
