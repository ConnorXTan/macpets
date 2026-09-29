import AppKit
import Combine
import PetKit
import SwiftUI

/// The transparent, click-through panel the pet lives in: hung from the top
/// of the notched screen, centred on the notch, just deep enough for the
/// menu bar plus the pet. On a Mac without a notch it hangs from the middle
/// of the main screen's menu bar instead.
@MainActor
final class NotchWindow {
    /// Gap between the pet's feet and the bottom of the window.
    static let footMargin: CGFloat = 6

    private let model: PetModel
    private let panel: NSPanel
    private var observers: [Any] = []
    private var cancellables: Set<AnyCancellable> = []
    private var petHeight = Preferences.petHeight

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
        // A new picture can change the pet's width.
        model.$sprite.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.layout() }
        }.store(in: &cancellables)
    }

    func show() {
        applyPreferences()
    }

    private func applyPreferences() {
        if Preferences.petHeight != petHeight {
            petHeight = Preferences.petHeight
            rebuild()
        }
        if Preferences.showPet {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if panel.isVisible {
            panel.orderOut(nil)
        }
    }

    private func rebuild() {
        panel.contentView = NSHostingView(rootView: PetView(model: model, petHeight: petHeight))
        layout()
    }

    // MARK: Geometry

    /// The screen with a notch, else the main one.
    static var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private func layout() {
        guard let screen = Self.screen else { return }
        let frame = screen.frame
        let menuBar = screen.safeAreaInsets.top > 0
            ? screen.safeAreaInsets.top
            : frame.maxY - screen.visibleFrame.maxY
        // The notch sits between the two unobscured top corners.
        var centerX = frame.midX
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            centerX = frame.minX + left.width + (frame.width - left.width - right.width) / 2
        }

        let width = max(240, petHeight * 2.2)
        let height = menuBar + petHeight + 8 + Self.footMargin
        panel.setFrame(NSRect(x: centerX - width / 2, y: frame.maxY - height, width: width, height: height),
                       display: true)

        let pet = PetView.petSize(model.sprite.image, height: petHeight, maxWidth: width - 16)
        model.petScreenRect = NSRect(x: centerX - pet.width / 2, y: frame.maxY - height + Self.footMargin,
                                     width: pet.width, height: pet.height)
    }
}
