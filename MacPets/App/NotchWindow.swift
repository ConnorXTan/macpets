import AppKit
import Combine
import PetKit
import SwiftUI

/// The transparent, click-through panel the pet lives in. At home it hangs
/// just below the notch (or the middle of the menu bar on a Mac without
/// one). Grab the pet and it can be dragged anywhere, but never so far that
/// any frame of it would be cut off by a screen edge; the same rule holds
/// when it grows or the screens change.
@MainActor
final class NotchWindow {
    /// Room above the pet's border for the hearts and z's.
    static let headroom: CGFloat = 56
    /// Room either side of the pet's border for the XP "+1"s.
    static let sideRoom: CGFloat = 44
    /// How far the pointer must move before a press on the pet is a drag.
    static let dragSlop: CGFloat = 3
    /// Dropped this close to home, the pet goes home.
    static let homeSnap: CGFloat = 28

    private let model: PetModel
    private let panel: NSPanel
    private var observers: [Any] = []
    private var monitors: [Any] = []
    private var cancellables: Set<AnyCancellable> = []
    private var petHeight = Preferences.petHeight
    private var position = Preferences.petPosition
    /// Where the pet stands right now, in screen points.
    private var feet: CGPoint = .zero
    private var drag: (mouse: CGPoint, feet: CGPoint, live: CGPoint?)?
    /// Out while signed out, whatever Show Pet says.
    private var isShown = false

    init(model: PetModel) {
        self.model = model
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        rebuild()

        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPreferences() }
        })
        // Covered, hidden or off every screen: nothing to draw.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.model.windowVisible = self.panel.occlusionState.contains(.visible)
            }
        })
        // A new picture can change the pet's width.
        model.$sprite.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.layout() }
        }.store(in: &cancellables)

        // The panel only takes the mouse while the pointer is on the pet, so
        // everything around it stays clickable. Mouse monitors need no
        // permission.
        let hover: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.updateHover() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved], handler: hover) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { event in
            hover(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    func show() {
        isShown = true
        applyPreferences()
    }

    func hide() {
        isShown = false
        panel.orderOut(nil)
    }

    private func applyPreferences() {
        if Preferences.petHeight != petHeight {
            petHeight = Preferences.petHeight
            rebuild()
        }
        if Preferences.petPosition != position {
            position = Preferences.petPosition
            layout()
        }
        if panel.alphaValue != Preferences.petOpacity { panel.alphaValue = Preferences.petOpacity }
        if isShown && Preferences.showPet {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func rebuild() {
        let content = DragView(frame: .zero)
        content.onDown = { [weak self] in self?.dragBegan() }
        content.onDrag = { [weak self] in self?.dragMoved() }
        content.onUp = { [weak self] in self?.dragEnded() }
        let host = NSHostingView(rootView: PetView(model: model, petHeight: petHeight))
        host.autoresizingMask = [.width, .height]
        content.addSubview(host)
        panel.contentView = content
        host.frame = content.bounds
        layout()
    }

    // MARK: Geometry

    /// The screen with a notch, else the MacBook's own (the light sensor is
    /// in its bezel, so not an external display that happens to be main),
    /// else the main one.
    static var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.screens.first(where: \.isBuiltIn)
            ?? NSScreen.main
    }

    /// The widest a pet of `height` is drawn.
    static func maxPetWidth(_ height: Double) -> Double {
        max(240, height * 2.2) - 16
    }

    /// Gap from the bottom of the window to the pet's feet: room for a
    /// tilted pet's low corner.
    static func feetInset(_ size: CGSize) -> CGFloat {
        let feet = CGPoint.zero
        return feet.y - PetPlacement.border(feet: feet, size: size).minY + 2
    }

    private var petSize: CGSize {
        PetView.petSize(model.sprite.image, height: petHeight, maxWidth: Self.maxPetWidth(petHeight))
    }

    /// Home: centred on the notch, hanging just below the menu bar.
    private func home() -> CGPoint? {
        guard let screen = Self.screen else { return nil }
        let frame = screen.frame
        let menuBar = screen.safeAreaInsets.top > 0
            ? screen.safeAreaInsets.top
            : frame.maxY - screen.visibleFrame.maxY
        // The notch sits between the two unobscured top corners.
        var centerX = frame.midX
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            centerX = frame.minX + left.width + (frame.width - left.width - right.width) / 2
        }
        return CGPoint(x: centerX, y: frame.maxY - menuBar - 8 - petHeight)
    }

    /// `wanted` moved the least it takes for the pet to fit on `screen`, or
    /// on whichever screen holds it. A pet stranded off every screen (its
    /// display was unplugged) goes home.
    private func place(_ wanted: CGPoint?, on screen: CGRect? = nil) -> CGPoint? {
        guard let wanted else { return home() }
        let size = petSize
        let screens = NSScreen.screens.map(\.frame)
        guard let bounds = screen ?? PetPlacement.screen(for: wanted, size: size, among: screens) else {
            return home()
        }
        return PetPlacement.clamp(feet: wanted, size: size, within: bounds)
    }

    private func layout() {
        guard let placed = place(drag?.live ?? position) else { return }
        feet = placed
        let size = petSize
        let border = PetPlacement.border(feet: feet, size: size)
        let inset = Self.feetInset(size)
        let width = border.width + 2 * Self.sideRoom
        let height = inset + (border.maxY - feet.y) + Self.headroom
        panel.setFrame(NSRect(x: feet.x - width / 2, y: feet.y - inset, width: width, height: height),
                       display: true)
        model.petScreenRect = NSRect(x: feet.x - size.width / 2, y: feet.y, width: size.width, height: size.height)
        updateHover()
    }

    // MARK: Dragging

    private func updateHover() {
        let over = Preferences.showPet && model.petScreenRect.contains(NSEvent.mouseLocation)
        let wants = over || drag != nil
        if panel.ignoresMouseEvents == wants { panel.ignoresMouseEvents = !wants }
    }

    private func dragBegan() {
        drag = (NSEvent.mouseLocation, feet, nil)
    }

    private func dragMoved() {
        guard let start = drag else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        guard start.live != nil || hypot(dx, dy) > Self.dragSlop else { return }
        model.isDragging = true
        // Kept to the screen under the pointer, so the pet can be carried
        // from one display to another but never straddles them.
        let screens = NSScreen.screens.map(\.frame)
        let screen = screens.first { NSMouseInRect(mouse, $0, false) }
            ?? PetPlacement.screen(for: feet, size: petSize, among: screens)
            ?? Self.screen?.frame
        let wanted = CGPoint(x: start.feet.x + dx, y: start.feet.y + dy)
        drag?.live = place(wanted, on: screen)
        layout()
    }

    private func dragEnded() {
        guard let done = drag else { return }
        drag = nil
        model.isDragging = false
        guard let dropped = done.live else { return }
        if let home = home(), hypot(dropped.x - home.x, dropped.y - home.y) < Self.homeSnap {
            Preferences.petPosition = nil
        } else {
            Preferences.petPosition = dropped
        }
        position = Preferences.petPosition
        layout()
    }
}

/// The panel's content: takes every press in the panel (the panel only
/// accepts the mouse while the pointer is on the pet) and reports it.
private final class DragView: NSView {
    var onDown: (() -> Void)?
    var onDrag: (() -> Void)?
    var onUp: (() -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        NSCursor.closedHand.push()
        onDown?()
    }

    override func mouseDragged(with event: NSEvent) { onDrag?() }

    override func mouseUp(with event: NSEvent) {
        NSCursor.pop()
        onUp?()
    }
}

extension NSScreen {
    /// The MacBook's own display, not an external one.
    var isBuiltIn: Bool {
        guard let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return false
        }
        return CGDisplayIsBuiltin(id) != 0
    }
}
