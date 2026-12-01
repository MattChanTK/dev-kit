// dev-kit layout dump (DEBUG only). Copy into the app target. Used by kit/ios/check_layouts.sh.
// Mark views with .layoutID("pill.help"); read LayoutCheck.state / .orientation to show the asked-for state;
// the root view gets .layoutDumpHost(). When launched with -kitLayoutToken, it writes
// Documents/layout-dump.json: {"token": T, "frames": [{"id", "x", "y", "width", "height"}]} in screen points.
// Not compiled by dev-kit's own tests: build it in your app once and fix any SDK differences.
// This file is launch mode (one launch per shot). Session mode (KIT_LAYOUT_SESSION=1, one launch per phone) needs the
// app to also: write Documents/kit-layout-ready.json {"session": <-kitLayoutSessionID>} once drawn; poll
// Documents/kit-layout-command.json; for each new token apply "state", "orientation" and "args" ("-key value" pairs),
// write kit-layout-ack.json {"token"} and then the dump with that token (optionally "state" and "textSize").
#if DEBUG
import SwiftUI

enum LayoutCheck {
    static let args = UserDefaults.standard
    static var token: String? { args.string(forKey: "kitLayoutToken") }
    static var state: String? { args.string(forKey: "kitLayoutState") }
    static var orientation: String { args.string(forKey: "kitLayoutOrientation") ?? "portrait" }
    static var isActive: Bool { token != nil }
}

private struct LayoutFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

extension View {
    /// Reports this view's on-screen frame under `id` to the layout dump.
    func layoutID(_ id: String) -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: LayoutFramesKey.self, value: [id: proxy.frame(in: .global)])
        })
    }

    /// On the root view: writes the dump a moment after the frames settle.
    func layoutDumpHost(file: String = "layout-dump.json") -> some View {
        onPreferenceChange(LayoutFramesKey.self) { frames in
            guard let token = LayoutCheck.token else { return }
            LayoutDumpWriter.schedule(frames: frames, token: token, file: file)
        }
    }
}

private enum LayoutDumpWriter {
    static var pending: DispatchWorkItem?
    static func schedule(frames: [String: CGRect], token: String, file: String) {
        pending?.cancel()
        let work = DispatchWorkItem {
            let list = frames.map { ["id": $0.key, "x": $0.value.minX, "y": $0.value.minY,
                                     "width": $0.value.width, "height": $0.value.height] as [String: Any] }
            let body: [String: Any] = ["token": token, "frames": list]
            guard let data = try? JSONSerialization.data(withJSONObject: body),
                  let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
            try? data.write(to: dir.appendingPathComponent(file), options: .atomic)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)   // settle: last change wins
    }
}
#endif
