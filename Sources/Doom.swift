import SwiftUI

struct DoomView: View {
    let exit: () -> Void
    @State private var frame: CGImage?
    private let timer = Timer.publish(every: 1.0 / 35, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black
            if let frame { Image(decorative: frame, scale: 1).resizable().interpolation(.none).scaledToFit() }
            else { Text("Loading Doom…").foregroundStyle(.white) }
        }
        .overlay(alignment: .bottomLeading) { key("USE", 0xa2) }
        .overlay(alignment: .bottomTrailing) { key("FIRE", 0xa3) }
        .overlay(alignment: .topTrailing) {
            Button("Exit", action: exit).font(.caption.bold()).padding(6).background(.gray.opacity(0.5), in: Capsule()).foregroundStyle(.white)
        }
        .onReceive(timer) { _ in
            guard let wad = Bundle.main.path(forResource: "freedoom1", ofType: "wad") else { return }
            pod_doom_start(wad, URL.documentsDirectory.path())
            pod_doom_tick()
            frame = picture()
        }
    }
    private func key(_ title: String, _ code: Int32) -> some View {
        Text(title).font(.caption.bold()).foregroundStyle(.white).frame(width: 56, height: 40)
            .background(.gray.opacity(0.5), in: Capsule()).padding(4)
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in pod_doom_key(code, 1) }.onEnded { _ in releaseDoomKey(code) })
    }
    private func picture() -> CGImage? {
        guard let pixels = pod_doom_frame(), let data = CFDataCreate(nil, pixels.assumingMemoryBound(to: UInt8.self), 640 * 400 * 4), let provider = CGDataProvider(data: data) else { return nil }
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        return CGImage(width: 640, height: 400, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 640 * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// A short delay, so that a quick tap still lasts long enough for the game to see it.
func releaseDoomKey(_ code: Int32) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { pod_doom_key(code, 0) }
}
