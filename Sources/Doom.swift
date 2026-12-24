import SwiftUI
import AVFoundation

/// Runs the game on its own thread, so that touches are never stuck waiting behind it.
final class DoomEngine: ObservableObject {
    static let shared = DoomEngine()
    @Published var frame: CGImage?
    var running = false
    private var thread: Thread?
    private let audio = AVAudioEngine()
    private var wired = false

    private func startSound() {
        // "Ambient" mixes with your music and follows the silent switch
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)
        if !wired, let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) {
            let source = AVAudioSourceNode(format: format) { _, _, count, list -> OSStatus in
                if let out = UnsafeMutableAudioBufferListPointer(list).first?.mData {
                    pod_doom_audio(out.assumingMemoryBound(to: Float.self), Int32(count))
                }
                return noErr
            }
            wired = true
            audio.attach(source)
            audio.connect(source, to: audio.mainMixerNode, format: format)
        }
        if !audio.isRunning { try? audio.start() }
    }
    func stop() { running = false; audio.pause() }

    func start() {
        running = true
        startSound()
        guard thread == nil, let wad = Bundle.main.path(forResource: "freedoom1", ofType: "wad") else { return }
        let t = Thread { [unowned self] in
            pod_doom_start(wad, URL.documentsDirectory.path())
            var busy = false
            while true {
                if !running { Thread.sleep(forTimeInterval: 0.1); continue }
                autoreleasepool {
                    pod_doom_tick()
                    guard !busy, let image = picture() else { return }
                    busy = true
                    DispatchQueue.main.async { self.frame = image; busy = false }
                }
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
        t.stackSize = 8 << 20
        t.qualityOfService = .userInteractive
        thread = t
        t.start()
    }
    private func picture() -> CGImage? {
        guard let pixels = pod_doom_frame(), let data = CFDataCreate(nil, pixels.assumingMemoryBound(to: UInt8.self), 640 * 400 * 4), let provider = CGDataProvider(data: data) else { return nil }
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: 640, height: 400, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 640 * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

struct DoomView: View {
    @ObservedObject private var engine = DoomEngine.shared
    var body: some View {
        ZStack {
            Color.black
            if let frame = engine.frame { Image(decorative: frame, scale: 1).resizable().interpolation(.none).scaledToFit() }
            else { Text("Loading Doom…").foregroundStyle(.white) }
        }
        .onAppear { engine.start() }
        .onDisappear { engine.stop() }
    }
}

/// A very short delay, so that a quick tap still lasts long enough for the game to see it.
func releaseDoomKey(_ code: Int32) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { pod_doom_key(code, 0) }
}

struct DoomKey: View {
    let title: String
    let code: Int32
    @State private var pressed = false
    var body: some View {
        Text(title).font(.headline).foregroundStyle(.white).frame(width: 96, height: 56)
            .background(.black.opacity(pressed ? 0.8 : 0.45), in: Capsule())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !pressed { pressed = true; pod_doom_key(code, 1) } }
                .onEnded { _ in pressed = false; releaseDoomKey(code) })
    }
}
