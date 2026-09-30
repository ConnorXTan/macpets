// TEMP stub — replaced by HandCapture.swift
import CoreGraphics

@MainActor enum HandCaptureWindow {
    /// Opens the camera window; calls `done` with the finished cut-out (fingertips down, transparent) or nil if cancelled.
    static func present(done: @escaping (CGImage?) -> Void) {
        done(nil)
    }
}
