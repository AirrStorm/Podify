import SwiftUI
import PhotosUI
import AuthenticationServices
import CryptoKit
import AudioToolbox
import AVFoundation

@main struct PodApp: App {
    init() { URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 300_000_000) }
    @UIApplicationDelegateAdaptor(Orientation.self) private var orientation
    var body: some Scene { WindowGroup { PodView() } }
}

struct Row { var title: String; var art: String? = nil; var pin: String? = nil; var uri: String? = nil; var order = 0; var sub: String? = nil; var action: () async -> Void = {} }
struct Screen { enum Kind { case list, flow, now, brick, doom, discs }; var title: String; var kind = Kind.list; var rows: [Row] = []; var index = 0; var header: String? = nil }
struct Track { var name = "Nothing playing", artist = "", art = "", position = 0.0, duration = 1.0, playing = false, album = "", stamp = Date(), uri = "", artistID = ""
    var live: Double { playing ? min(duration, position + Date().timeIntervalSince(stamp) * 1000) : position } }
struct PodError: LocalizedError { var errorDescription: String?; var status = 0 }
typealias JSON = [String: Any]

let redirect = "podipod://callback"
struct Case { var name: String; var top: Color; var bottom: Color; var darkWheel = false; var wheel: Color? = nil; var centre: Color? = nil; var label: Color? = nil }
struct Theme { var name: String; var bg: Color; var fg: Color; var bar: Color; var accent: Color }
func rgb(_ h: Int) -> Color { Color(red: Double(h >> 16) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
let cases = [Case(name: "Silver", top: rgb(0xEEF0F2), bottom: rgb(0xB4B8BE)), Case(name: "Black", top: rgb(0x404247), bottom: rgb(0x0E0F11), darkWheel: true),
    Case(name: "Blue", top: rgb(0x8CCBF0), bottom: rgb(0x2D75B5)), Case(name: "Pink", top: rgb(0xF9BFD6), bottom: rgb(0xD4497F)),
    Case(name: "Green", top: rgb(0xC9E89A), bottom: rgb(0x6A9E35)), Case(name: "Gold", top: rgb(0xF6E3AE), bottom: rgb(0xB8953F)),
    Case(name: "Purple", top: rgb(0xC3A6EE), bottom: rgb(0x5E3A9E)), Case(name: "Special Red", top: rgb(0x2B2C30), bottom: rgb(0x08080A), darkWheel: false),
    Case(name: "Sunset", top: rgb(0xFFB36B), bottom: rgb(0x7B2A78)), Case(name: "Ocean", top: rgb(0x35D0BA), bottom: rgb(0x10306B), darkWheel: true),
    Case(name: "Space Grey", top: rgb(0x6E7075), bottom: rgb(0x2C2D31), darkWheel: true), Case(name: "Jet Black", top: rgb(0x141416), bottom: .black, darkWheel: true),
    Case(name: "Wine", top: rgb(0x6B1426), bottom: rgb(0x1E050A), darkWheel: true), Case(name: "Deep Forest", top: rgb(0x1F4D35), bottom: rgb(0x07170F), darkWheel: true),
    Case(name: "Ice Blue", top: rgb(0xA8CBE4), bottom: rgb(0x5A89B4), centre: rgb(0x86AFD0)),
    Case(name: "Red Wheel", top: rgb(0x2B2C2F), bottom: rgb(0x0B0B0C), darkWheel: true, wheel: rgb(0xC4251F), centre: rgb(0x151517), label: .white),
    Case(name: "Flat Light", top: rgb(0xEAEBED), bottom: rgb(0xEAEBED), wheel: rgb(0xD7D9DD), centre: rgb(0xEAEBED), label: rgb(0x33363B)),
    Case(name: "Flat Dark", top: rgb(0x101113), bottom: rgb(0x101113), darkWheel: true, wheel: rgb(0x26282C), centre: rgb(0x101113), label: rgb(0xD5D8DD)),
    Case(name: "Match Cover", top: .gray, bottom: .black, darkWheel: true),
    Case(name: "Charcoal", top: rgb(0x3A3D42), bottom: rgb(0x1D1F23), darkWheel: true), Case(name: "Navy", top: rgb(0x24365C), bottom: rgb(0x0E1730), darkWheel: true),
    Case(name: "Plum", top: rgb(0x4A2A52), bottom: rgb(0x1F1026), darkWheel: true), Case(name: "Espresso", top: rgb(0x4A362C), bottom: rgb(0x1F1612), darkWheel: true),
    Case(name: "Dark Teal", top: rgb(0x175058), bottom: rgb(0x08252A), darkWheel: true)]
let themes = [Theme(name: "Classic", bg: .white, fg: .black, bar: rgb(0xD5D8DC), accent: rgb(0x1E6FE0)),
    Theme(name: "Dark", bg: rgb(0x111317), fg: .white, bar: rgb(0x2A2D33), accent: rgb(0x3D7BD9)),
    Theme(name: "Retro Green", bg: rgb(0xBFD1A0), fg: rgb(0x172410), bar: rgb(0xA9BD88), accent: rgb(0x344A22)),
    Theme(name: "Midnight", bg: rgb(0x0B1030), fg: rgb(0xDCE4FF), bar: rgb(0x1B2355), accent: rgb(0x7A5CFF)),
    Theme(name: "Rose", bg: rgb(0xFFF0F4), fg: rgb(0x4A1526), bar: rgb(0xF6CBD8), accent: rgb(0xD6336C)),
    Theme(name: "Amber", bg: .black, fg: rgb(0xFFB000), bar: rgb(0x2A1D00), accent: rgb(0x8A5A00)),
    Theme(name: "OLED Black", bg: .black, fg: .white, bar: rgb(0x121212), accent: rgb(0x3A3A3C)),
    Theme(name: "Graphite", bg: rgb(0x1C1C1E), fg: rgb(0xE5E5EA), bar: rgb(0x2C2C2E), accent: rgb(0x636366)),
    Theme(name: "Blood Red", bg: rgb(0x14070A), fg: rgb(0xF5DADD), bar: rgb(0x2B0D12), accent: rgb(0xA3132B)),
    Theme(name: "Forest Night", bg: rgb(0x07130D), fg: rgb(0xD5EBDD), bar: rgb(0x102519), accent: rgb(0x1F7A48)),
    Theme(name: "Neon", bg: rgb(0x0A0014), fg: rgb(0x7DF9FF), bar: rgb(0x1C0633), accent: rgb(0xC0178C)),
    Theme(name: "Match Cover", bg: rgb(0x1C1C1E), fg: .white, bar: rgb(0x2C2C2E), accent: rgb(0x636366)),
    Theme(name: "Charcoal", bg: rgb(0x26282C), fg: rgb(0xECEDEF), bar: rgb(0x34373D), accent: rgb(0x5C6B80)),
    Theme(name: "Navy Ink", bg: rgb(0x131C33), fg: rgb(0xE1E8FF), bar: rgb(0x1E2A4A), accent: rgb(0x3B5BB5)),
    Theme(name: "Plum Night", bg: rgb(0x25162B), fg: rgb(0xF3E3F8), bar: rgb(0x36213F), accent: rgb(0x8A4A9E)),
    Theme(name: "Espresso", bg: rgb(0x261C17), fg: rgb(0xF2E6DA), bar: rgb(0x382A22), accent: rgb(0x9A6A48)),
    Theme(name: "Deep Teal", bg: rgb(0x0E2A2F), fg: rgb(0xD9F2F2), bar: rgb(0x163C43), accent: rgb(0x1F8A8A))]
struct Preset { var name: String; var shell: String; var screen: String; var style: Int }
let presets = [Preset(name: "Classic Silver", shell: "Silver", screen: "Classic", style: 0),
    Preset(name: "Midnight", shell: "Jet Black", screen: "OLED Black", style: 1),
    Preset(name: "Red Wheel", shell: "Red Wheel", screen: "Blood Red", style: 0),
    Preset(name: "Retro Tape", shell: "Flat Light", screen: "Retro Green", style: 3),
    Preset(name: "Rose Record", shell: "Pink", screen: "Rose", style: 2),
    Preset(name: "Deep Sea", shell: "Ocean", screen: "Midnight", style: 4),
    Preset(name: "Forest", shell: "Deep Forest", screen: "Forest Night", style: 2),
    Preset(name: "Golden Tape", shell: "Gold", screen: "Amber", style: 3),
    Preset(name: "Neon Night", shell: "Purple", screen: "Neon", style: 4),
    Preset(name: "Match Cover", shell: "Match Cover", screen: "Match Cover", style: 4),
    Preset(name: "Charcoal", shell: "Charcoal", screen: "Charcoal", style: 0), Preset(name: "Navy Night", shell: "Navy", screen: "Navy Ink", style: 1),
    Preset(name: "Plum", shell: "Plum", screen: "Plum Night", style: 2), Preset(name: "Coffee", shell: "Espresso", screen: "Espresso", style: 3),
    Preset(name: "Teal Depths", shell: "Dark Teal", screen: "Deep Teal", style: 4)]
struct NeedSpotify: Error {}

@MainActor final class Model: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    var forward = true
    @Published var stack: [Screen] = [] { didSet { if stack.count != oldValue.count { forward = stack.count > oldValue.count } } }
    @Published var track = Track()
    @Published var message = "" { didSet {
        let shown = message
        if !shown.isEmpty { Task { try? await Task.sleep(for: .seconds(3)); if message == shown { message = "" } } }
    } }
    private var memo: [String: (at: Date, json: JSON)] = [:], blocked = Date.distantPast
    @Published var loggedIn = UserDefaults.standard.string(forKey: "refresh") != nil
    @Published var photo: UIImage? = UIImage(contentsOfFile: Model.photoURL.path)
    static let photoURL = URL.documentsDirectory.appending(path: "bg.jpg")
    private var access = "", expires = Date.distantPast, session: ASWebAuthenticationSession?
    private let store = UserDefaults.standard

    static let shared = Model()
    @Published var skipped: Set<String> = []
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
            "scope": "user-read-playback-state user-modify-playback-state playlist-read-private playlist-read-collaborative user-library-read user-follow-read user-follow-modify user-library-modify playlist-modify-public playlist-modify-private user-read-currently-playing user-read-recently-played user-top-read user-read-playback-position"]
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
    func logout() { memo = [:]; store.removeObject(forKey: "device"); store.removeObject(forKey: "refresh"); access = ""; expires = .distantPast; loggedIn = false; stack = [home()] }

    // MARK: Web API
    @discardableResult func api(_ path: String, _ method: String = "GET", body: JSON? = nil) async throws -> JSON {
        let remember = method == "GET" && !path.contains("/me/player")
        if remember, let hit = memo[path], Date().timeIntervalSince(hit.at) < 600 { return hit.json }
        if Date() > expires {
            do { try await grant(["grant_type": "refresh_token", "refresh_token": store.string(forKey: "refresh") ?? ""]) }
            catch is URLError {}
        }
        var request = URLRequest(url: URL(string: path.hasPrefix("http") ? path : "https://api.spotify.com/v1" + path)!)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let file = URL.cachesDirectory.appending(path: SHA256.hash(data: Data(path.utf8)).map { String(format: "%02x", $0) }.joined())
        let keep = method == "GET" && !path.contains("/me/player")
        let data: Data, status: Int
        do {
            let (fresh, response) = try await URLSession.shared.data(for: request)
            data = fresh; status = (response as! HTTPURLResponse).statusCode
            if keep && status == 200 { try? fresh.write(to: file) }
        } catch {
            guard keep, let saved = try? Data(contentsOf: file) else { throw error }
            data = saved; status = 200
        }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
        if status == 429 { blocked = Date().addingTimeInterval(15) }
        if status >= 400 { throw PodError(errorDescription: (json["error"] as? JSON)?["message"] as? String ?? "Spotify error \(status)", status: status) }
        if remember { memo[path] = (Date(), json) }
        return json
    }
    @Published var pins = Set(UserDefaults.standard.stringArray(forKey: "pins") ?? [])
    func pinnedFirst(_ rows: [Row]) -> [Row] {
        rows.sorted { (pins.contains($0.pin ?? "") ? 0 : 1, $0.order) < (pins.contains($1.pin ?? "") ? 0 : 1, $1.order) }
    }
    func togglePin(_ index: Int) {
        let top = stack.count - 1
        guard stack[top].rows.indices.contains(index), let id = stack[top].rows[index].pin else { return }
        if pins.remove(id) == nil { pins.insert(id); flash("Pinned", "pin.fill") } else { flash("Unpinned", "pin.slash") }
        UserDefaults.standard.set(Array(pins), forKey: "pins")
        if stack[top].title != "Playlists" && stack[top].title != "Artists" { return }
        stack[top].rows = pinnedFirst(stack[top].rows)
        stack[top].index = stack[top].rows.firstIndex { $0.pin == id } ?? 0
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    @Published var toast: (text: String, icon: String)?
    @Published var showLyrics = false
    @Published var lyrics: [(time: Double, text: String)] = []
    private var lyricsKey = "", click: Task<Void, Never>?, toastTask: Task<Void, Never>?
    func flash(_ text: String, _ icon: String) {
        toast = (text, icon)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(for: .seconds(1.6)); if !Task.isCancelled { toast = nil } }
    }
    func announce(_ path: String) {
        let known = [("queue", "Added to queue", "text.badge.plus"), ("shuffle?state=true", "Shuffle on", "shuffle"), ("shuffle?state=false", "Shuffle off", "shuffle"),
            ("repeat?state=track", "Repeating this song", "repeat.1"), ("repeat?state=off", "Repeat off", "repeat")]
        if let k = known.first(where: { path.hasPrefix($0.0) }) { flash(k.1, k.2) }
    }
    func centreClick() {
        if stack.last?.kind == .brick { brick.serve += 1; return }
        if stack.last?.kind == .discs { discs.turns += 1; return }
        if let waiting = click {
            waiting.cancel(); click = nil
            showNow(); flash("Now Playing", "music.note")
            return
        }
        click = Task {
            try? await Task.sleep(for: .milliseconds(280))
            if Task.isCancelled { return }
            click = nil
            await select()
        }
    }
    func hold(_ index: Int? = nil) {
        guard let s = stack.last else { return }
        if s.kind == .now {
            showLyrics.toggle(); flash(showLyrics ? "Lyrics on" : "Lyrics off", "quote.bubble")
            Task { await loadLyrics() }
            return
        }
        let i = index ?? s.index
        guard s.rows.indices.contains(i) else { return }
        let row = s.rows[i]
        if row.pin != nil { togglePin(i); return }
        guard let uri = row.uri else { return }
        if s.title == "Up Next" {
            if skipped.remove(uri) == nil { skipped.insert(uri); flash("Will be skipped", "forward.end") } else { flash("Back in the queue", "arrow.uturn.backward") }
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        push(Screen(title: row.title, rows: [
            Row(title: "Add to Queue") { if await self.command("queue?uri=\(uri)", "POST") { self.stack.removeLast() } },
            Row(title: "Play Now") { self.stack.removeLast(); await row.action() }]))
    }
    func loadLyrics() async {
        let t = track, key = t.name + t.artist
        guard showLyrics, key != lyricsKey else { return }
        lyricsKey = key
        lyrics = [(-1, "Finding lyrics…")]
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        url.queryItems = [URLQueryItem(name: "track_name", value: t.name), URLQueryItem(name: "artist_name", value: t.artist)]
        do {
            let (data, _) = try await URLSession.shared.data(from: url.url!)
            let all = (try JSONSerialization.jsonObject(with: data)) as? [JSON] ?? []
            let close = all.sorted { abs(($0["duration"] as? Double ?? 0) - t.duration / 1000) < abs(($1["duration"] as? Double ?? 0) - t.duration / 1000) }
            if key != lyricsKey { return }
            if let synced = close.compactMap({ $0["syncedLyrics"] as? String }).first {
                lyrics = synced.split(separator: "\n").compactMap { line -> (time: Double, text: String)? in
                    let parts = line.dropFirst().split(separator: "]", maxSplits: 1, omittingEmptySubsequences: false)
                    let time = parts.first?.split(separator: ":") ?? []
                    guard parts.count == 2, time.count == 2, let m = Double(time[0]), let sec = Double(time[1]) else { return nil }
                    return ((m * 60 + sec) * 1000, parts[1].trimmingCharacters(in: .whitespaces))
                }
            } else if let plain = close.compactMap({ $0["plainLyrics"] as? String }).first {
                lyrics = plain.split(separator: "\n").map { (-1, String($0)) }
            } else { lyrics = [(-1, "No lyrics found")] }
        } catch { lyrics = [(-1, "Couldn't load lyrics")]; lyricsKey = "" }
    }
    @Published var cover3 = Color.gray
    @Published var coverTheme = themes.first { $0.name == "Match Cover" }!
    private var coloured = ""
    func matchCover() async {
        guard track.art != coloured, let url = URL(string: track.art), let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data)?.cgImage else { return }
        coloured = track.art
        var p = [UInt8](repeating: 0, count: 4)
        p.withUnsafeMutableBytes { buffer in
            CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        cover3 = Color(red: Double(p[0]) / 255, green: Double(p[1]) / 255, blue: Double(p[2]) / 255)
        func tone(_ scale: Double, _ lift: Double = 0) -> Color {
            Color(red: min(1, Double(p[0]) / 255 * scale + lift), green: min(1, Double(p[1]) / 255 * scale + lift), blue: min(1, Double(p[2]) / 255 * scale + lift))
        }
        coverTheme = Theme(name: "Match Cover", bg: tone(0.22), fg: .white, bar: tone(0.4), accent: tone(0.6, 0.12))
    }
    @Published var shuffling = false
    @Published var repeating = false
    @Published var customising = false
    @Published var searching = false
    let brick = BrickInput()
    let discs = DiscInput()
    @Published var standby = false
    func goToArtist() async {
        guard !track.artistID.isEmpty, let a = try? await api("/artists/\(track.artistID)"), let row = artistRow(a) else { message = "Play a song first"; return }
        await row.action()
    }
    func follow(_ id: String) async {
        guard !id.isEmpty else { message = "Play a song first"; return }
        let uri = "spotify%3Aartist%3A\(id)"
        do {
            memo = memo.filter { !$0.key.contains("/me/following") }
            let list = try await api("/me/following?type=artist&limit=50")["artists"] as? JSON
            let following = (list?["items"] as? [JSON] ?? []).contains { $0["id"] as? String == id }
            try await api("/me/library?uris=\(uri)", following ? "DELETE" : "PUT")
            memo = memo.filter { !$0.key.contains("/me/following") }
            flash(following ? "Unfollowed" : "Following", following ? "person.badge.minus" : "person.badge.plus")
        } catch { message = error.localizedDescription }
    }
    func pickPlaylist() async {
        let uri = track.uri
        guard !uri.isEmpty else { message = "Play a song first"; return }
        let me = (try? await api("/me"))?["id"] as? String
        await load("Add to Playlist", "/me/playlists?limit=50") { p in
            guard let id = p["id"] as? String, let name = p["name"] as? String,
                  (p["owner"] as? JSON)?["id"] as? String == me || p["collaborative"] as? Bool == true else { return nil }
            return Row(title: name, art: self.cover(p)) {
                do {
                    try await self.api("/playlists/\(id)/items", "POST", body: ["uris": [uri]])
                    self.memo = self.memo.filter { !$0.key.contains("/playlists") }
                    self.stack.removeLast()
                    self.flash("Added to \(name)", "text.badge.plus")
                } catch { self.message = error.localizedDescription }
            }
        }
    }
    /// Plays the chosen song, followed by similar ones
    func playWithSimilar(_ t: JSON) async {
        guard let uri = t["uri"] as? String else { return }
        let name = t["name"] as? String ?? "", artist = (t["artists"] as? [JSON])?.first?["name"] as? String ?? ""
        flash("Finding similar songs", "sparkles")
        var uris = [uri], wanted: [String] = []
        // Deezer: find the artist, then take top songs from them and from artists like them (no key needed)
        func deezer(_ path: String) async -> [JSON] {
            guard let url = URL(string: "https://api.deezer.com" + path), let (data, _) = try? await URLSession.shared.data(from: url),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return [] }
            return json["data"] as? [JSON] ?? []
        }
        let q = artist.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        if let found = await deezer("/search/artist?limit=1&q=\(q)").first, let id = found["id"] as? Int {
            let related = await deezer("/artist/\(id)/related?limit=5").compactMap { $0["id"] as? Int }
            if !related.isEmpty {
                for other in [id] + related {
                    for song in await deezer("/artist/\(other)/top?limit=8").shuffled().prefix(2) {
                        let by = (song["artist"] as? JSON)?["name"] as? String ?? ""
                        let title = song["title"] as? String ?? ""
                        if title.lowercased() != name.lowercased() { wanted.append("\(title) \(by)") }
                    }
                }
                wanted.shuffle()
            }
        }
        // nothing from Deezer: fall back to more by the same artist
        let fallback = wanted.isEmpty
        if fallback { wanted = [artist] }
        for words in wanted.prefix(12) {
            let q = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            let result = try? await api("/search?type=track&limit=\(fallback ? 10 : 1)&q=\(q)")
            for item in (result?["tracks"] as? JSON)?["items"] as? [JSON] ?? [] {
                if let u = item["uri"] as? String, !uris.contains(u) { uris.append(u) }
            }
        }
        await play(["uris": uris])
    }
    private var lastMenu = Date.distantPast
    func playPause() async { await command(track.playing ? "pause" : "play") }
    func search(_ words: String) async {
        let q = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        do {
            let found = try await api("/search?type=artist,track&limit=8&q=\(q)")
            func items(_ key: String) -> [JSON] { (found[key] as? JSON)?["items"] as? [JSON] ?? [] }
            let rows = items("artists").prefix(2).compactMap { artistRow($0) } + items("tracks").compactMap { songRow($0) }
            push(Screen(title: "Results", rows: rows.isEmpty ? [Row(title: "Nothing found")] : rows))
        } catch { message = error.localizedDescription }
    }
    func upNext() async {
        do {
            let queue = try await api("/me/player/queue")["queue"] as? [JSON] ?? []
            let rows = queue.compactMap { songRow($0) {} }
            push(Screen(title: "Up Next", rows: rows.isEmpty ? [Row(title: "Queue is empty")] : rows))
        } catch { message = error.localizedDescription }
    }
    var pending: (() async -> Void)?
    func phone() async throws -> String {
        let devices = try await api("/me/player/devices")["devices"] as? [JSON] ?? []
        let phones = devices.filter { $0["type"] as? String == "Smartphone" }
        if let id = (phones.first { $0["is_active"] as? Bool == true } ?? phones.first)?["id"] as? String { store.set(id, forKey: "device"); return id }
        // the phone often drops off the list while idle but still answers to its last id
        if let last = store.string(forKey: "device") { return last }
        throw NeedSpotify()
    }
    private func setPlaying(_ on: Bool) {
        var t = track
        t.position = t.live; t.stamp = Date(); t.playing = on
        track = t
    }
    @discardableResult func command(_ path: String, _ method: String = "PUT", body: JSON? = nil, retry: Bool = false) async -> Bool {
        if path == "pause" { setPlaying(false) } else if path == "play" && body == nil { setPlaying(true) }
        for attempt in 1...(retry ? 6 : 2) {
            do {
                let id = try await phone()
                try await api("/me/player/\(path)\(path.contains("?") ? "&" : "?")device_id=\(id)", method, body: body)
                message = ""
                announce(path)
                Task { try? await Task.sleep(for: .milliseconds(400)); await refresh() }
                return true
            } catch let e as PodError where e.status == 404 {
                store.removeObject(forKey: "device")
                if retry { try? await Task.sleep(for: .seconds(1)) }
            } catch let e as PodError where e.errorDescription?.contains("Restriction") == true {
                await refresh()
                return false
            } catch is NeedSpotify {
                if !retry { break }
                try? await Task.sleep(for: .seconds(1))
            } catch { message = error.localizedDescription; await refresh(); return false }
            _ = attempt
        }
        if retry { message = "Spotify isn't ready. Try again"; return false }
        pending = { if await self.command(path, method, body: body, retry: true), path == "play" { self.showNow() } }
        message = "Tap ◀ iPod (top left) to return"
        if let url = URL(string: "spotify:") { _ = await UIApplication.shared.open(url) }
        return false
    }
    func resume() async { if let p = pending { pending = nil; await p() } }
    func showNow() { if stack.last?.kind != .now { push(Screen(title: "Now Playing", kind: .now)) } }
    func refresh() async {
        guard loggedIn, Date() > blocked, let json = try? await api("/me/player") else { return }
        guard let item = json["item"] as? JSON else { if track.playing { setPlaying(false) }; return }
        let new = Track(name: item["name"] as? String ?? "", artist: (item["artists"] as? [JSON])?.first?["name"] as? String ?? "",
                      art: cover(item["album"] as? JSON) ?? "", position: json["progress_ms"] as? Double ?? 0,
                      duration: item["duration_ms"] as? Double ?? 1, playing: json["is_playing"] as? Bool ?? false, album: (item["album"] as? JSON)?["name"] as? String ?? "", uri: item["uri"] as? String ?? "", artistID: (item["artists"] as? [JSON])?.first?["id"] as? String ?? "")
        if new.name != track.name || new.playing != track.playing || new.art != track.art || abs(new.live - track.live) > 1500 { track = new }
        let mix = json["shuffle_state"] as? Bool ?? false, again = json["repeat_state"] as? String == "track"
        if mix != shuffling { shuffling = mix }
        if again != repeating { repeating = again }
        if new.playing, skipped.remove(new.uri) != nil { await command("next", "POST"); return }
        await loadLyrics()
        await matchCover()
    }
    func cover(_ json: JSON?) -> String? { (json?["images"] as? [JSON])?.first?["url"] as? String }

    // MARK: Menus
    func push(_ screen: Screen) { stack.append(screen) }
    func play(_ body: JSON) async { if await command("play", body: body) { showNow() } }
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
    var flowKind: Screen.Kind { (UserDefaults.standard.object(forKey: "flow") as? Bool ?? true) ? .flow : .list }
    func albumRow(_ a: JSON) -> Row? {
        guard let id = a["id"] as? String, let uri = a["uri"] as? String, let name = a["name"] as? String else { return nil }
        return Row(title: name, art: cover(a)) {
            await self.load(name, "/albums/\(id)/tracks?limit=50") { t in
                guard let track = t["uri"] as? String else { return nil }
                return Row(title: t["name"] as? String ?? "", uri: track) { await self.play(["context_uri": uri, "offset": ["uri": track]]) }
            }
        }
    }
    func albums() async {
        await load("Albums", "/me/albums?limit=50", kind: flowKind) { ($0["album"] as? JSON).flatMap { self.albumRow($0) } }
    }
    func options() -> Screen {
        Screen(title: "Options", rows: [
            Row(title: "Shuffle") { let on = !self.shuffling; if await self.command("shuffle?state=\(on)") { self.shuffling = on } },
            Row(title: "Repeat Song") { let on = !self.repeating; if await self.command("repeat?state=\(on ? "track" : "off")") { self.repeating = on } },
            Row(title: "View Queue") { await self.upNext() },
            Row(title: "Add to Playlist") { await self.pickPlaylist() },
            Row(title: "Go to Artist") { await self.goToArtist() },
            Row(title: "Follow Artist") { await self.follow(self.track.artistID) }])
    }
    func artistRow(_ a: JSON) -> Row? {
        guard let id = a["id"] as? String, let uri = a["uri"] as? String, let name = a["name"] as? String else { return nil }
        return Row(title: name, art: cover(a), pin: id, sub: "Artist") {
            self.push(Screen(title: name, rows: [
                Row(title: "Play") { await self.command("shuffle?state=false"); await self.play(["context_uri": uri]) },
                Row(title: "Shuffle Play") { await self.command("shuffle?state=true"); await self.play(["context_uri": uri]) },
                Row(title: "Follow or Unfollow") { await self.follow(id) },
                Row(title: "Popular Songs") { await self.popular(id, name) },
                Row(title: "Albums and Singles") {
                    await self.load(name, "/artists/\(id)/albums?include_groups=album,single&limit=10", kind: self.flowKind) { self.albumRow($0) }
                }], header: self.cover(a) ?? ""))
        }
    }
    func artists() async {
        do {
            var rows: [Row] = [], next: String? = "/me/following?type=artist&limit=50"
            while let p = next, rows.count < 200 {
                let page = try await api(p)["artists"] as? JSON ?? [:]
                rows += (page["items"] as? [JSON] ?? []).compactMap { artistRow($0) }
                next = page["next"] as? String
            }
            for i in rows.indices { rows[i].order = i }
            rows = pinnedFirst(rows)
            push(Screen(title: "Artists", kind: flowKind, rows: rows.isEmpty ? [Row(title: "No followed artists")] : rows))
        } catch let e as PodError where e.status == 403 { message = "Log out and log in again" }
        catch { message = error.localizedDescription }
    }
    func songRow(_ t: JSON, _ action: (() async -> Void)? = nil) -> Row? {
        guard let uri = t["uri"] as? String else { return nil }
        return Row(title: t["name"] as? String ?? "", art: cover(t["album"] as? JSON), uri: uri,
                   sub: (t["artists"] as? [JSON])?.first?["name"] as? String ?? "", action: action ?? { await self.playWithSimilar(t) })
    }
    func popular(_ id: String, _ name: String) async {
        do {
            var own: [JSON] = [], seen = Set<String>()
            for words in ["artist:\"\(name)\"", name] {
                let q = words.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
                for offset in [0, 10, 20] where own.count < 20 {
                    let found = (try await api("/search?type=track&limit=10&offset=\(offset)&q=\(q)")["tracks"] as? JSON)?["items"] as? [JSON] ?? []
                    for t in found where (t["artists"] as? [JSON] ?? []).contains(where: { $0["id"] as? String == id }) {
                        if seen.insert((t["name"] as? String ?? "").lowercased()).inserted { own.append(t) }
                    }
                    if found.count < 10 { break }
                }
            }
            let uris = own.compactMap { $0["uri"] as? String }
            let rows = own.compactMap { t in songRow(t) { await self.play(["uris": Array(uris.drop { $0 != t["uri"] as? String })]) } }
            push(Screen(title: "Popular", rows: rows.isEmpty ? [Row(title: "Nothing found")] : rows))
        } catch { message = error.localizedDescription }
    }
    func playlists() async {
        await load("Playlists", "/me/playlists?limit=50", kind: flowKind) { p in
            guard let id = p["id"] as? String, let uri = p["uri"] as? String, let name = p["name"] as? String else { return nil }
            return Row(title: name, art: self.cover(p), pin: id) {
                let all = Row(title: "Play playlist", art: self.cover(p)) { await self.play(["context_uri": uri]) }
                let before = self.stack.count
                await self.load(name, "/playlists/\(id)/items?limit=50", kind: self.flowKind, first: [all]) { x in
                    guard let t = (x["item"] ?? x["track"]) as? JSON, let track = t["uri"] as? String else { return nil }
                    return Row(title: t["name"] as? String ?? "", art: self.cover(t["album"] as? JSON), uri: track) { await self.play(["context_uri": uri, "offset": ["uri": track]]) }
                }
                if self.stack.count == before { self.push(Screen(title: name, kind: self.flowKind, rows: [all])); self.message = "" }
            }
        }
        let top = stack.count - 1
        if stack[top].title == "Playlists" {
            for i in stack[top].rows.indices { stack[top].rows[i].order = i }
            stack[top].rows = pinnedFirst(stack[top].rows)
        }
    }
    func liked() async {
        var uris: [String] = []
        await load("Liked Songs", "/me/tracks?limit=50", kind: flowKind) { x in
            guard let t = x["track"] as? JSON, let uri = t["uri"] as? String else { return nil }
            uris.append(uri)
            let n = uris.count - 1
            return Row(title: t["name"] as? String ?? "", art: self.cover(t["album"] as? JSON), uri: uri) { await self.play(["uris": Array(uris[n...].prefix(100))]) }
        }
    }
    func home() -> Screen {
        Screen(title: "Pod", rows: [
            Row(title: "Playlists") { await self.playlists() },
            Row(title: "Liked Songs") { await self.liked() },
            Row(title: "Artists") { await self.artists() },
            Row(title: "Albums") { await self.albums() },
            Row(title: "Search") { self.searching = true },
            Row(title: "Block Drop") { self.push(Screen(title: "Block Drop", kind: .discs)) },
            Row(title: "Brick") { self.brick.paddle = 0.5; self.push(Screen(title: "Brick", kind: .brick)) },
            Row(title: "Doom") { self.push(Screen(title: "Doom", kind: .doom)) },
            Row(title: "Standby Mode") { self.standby = true },
            Row(title: "Customise") { self.customising = true },
            Row(title: "Now Playing") { self.push(Screen(title: "Now Playing", kind: .now)) },
            Row(title: "Log Out") { self.logout() }])
    }

    // MARK: Wheel
    func scroll(_ step: Int) {
        let top = stack.count - 1
        if stack[top].kind == .discs { discs.shift += step; return }
        if stack[top].kind == .brick { brick.move(Double(step) * 0.09); return }
        if stack[top].kind == .now {
            track.position = min(track.duration, max(0, track.live + Double(step) * 5000)); track.stamp = Date()
            return
        }
        let count = max(1, stack[top].rows.count)
        let new = (stack[top].index + step + count) % count
        if new != stack[top].index { stack[top].index = new; UISelectionFeedbackGenerator().selectionChanged()
            if UserDefaults.standard.object(forKey: "clicks") as? Bool ?? true { AudioServicesPlaySystemSound(1104) } }
    }
    func seek() async { if stack.last?.kind == .now { await command("seek?position_ms=\(Int(track.position))") } }
    func select() async {
        if stack.last?.kind == .now { await playPause(); return }
        guard let s = stack.last, s.rows.indices.contains(s.index) else { return }
        if let uri = s.rows[s.index].uri, uri == track.uri { await playPause(); return }
        await s.rows[s.index].action()
    }
    func press(_ button: String) async {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if stack.last?.kind == .discs && button != "mid" && button != "menu" {
            if button == "next" { discs.shift += 1 } else if button == "prev" { discs.shift -= 1 } else { discs.drops += 1 }
            return
        }
        switch button {
        case "mid": centreClick()
        case "menu":
            if Date().timeIntervalSince(lastMenu) < 0.35 { stack = [stack[0]] }
            else if stack.count > 1 { stack.removeLast() }
            lastMenu = Date()
        case "next": await command("next", "POST")
        case "prev": await command("previous", "POST")
        default:
            if stack.last?.title == "Options" || stack.last?.title == "Up Next" { stack.removeLast() } else { push(options()) }
        }
    }
}

func shade(_ top: Color, _ bottom: Color) -> LinearGradient { LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom) }
let gloss = shade(Color(red: 0.42, green: 0.74, blue: 0.98), Color(red: 0.05, green: 0.38, blue: 0.85))
func clock(_ ms: Double) -> String { String(format: "%d:%02d", Int(ms) / 60000, Int(ms) / 1000 % 60) }

struct PodView: View {
    @StateObject private var model = Model.shared
    @AppStorage("body") private var body_ = 0
    @AppStorage("screenTheme") private var screenTheme = 0
    @AppStorage("nowStyle") private var nowStyle = 0
    @AppStorage("flow") private var coverFlow = true
    @AppStorage("darkWheel") private var flipWheel = false
    @AppStorage("name") private var name = "iPod"
    @AppStorage("client") private var client = ""
    @Environment(\.scenePhase) private var phase
    @State private var words = ""
    private var theme: Theme {
        let chosen = themes[screenTheme % themes.count]
        return chosen.name == "Match Cover" ? model.coverTheme : chosen
    }
    private var shell: Case { cases[body_ % cases.count] }
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            screen
                .frame(maxWidth: 350).frame(height: 290)
                .background(theme.bg).foregroundStyle(theme.fg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(shade(.white.opacity(0.18), .clear).frame(height: 90).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false))
                .overlay(alignment: .bottom) {
                    if let t = model.toast {
                        Label(t.text, systemImage: t.icon).font(.subheadline.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(.black.opacity(0.85), in: Capsule()).padding(10)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: model.toast?.text)
                .padding(7)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
            Spacer()
            if model.stack.last?.kind == .doom {
                HStack {
                    DoomKey(title: "USE", code: 0xa2)
                    Spacer()
                    Button("Exit") { model.stack.removeLast() }.font(.footnote.bold()).padding(10).background(.thinMaterial, in: Capsule())
                    Spacer()
                    DoomKey(title: "FIRE", code: 0xa3)
                }.padding(.horizontal, 10)
                Spacer()
            }
            Wheel(model: model, dark: shell.darkWheel != flipWheel, centre: shell.name == "Special Red" ? rgb(0xB3101F) : shell.centre, ring: shell.wheel, label: shell.label)
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                shade(shell.name == "Match Cover" ? model.cover3 : shell.top, shell.bottom)
                if let photo = model.photo { Image(uiImage: photo).resizable().scaledToFill() }
                LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }.ignoresSafeArea()
        }
        .statusBarHidden(true)
        .fullScreenCover(isPresented: $model.standby) { Standby(model: model) }
        .sheet(isPresented: $model.customising) {
            Customise(model: model)
                .presentationDetents([.fraction(0.48), .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.48)))
        }
        .alert("Search Spotify", isPresented: $model.searching) {
            TextField("Song or artist", text: $words)
            Button("Search") { Task { await model.search(words) } }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: phase) { if phase == .active { Task { await model.resume(); await model.refresh() } } }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true }
        .onReceive(timer) { _ in if phase == .active { Task { await model.refresh() } } }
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
                if s.kind != .doom { status(model.stack.count == 1 ? name : s.title) }
                ZStack {
                    VStack(spacing: 0) {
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
                case .brick: Brick(input: model.brick)
                case .doom: DoomView()
                    case .discs: DiscDrop(input: model.discs)
                }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(model.stack.count)
                    .transition(.push(from: model.forward ? .trailing : .leading))
                }
                .clipped()
                .animation(.easeInOut(duration: 0.22), value: model.stack.count)
            }
        }
    }
    private func status(_ title: String) -> some View {
        let level = UIDevice.current.batteryLevel
        let charging = UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
        return HStack {
            TimelineView(.everyMinute) { c in Text(c.date.formatted(date: .omitted, time: .shortened)) }
            Image(systemName: model.track.playing ? "play.fill" : "pause.fill").foregroundStyle(.blue)
            Spacer()
            Text(model.message.isEmpty ? title : model.message).lineLimit(2).multilineTextAlignment(.center)
            Spacer()
            Text("\(Int(max(0, level) * 100))%")
            Image(systemName: charging ? "battery.100percent.bolt" : level > 0.6 ? "battery.100percent" : level > 0.3 ? "battery.50percent" : "battery.25percent")
                .foregroundStyle(charging ? Color.green : theme.fg.opacity(0.7))
        }
        .font(.footnote.bold()).padding(.horizontal, 8).frame(minHeight: 28)
        .background(theme.bar)
        .overlay(alignment: .bottom) { Color.gray.frame(height: 1) }
    }
    private func list(_ s: Screen) -> some View {
        VStack(spacing: 0) {
        if let picture = s.header {
            HStack(spacing: 12) {
                Art(url: picture).frame(width: 66, height: 66).clipShape(Circle())
                Text(s.title).font(.title3.bold()).lineLimit(2)
                Spacer()
            }.padding(10).background(theme.accent.opacity(0.3))
        }
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(s.rows.indices, id: \.self) { n in
                        let on = n == s.index
                        HStack {
                            if model.pins.contains(s.rows[n].pin ?? "") { Image(systemName: "pin.fill").font(.caption) }
                            if (on && s.rows[n].sub != nil) || s.title == "Add to Playlist" { Art(url: s.rows[n].art ?? "").frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 3)) }
                            VStack(alignment: .leading, spacing: 1) {
                            Text(s.rows[n].title).lineLimit(1).strikethrough(s.title == "Up Next" && model.skipped.contains(s.rows[n].uri ?? ""))
                            if on, let sub = s.rows[n].sub { Text(sub).font(.system(size: 12, weight: .medium)).opacity(0.85).lineLimit(1) }
                            }
                            Spacer()
                            if s.title == "Options" && s.rows[n].title == "Shuffle" { Text(model.shuffling ? "On" : "Off") }
                            else if s.title == "Options" && s.rows[n].title == "Repeat Song" { Text(model.repeating ? "On" : "Off") }
                            else if on { Image(systemName: "chevron.right") }
                        }
                        .font(.system(size: 16, weight: .bold)).padding(.horizontal, 8).frame(height: s.title == "Add to Playlist" || (on && s.rows[n].sub != nil) ? 52 : 32)
                        .foregroundStyle(on ? Color.white : theme.fg)
                        .background { if on { shade(theme.accent.opacity(0.75), theme.accent).transition(.opacity) } }
                        .animation(.easeOut(duration: 0.12), value: on)
                        .contentShape(Rectangle())
                        .onLongPressGesture { model.hold(n) }
                        .id(n)
                    }
                }
            }
            .onChange(of: s.index) { proxy.scrollTo(s.index) }
            .onAppear { proxy.scrollTo(s.index) }
        }.id(s.title)
        }
    }
    private func art(_ url: String?, _ size: CGFloat) -> some View { Art(url: url ?? "").frame(width: size, height: size) }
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
            HStack {
                if model.pins.contains(s.rows[s.index].pin ?? "") { Image(systemName: "pin.fill") }
                Text(s.rows[s.index].title).font(.headline).lineLimit(1)
            }.padding([.horizontal, .bottom], 10)
        }.contentShape(Rectangle()).onLongPressGesture { model.hold(s.index) }.background(.black).foregroundStyle(.white)
    }
    private var now: some View {
        Group {
            if nowStyle == 2 && !model.showLyrics { TimelineView(.animation(paused: !model.track.playing)) { _ in nowContent } }
            else { TimelineView(.periodic(from: .now, by: 0.3)) { _ in nowContent } }
        }
    }
    private func reel(_ tape: CGFloat, _ angle: Double) -> some View {
        ZStack {
            Circle().fill(rgb(0x3B2417)).frame(width: tape, height: tape)
            Circle().fill(.white).frame(width: 30, height: 30)
            ForEach(0..<3, id: \.self) { Capsule().fill(.black).frame(width: 4, height: 26).rotationEffect(.degrees(Double($0) * 60 + angle)) }
        }.frame(width: 80, height: 80)
    }
    private var nowContent: some View {
        let t = model.track, position = t.live
        let fraction = min(1, max(0, position / max(1, t.duration)))
        let info = VStack(spacing: 4) {
            Text(t.name).font(.headline).lineLimit(2)
            Text(t.artist).font(.subheadline.bold()).opacity(0.6).lineLimit(1)
        }.multilineTextAlignment(.center)
        return VStack(spacing: 8) {
            Group {
                if model.showLyrics {
                    lyricsView(position)
                } else if nowStyle == 1 || nowStyle == 4 {
                    VStack(spacing: 8) { art(t.art, 160).shadow(radius: 6); info }
                } else if nowStyle == 2 {
                    VStack(spacing: 8) {
                        ZStack {
                            Circle().fill(.black).frame(width: 164, height: 164)
                            art(t.art, 106).clipShape(Circle()).rotationEffect(.degrees((position * 0.2).truncatingRemainder(dividingBy: 360)))
                            Circle().fill(theme.bg).frame(width: 12, height: 12)
                            Capsule().fill(.gray).frame(width: 7, height: 110)
                                .rotationEffect(.degrees(8 + fraction * 28), anchor: .top).offset(x: 92, y: -28)
                        }
                        info
                    }
                } else if nowStyle == 3 {
                    VStack(spacing: 8) {
                        VStack(spacing: 6) {
                            info.foregroundStyle(.black).padding(6).frame(maxWidth: .infinity).background(rgb(0xF2E6C9))
                            HStack(spacing: 34) { reel(80 - 42 * fraction, position / 12); reel(38 + 42 * fraction, position / 12) }
                        }.padding(10).background(rgb(0x55575E), in: RoundedRectangle(cornerRadius: 12))
                    }
                } else {
                    HStack(spacing: 14) { mirrored(t.art, 130).rotation3DEffect(.degrees(14), axis: (x: 0, y: 1, z: 0)); info }
                }
            }.frame(maxHeight: .infinity)
            ProgressView(value: fraction).tint(theme.accent)
            HStack { Text(clock(position)); Spacer(); Text("-" + clock(max(0, t.duration - position))) }
                .font(.caption.bold()).monospacedDigit()
        }
        .id(t.uri).transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: t.uri)
        .padding(12)
        .foregroundStyle(nowStyle == 4 ? Color.white : theme.fg)
        .background {
            if nowStyle == 4 {
                AsyncImage(url: URL(string: t.art)) { $0.resizable().scaledToFill() } placeholder: { Color.black }
                    .blur(radius: 24).overlay(Color.black.opacity(0.45))
            }
        }
        .clipped()
    }
    private func lyricsView(_ position: Double) -> some View {
        let current = model.lyrics.lastIndex(where: { $0.time >= 0 && $0.time <= position }) ?? 0
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(model.lyrics.indices, id: \.self) { n in
                        let timed = model.lyrics[n].time >= 0
                        Text(model.lyrics[n].text).font(.system(size: 17, weight: .bold)).multilineTextAlignment(.center)
                            .opacity(!timed || n == current ? 1 : 0.35).frame(maxWidth: .infinity).id(n)
                    }
                }
            }
            .onChange(of: current) { withAnimation { proxy.scrollTo(current, anchor: .center) } }
        }
    }
}

struct Wheel: View {
    let model: Model
    let dark: Bool
    var centre: Color?
    var ring: Color?
    var label: Color?
    @State private var last: Double?
    @State private var travelled = 0.0
    @State private var pending = 0.0
    @State private var started = Date()
    @State private var lastStep = Date()
    @State private var down = ""
    @State private var held: [Int32] = []
    private let size = 290.0

    var body: some View {
        ZStack {
            Circle().fill(ring.map { shade($0, $0) } ?? (dark ? shade(Color(white: 0.2), Color(white: 0.1)) : shade(.white, Color(white: 0.9))))
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            Text("MENU").offset(y: -112)
            Image(systemName: "forward.end.alt.fill").offset(x: 112)
            Image(systemName: "backward.end.alt.fill").offset(x: -112)
            Image(systemName: "list.bullet").offset(y: 112)
            Circle().fill(centre.map { shade($0, $0) } ?? (dark ? shade(Color(white: 0.12), Color(white: 0.3)) : shade(Color(white: 0.76), Color(white: 0.93))))
                .overlay(Circle().stroke(.black.opacity(0.25), lineWidth: 1))
                .frame(width: 112, height: 112)
                .scaleEffect(down == "mid" ? 0.94 : 1).brightness(down == "mid" ? -0.05 : 0)
        }
        .font(.system(size: 17, weight: .heavy))
        .foregroundStyle(label ?? (dark ? Color(white: 0.75) : Color(white: 0.55)))
        .frame(width: size, height: size)
        .rotation3DEffect(.degrees(down == "menu" || down == "next" ? 7 : down == "play" || down == "prev" ? -7 : 0),
                          axis: (x: down == "menu" || down == "play" ? 1.0 : 0.0, y: down == "next" || down == "prev" ? 1.0 : 0.0, z: 0.0), perspective: 0.4)
        .animation(.spring(response: 0.18, dampingFraction: 0.6), value: down)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let c = size / 2
                if model.stack.last?.kind == .doom {
                    let x = v.location.x - c, y = v.location.y - c
                    let zone = hypot(x, y) < 56 ? "mid" : abs(x) > abs(y) ? (x > 0 ? "next" : "prev") : (y < 0 ? "menu" : "play")
                    if zone != down {
                        held.forEach(releaseDoomKey)
                        held = zone == "mid" ? [0xa3, 0xa2, 13] : [zone == "menu" ? 0xad : zone == "play" ? 0xaf : zone == "prev" ? 0xac : 0xae]
                        held.forEach { pod_doom_key($0, 1) }
                        down = zone
                    }
                    return
                }
                let angle = atan2(v.location.y - c, v.location.x - c) * 180 / .pi
                guard let previous = last else {
                    last = angle; travelled = 0; pending = 0; started = Date()
                    let x = v.location.x - c, y = v.location.y - c
                    down = hypot(x, y) < 56 ? "mid" : abs(x) > abs(y) ? (x > 0 ? "next" : "prev") : (y < 0 ? "menu" : "play")
                    if model.stack.last?.kind == .brick { model.brick.direction = down == "next" ? 1 : down == "prev" ? -1 : 0 }
                    return
                }
                var delta = angle - previous
                if delta > 180 { delta -= 360 }
                if delta < -180 { delta += 360 }
                last = angle
                if hypot(v.startLocation.x - c, v.startLocation.y - c) < 56 { return }
                travelled += abs(delta); pending += delta
                if travelled >= 10 { down = ""; model.brick.direction = 0 }
                while abs(pending) >= 20 {
                    let step = pending > 0 ? 1 : -1
                    pending -= Double(step) * 20
                    let gap = Date().timeIntervalSince(lastStep); lastStep = Date()
                    let long = (model.stack.last?.rows.count ?? 0) > 20
                    model.scroll(long ? step * (gap < 0.04 ? 5 : gap < 0.09 ? 2 : 1) : step)
                }
            }
            .onEnded { v in
                last = nil; down = ""; model.brick.direction = 0
                if !held.isEmpty { held.forEach(releaseDoomKey); held = []; return }
                if travelled >= 10 { Task { await model.seek() }; return }
                let x = v.location.x - size / 2, y = v.location.y - size / 2
                let button = hypot(x, y) < 56 ? "mid" : abs(x) > abs(y) ? (x > 0 ? "next" : "prev") : (y < 0 ? "menu" : "play")
                if button == "mid" && Date().timeIntervalSince(started) > 0.5 { model.hold(); return }
                if button == "menu" && Date().timeIntervalSince(started) > 0.6 { model.stack = [model.home()]; return }
                if model.stack.last?.kind == .brick && (button == "next" || button == "prev") { return }
                Task { await model.press(button) }
            })
    }
}

struct Customise: View {
    @ObservedObject var model: Model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("body") private var body_ = 0
    @AppStorage("screenTheme") private var screenTheme = 0
    @AppStorage("nowStyle") private var nowStyle = 0
    @AppStorage("flow") private var coverFlow = true
    @AppStorage("darkWheel") private var flipWheel = false
    @AppStorage("clicks") private var clicks = true
    @AppStorage("name") private var name = "iPod"
    @State private var picked: PhotosPickerItem?
    @State private var previewing = false

    private func dots(_ c: Int, _ t: Int) -> [Color] {
        let plain: Color = cases[c].darkWheel ? .black : .white
        return [cases[c].top, cases[c].wheel ?? plain, themes[t].accent]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Presets") {
                    ForEach(presets, id: \.name) { preset in
                        let c = cases.firstIndex { $0.name == preset.shell } ?? 0
                        let t = themes.firstIndex { $0.name == preset.screen } ?? 0
                        Button {
                            body_ = c; screenTheme = t; nowStyle = preset.style; flipWheel = false
                        } label: {
                            HStack {
                                Text(preset.name).foregroundStyle(.primary)
                                Spacer()
                                ForEach(Array(dots(c, t).enumerated()), id: \.offset) { dot in
                                    Circle().fill(dot.element).frame(width: 16, height: 16).overlay(Circle().stroke(.gray.opacity(0.5)))
                                }
                                if body_ == c && screenTheme == t && nowStyle == preset.style { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                StandbySettings()
                Section("iPod") {
                    TextField("Name", text: $name)
                    Picker("Case", selection: $body_) { ForEach(cases.indices, id: \.self) { Text(cases[$0].name).tag($0) } }
                    Toggle("Flip wheel colour", isOn: $flipWheel)
                    PhotosPicker("Choose background photo", selection: $picked, matching: .images)
                    Button("Remove photo") { model.photo = nil; try? FileManager.default.removeItem(at: Model.photoURL) }
                }
                Section("Screen") {
                    Picker("Theme", selection: $screenTheme) { ForEach(themes.indices, id: \.self) { Text(themes[$0].name).tag($0) } }
                    Picker("Song screen", selection: $nowStyle) {
                        Text("Classic").tag(0); Text("Big art").tag(1); Text("Vinyl").tag(2); Text("Cassette").tag(3); Text("Backdrop").tag(4)
                    }
                    Toggle("Cover Flow", isOn: $coverFlow)
                    Toggle("Click sounds", isOn: $clicks)
                }
            }
            .navigationTitle("Customise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .onChange(of: nowStyle) {
            if model.stack.last?.kind != .now { model.showNow(); previewing = true }
            model.showLyrics = false
        }
        .onDisappear { if previewing && model.stack.last?.kind == .now { model.stack.removeLast() } }
        .onChange(of: picked) {
            Task {
                if let data = try? await picked?.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    model.photo = image
                    try? image.jpegData(compressionQuality: 0.8)?.write(to: Model.photoURL)
                }
            }
        }
    }
}

final class BrickInput {
    var paddle = 0.5, direction = 0.0, serve = 0
    func move(_ amount: Double) { paddle = min(0.9, max(0.1, paddle + amount)) }
}

struct Brick: View {
    let input: BrickInput
    @State private var paddle = 0.5
    @State private var ball = CGPoint(x: 0.5, y: 0.88)
    @State private var speed = CGVector.zero
    @State private var bricks = Set(0..<32)
    @State private var served = 0
    @State private var timer = Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()
    private func rect(_ i: Int) -> CGRect { CGRect(x: Double(i % 8) / 8, y: 0.08 + Double(i / 8) * 0.07, width: 0.115, height: 0.055) }

    var body: some View {
        GeometryReader { area in
            board
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { input.paddle = min(0.9, max(0.1, $0.location.x / area.size.width)) }
                    .onEnded { if abs($0.translation.width) < 10 { input.serve += 1 } })
        }
        .onAppear { served = input.serve }
        .onDisappear { input.direction = 0 }
        .onReceive(timer) { _ in step() }
    }
    private var board: some View {
        Canvas { g, size in
            for i in bricks {
                let r = rect(i)
                g.fill(Path(CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)), with: .color([Color.red, .orange, .green, .blue][i / 8]))
            }
            g.fill(Path(CGRect(x: (paddle - 0.1) * size.width, y: 0.92 * size.height, width: 0.2 * size.width, height: 7)), with: .color(.white))
            g.fill(Path(ellipseIn: CGRect(x: ball.x * size.width - 5, y: ball.y * size.height - 5, width: 10, height: 10)), with: .color(.white))
        }
        .background(.black)
        .overlay { if speed == .zero { Text(bricks.isEmpty ? "You win! Tap to play again" : "Tap or press centre to serve").font(.headline).foregroundStyle(.white).allowsHitTesting(false) } }
    }
    private func step() {
        if input.direction != 0 { input.move(input.direction * 0.018) }
        if paddle != input.paddle { paddle = input.paddle }
        if served != input.serve {
            served = input.serve
            if speed == .zero {
                if bricks.isEmpty { bricks = Set(0..<32) }
                speed = CGVector(dx: 0.007, dy: -0.01)
            }
        }
        guard speed != .zero else {
            let rest = CGPoint(x: paddle, y: 0.88)
            if ball != rest { ball = rest }
            return
        }
        var next = ball, v = speed
        next.x += v.dx; next.y += v.dy
        if next.x < 0.02 { v.dx = abs(v.dx) }
        if next.x > 0.98 { v.dx = -abs(v.dx) }
        if next.y < 0.02 { v.dy = abs(v.dy) }
        if v.dy > 0 && next.y > 0.9 && next.y < 0.94 && abs(next.x - paddle) < 0.12 {
            v.dy = -abs(v.dy); v.dx = (next.x - paddle) * 0.1
        }
        if let hit = bricks.first(where: { rect($0).contains(next) }) { bricks.remove(hit); v.dy = -v.dy }
        ball = next
        speed = next.y > 1 || bricks.isEmpty ? .zero : v
    }
}


struct Art: View {
    static let cache = NSCache<NSString, UIImage>()
    let url: String
    @State private var loaded: (String, UIImage)?
    var body: some View {
        Group {
            if let image = Art.cache.object(forKey: url as NSString) ?? (loaded?.0 == url ? loaded?.1 : nil) { Image(uiImage: image).resizable() }
            else { ZStack { shade(Color(white: 0.8), Color(white: 0.55)); Image(systemName: "music.note").font(.largeTitle).foregroundStyle(.white) } }
        }
        .task(id: url) {
            guard Art.cache.object(forKey: url as NSString) == nil, let link = URL(string: url), let (data, _) = try? await URLSession.shared.data(from: link),
                  let full = UIImage(data: data) else { return }
            let small = await full.byPreparingThumbnail(ofSize: CGSize(width: 480, height: 480)) ?? full
            Art.cache.setObject(small, forKey: url as NSString)
            loaded = (url, small)
        }
    }
}

final class DiscInput { var shift = 0, turns = 0, drops = 0 }

struct DiscDrop: View {
    let input: DiscInput
    struct Cell: Hashable { var x: Int; var y: Int }
    private static let shapes: [[Cell]] = [
        [Cell(x: 0, y: 0), Cell(x: 1, y: 0)],
        [Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 2, y: 0)],
        [Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 0, y: 1)],
        [Cell(x: 0, y: 0)]]
    private let wide = 7, tall = 11
    @State private var filled: [Cell: Int] = [:]
    @State private var piece: [Cell] = []
    @State private var colour = 0
    @State private var score = 0
    @State private var over = false
    @State private var ticks = 0
    @State private var dragged = 0
    @State private var sounds: DiscSounds?
    @State private var timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    private let tints: [Color] = [rgb(0xE8842F), rgb(0x4F6BF5), rgb(0xE8CB42), rgb(0x6FCF3C), rgb(0xE85C77), rgb(0xB84DF5)]

    var body: some View {
        HStack(spacing: 14) {
            Canvas { g, size in
                let side = size.height / Double(tall)
                func box(_ c: Cell) -> CGRect { CGRect(x: Double(c.x) * side + 0.5, y: Double(c.y) * side + 0.5, width: side - 1, height: side - 1) }
                func block(_ c: Cell, _ tint: Color) {
                    let r = box(c)
                    g.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(tint))
                    g.fill(Path(CGRect(x: r.minX + 2, y: r.minY + 1, width: r.width - 4, height: 2)), with: .color(.white.opacity(0.45)))
                    g.fill(Path(CGRect(x: r.minX + 1, y: r.maxY - 3.5, width: r.width - 2, height: 3)), with: .color(.black.opacity(0.35)))
                }
                g.fill(Path(CGRect(x: 0, y: 0, width: side * Double(wide), height: size.height)), with: .color(rgb(0x131C66)))
                for x in 0..<wide { for y in 0..<tall where (x + y) % 2 == 0 { g.fill(Path(box(Cell(x: x, y: y))), with: .color(.white.opacity(0.04))) } }
                var drop = 0
                while !piece.isEmpty && fits(piece.map { Cell(x: $0.x, y: $0.y + drop + 1) }) { drop += 1 }
                for c in piece { g.fill(Path(roundedRect: box(Cell(x: c.x, y: c.y + drop)).insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(tints[colour].opacity(0.25))) }
                for (c, t) in filled { block(c, tints[t]) }
                for c in piece { block(c, tints[colour]) }
            }
            .aspectRatio(Double(wide) / Double(tall), contentMode: .fit)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    let columns = Int(v.translation.width / 24)
                    input.shift += columns - dragged; dragged = columns
                }
                .onEnded { v in
                    if v.translation.height > 40 { input.drops += 1 }
                    else if abs(v.translation.width) < 10 { input.turns += 1 }
                    dragged = 0
                })
            VStack(spacing: 8) {
                Text("ROWS").font(.caption.bold()).opacity(0.6)
                Text("\(score)").font(.largeTitle.bold())
                Text(over ? "Game over\nPress centre" : "Centre: turn\nBottom: drop").font(.caption).multilineTextAlignment(.center)
            }.frame(width: 100)
        }
        .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black).foregroundStyle(.white)
        .onAppear { input.shift = 0; input.turns = 0; input.drops = 0; sounds = DiscSounds(); spawn(); sounds?.startMusic() }
        .onDisappear { sounds?.stopMusic() }
        .onReceive(timer) { _ in step() }
    }
    private func fits(_ cells: [Cell]) -> Bool { cells.allSatisfy { $0.x >= 0 && $0.x < wide && $0.y >= 0 && $0.y < tall && filled[$0] == nil } }
    private func moved(_ x: Int, _ y: Int) -> Bool {
        let next = piece.map { Cell(x: $0.x + x, y: $0.y + y) }
        if !fits(next) { return false }
        piece = next
        return true
    }
    private func spawn() {
        colour = Int.random(in: 0..<tints.count)
        piece = DiscDrop.shapes.randomElement()!.map { Cell(x: $0.x + 2, y: $0.y) }
        if !fits(piece) { over = true; piece = []; sounds?.stopMusic(); sounds?.play(.over) }
    }
    private func turn() {
        let left = piece.map(\.x).min() ?? 0, top = piece.map(\.y).min() ?? 0
        let high = (piece.map(\.y).max() ?? 0) - top
        var next = piece.map { Cell(x: left + high - ($0.y - top), y: top + $0.x - left) }
        for nudge in [0, -1, -2] {
            let shifted = next.map { Cell(x: $0.x + nudge, y: $0.y) }
            if fits(shifted) { next = shifted; piece = next; return }
        }
    }
    private func land() {
        for c in piece { filled[c] = colour }
        for row in 0..<tall where filled.keys.filter({ $0.y == row }).count == wide {
            var kept: [Cell: Int] = [:]
            for (c, t) in filled where c.y != row { kept[Cell(x: c.x, y: c.y < row ? c.y + 1 : c.y)] = t }
            filled = kept; score += 1
            sounds?.play(.clear)
        }
        spawn()
    }
    private func step() {
        if over {
            if input.turns > 0 { filled = [:]; score = 0; over = false; spawn(); sounds?.startMusic() }
            input.shift = 0; input.turns = 0; input.drops = 0
            return
        }
        while input.shift != 0 { let d = input.shift > 0 ? 1 : -1; input.shift -= d; if moved(d, 0) { sounds?.play(.move) } }
        while input.turns > 0 { input.turns -= 1; turn(); sounds?.play(.turn) }
        if input.drops > 0 {
            input.drops = 0
            while moved(0, 1) {}
            sounds?.play(.drop)
            land()
            return
        }
        ticks += 1
        if ticks >= max(5, 14 - score / 3) { ticks = 0; if !moved(0, 1) { land() } }
    }
}
