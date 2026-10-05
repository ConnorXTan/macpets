import Foundation
import PetKit

// Development aid: `MACPETS_RENDER_DEMO=<dir>` renders the demo frames and
// exits (see DemoRenderer).
if let dir = ProcessInfo.processInfo.environment["MACPETS_RENDER_DEMO"], !dir.isEmpty {
    exit(MainActor.assumeIsolated { DemoRenderer.run(into: URL(fileURLWithPath: dir)) })
}
// Pets and settings saved while the app was called NotchPet move over once.
LegacyData.migrate()
MacPetsApp.main()
