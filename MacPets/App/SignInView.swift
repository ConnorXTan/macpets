import AppKit
import PetKit
import SwiftUI

/// Signing in, in the same warm room as Settings: Mochi waiting on a peach
/// cushion, then one step at a time. An email, the 6-digit code sent to it,
/// and a username if the account has none yet.
struct SignInView: View {
    @ObservedObject var account: Account
    @State private var email = ""
    @State private var code = ""
    @State private var username = ""
    @FocusState private var focus: Field?

    enum Field { case email, code, username }

    /// The window's size, title bar included.
    static let size = NSSize(width: 380, height: 500)

    /// The step on screen.
    private enum Step: Hashable {
        case email, code(String), username, done
    }

    private var step: Step {
        switch account.state {
        case .signedOut: return .email
        case .codeSent(let email): return .code(email)
        case .needsUsername: return .username
        case .signedIn: return .done
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Cushion()
                .padding(.bottom, 18)
            Group {
                switch step {
                case .email: emailStep
                case .code(let address): codeStep(address)
                case .username: usernameStep
                case .done: doneStep
                }
            }
            .transition(.opacity.combined(with: .offset(y: 6)))
            .id(step)
            if let error = account.error {
                Label(error, systemImage: "exclamationmark.bubble.fill")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.alarm)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .padding(.top, 44)
        .padding(.bottom, 26)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Theme.paper)
        .background(RoomWindowChrome())
        .tint(Theme.berry)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: step)
        .animation(.easeOut(duration: 0.2), value: account.error)
        .onAppear { focusStep() }
        .onChange(of: step) { focusStep() }
    }

    // MARK: Steps

    private var emailStep: some View {
        VStack(spacing: 18) {
            Heading(title: "Sign in to Mac Pets",
                    caption: "Your pet earns XP while you pet it. We'll email you a 6-digit code, no password needed.")
            RoomField(focused: focus == .email) {
                TextField("you@example.com", text: $email)
                    .focused($focus, equals: .email)
                    .onSubmit(sendCode)
            }
            PrimaryButton(title: "Email Me a Code", busyTitle: "Sending…", busy: account.working,
                          action: sendCode)
                .disabled(email.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func codeStep(_ address: String) -> some View {
        VStack(spacing: 18) {
            Heading(title: "Check your email",
                    caption: "Type the 6-digit code we sent to \(address).")
            RoomField(focused: focus == .code) {
                TextField("000000", text: $code)
                    .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                    .tracking(10)
                    .multilineTextAlignment(.center)
                    .textContentType(.oneTimeCode)
                    .focused($focus, equals: .code)
                    .onSubmit(verify)
                    .onChange(of: code) {
                        let digits = String(code.filter(\.isNumber).prefix(6))
                        if digits != code { code = digits }
                        if digits.count == 6, !account.working { verify() }
                    }
            }
            PrimaryButton(title: "Sign In", busyTitle: "Signing In…", busy: account.working, action: verify)
                .disabled(code.count != 6)
            HStack(spacing: 18) {
                LinkButton(title: "Send a new code") {
                    code = ""
                    Task { await account.resendCode() }
                }
                LinkButton(title: "Use a different email") {
                    code = ""
                    account.changeEmail()
                }
            }
            .disabled(account.working)
        }
    }

    private var usernameStep: some View {
        VStack(spacing: 18) {
            Heading(title: account.usernameRemoved ? "Pick a new username" : "Pick a username",
                    caption: account.usernameRemoved
                        ? "Your last one broke the username rules, so it was removed. Your pets and XP are safe."
                        : "It's how friends will find you. 3 to 20 letters or numbers, and one underscore if you like.")
            RoomField(focused: focus == .username) {
                HStack(spacing: 2) {
                    Text("@").foregroundStyle(Theme.inkSoft)
                    TextField("mochi_fan", text: $username)
                        .focused($focus, equals: .username)
                        .onSubmit(claim)
                }
            }
            PrimaryButton(title: "Continue", busyTitle: "Saving…", busy: account.working, action: claim)
                .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty)
            LinkButton(title: "Sign out") { Task { await account.signOut() } }
                .disabled(account.working)
        }
    }

    private var doneStep: some View {
        Heading(title: "You're in", caption: "Your pet is back on your screen.")
    }

    // MARK: Actions

    private func sendCode() {
        guard !account.working else { return }
        Task { await account.sendCode(to: email) }
    }

    private func verify() {
        guard !account.working, code.count == 6 else { return }
        Task {
            await account.verify(code: code)
            if case .codeSent = account.state { code = "" }
        }
    }

    private func claim() {
        guard !account.working else { return }
        Task { await account.claim(username: username) }
    }

    private func focusStep() {
        // After the window has settled, or the field won't take it.
        DispatchQueue.main.async {
            switch step {
            case .email: focus = .email
            case .code: focus = .code
            case .username: focus = .username
            case .done: focus = nil
            }
        }
    }
}

// MARK: Pieces

/// Mochi on a peach cushion, with a soft shadow at its feet.
private struct Cushion: View {
    private static let mochi = DefaultPet.image(size: 240)

    var body: some View {
        ZStack(alignment: .bottom) {
            Circle()
                .fill(LinearGradient(colors: [Theme.wash, Theme.surface], startPoint: .bottom, endPoint: .top))
                .frame(width: 128, height: 128)
                .shadow(color: Color(red: 0.45, green: 0.25, blue: 0.15).opacity(0.12), radius: 10, y: 4)
            Ellipse()
                .fill(Theme.ink.opacity(0.10))
                .frame(width: 70, height: 9)
                .offset(y: -18)
            if let mochi = Self.mochi {
                Image(decorative: mochi, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: 84)
                    .offset(y: -22)
            }
        }
        .frame(height: 128)
        .accessibilityHidden(true)
    }
}

private struct Heading: View {
    let title: String
    let caption: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(Theme.rounded(22, .bold))
                .foregroundStyle(Theme.ink)
            Text(caption)
                .font(Theme.rounded(13))
                .foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A text field on a white card, its border turning berry while typing.
private struct RoomField<Content: View>: View {
    let focused: Bool
    @ViewBuilder var content: Content

    var body: some View {
        content
            .textFieldStyle(.plain)
            .font(Theme.rounded(15))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(focused ? Theme.berry : Theme.line, lineWidth: focused ? 1.5 : 1))
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// The step's one big button: berry, full width, Return presses it.
private struct PrimaryButton: View {
    let title: String
    let busyTitle: String
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(busy ? busyTitle : title)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(SoftButtonStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
        .disabled(busy)
    }
}

/// A quiet berry text button for the way back.
private struct LinkButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(Theme.rounded(12, .semibold))
            .foregroundStyle(Theme.berry)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

/// The sign-in window: one of it, shown while signed out and closed on
/// signing in. Closing it by hand leaves Mac Pets in the menu bar, where
/// Sign In… brings it back.
@MainActor
enum SignInWindow {
    private static var window: NSWindow?

    static func show(_ account: Account) {
        let window = window ?? make(account)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    static func close() {
        window?.close()
    }

    private static func make(_ account: Account) -> NSWindow {
        let host = NSHostingController(rootView: SignInView(account: account))
        // The view is drawn under the title bar, so the window is its size exactly.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.setFrame(NSRect(origin: .zero, size: SignInView.size), display: false)
        window.title = "Sign In to Mac Pets"
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        return window
    }
}
