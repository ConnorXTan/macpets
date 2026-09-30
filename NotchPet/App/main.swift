import Foundation

// Development aid: `NOTCHPET_RENDER_DEMO=<dir>` renders the demo frames and
// exits (see DemoRenderer).
if let dir = ProcessInfo.processInfo.environment["NOTCHPET_RENDER_DEMO"], !dir.isEmpty {
    exit(MainActor.assumeIsolated { DemoRenderer.run(into: URL(fileURLWithPath: dir)) })
}
NotchPetApp.main()
