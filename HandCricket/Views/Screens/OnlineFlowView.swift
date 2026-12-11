import SwiftUI

/// Full-screen online flow: lobby (search / host / join) that swaps into the match.
struct OnlineFlowView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var lobby: OnlineLobbyViewModel
    @State private var copied = false

    init(flow: OnlineFlow) {
        _lobby = StateObject(wrappedValue: OnlineLobbyViewModel(flow: flow))
    }

    private var mode: MatchMode {
        if case .quickMatch = lobby.flow { return .quick }
        return .friends
    }

    var body: some View {
        ZStack {
            if case let .matched(info) = lobby.state {
                MatchView(
                    setup: MatchSetup(kind: .online(info), format: info.format),
                    onExit: appState.closeFlow,
                    onFindAnother: appState.restartQuickMatch
                )
                .transition(.opacity)
            } else if case let .standIn(opponent) = lobby.state {
                MatchView(
                    setup: MatchSetup(kind: .standIn(opponent), format: .quickBlitz),
                    onExit: appState.closeFlow,
                    onFindAnother: appState.restartQuickMatch
                )
                .transition(.opacity)
            } else {
                lobbyScreen
            }
        }
        .animation(.easeInOut(duration: 0.3), value: lobby.isMatched)
        .onAppear { lobby.start() }
        .onDisappear { lobby.cancel() }
    }

    private var lobbyScreen: some View {
        VStack(spacing: 0) {
            HStack {
                CircleIconButton(icon: "xmark", accessibility: "Close") {
                    lobby.cancel()
                    appState.closeFlow()
                }
                Spacer()
                HStack(spacing: 8) {
                    ModeBadge(mode: mode, size: 26)
                    Text(headerTitle)
                        .font(.ui(16, .bold))
                        .foregroundColor(Theme.textPrimary)
                }
                Spacer()
                Color.clear.frame(width: 42, height: 42)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer(minLength: 12)
            content
                .padding(.horizontal, 24)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .id(stateKey)
            Spacer(minLength: 12)
        }
        .background(AppBackground(glow: mode.style.color))
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: stateKey)
    }

    private var headerTitle: String {
        switch lobby.flow {
        case .quickMatch: return "Quick Match"
        case .hostRoom: return "Your room"
        case .joinRoom: return "Join a room"
        }
    }

    /// Changes whenever the lobby moves to a different screen, to drive the transition.
    private var stateKey: String {
        switch lobby.state {
        case .idle, .creatingRoom: return "setup"
        case .searching: return "search"
        case .hosting: return "host"
        case .joining: return "join"
        case .matched, .standIn: return "matched"
        case .failed: return "failed"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch lobby.state {
        case .idle, .creatingRoom:
            ConnectingPanel(title: "Setting up your room", subtitle: "Connecting to the game server…", tint: mode.style.color)
        case .searching:
            searching
        case let .hosting(code):
            hosting(code: code)
        case let .joining(code):
            ConnectingPanel(title: "Joining room \(code)", subtitle: "Taking your seat…", tint: mode.style.color)
        case .matched, .standIn:
            EmptyView()
        case let .failed(failure):
            failureView(failure)
        }
    }

    // MARK: Searching

    private var searching: some View {
        VStack(spacing: 28) {
            SearchRadar(avatarId: lobby.myAvatar, tint: mode.style.color)
                .frame(width: 250, height: 250)
            VStack(spacing: 8) {
                Text("Finding a rival…")
                    .font(.display(28, .black))
                    .foregroundColor(Theme.textPrimary)
                Text(lobby.elapsedText)
                    .font(.number(18, .bold))
                    .foregroundColor(mode.style.color)
                    .contentTransition(.numericText())
                Text("Super Over · 1 over · 1 wicket")
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
            }
        }
    }

    // MARK: Hosting

    private func hosting(code: String) -> some View {
        let tint = mode.style.color
        return VStack(spacing: 24) {
            VStack(spacing: 8) {
                Chip(text: "Room ready", icon: "checkmark", color: tint)
                Text("Share this code")
                    .font(.display(28, .black))
                    .foregroundColor(Theme.textPrimary)
                Text("Your friend opens Hand Cricket Pro, taps Join a room, and types it in.")
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 7) {
                ForEach(Array(code.enumerated()), id: \.offset) { index, digit in
                    Text(String(digit))
                        .font(.number(32, .black))
                        .foregroundColor(Theme.textPrimary)
                        .frame(width: 46, height: 64)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.opacity(0.14)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(tint.opacity(0.5), lineWidth: 1.5))
                        .padding(.leading, index == 3 ? 8 : 0)
                        .appear(index, step: 0.05)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Room code \(code.map(String.init).joined(separator: " "))")

            HStack(spacing: 10) {
                ShareLink(item: AppState.inviteMessage(code: code)) {
                    Label("Send invite", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(PrimaryButtonStyle(tint: tint))
                Button {
                    UIPasteboard.general.string = code
                    Haptics.shared.impact(.light)
                    withAnimation(.spring()) { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation { copied = false } }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc.fill")
                        .contentTransition(.opacity)
                }
                .buttonStyle(SecondaryButtonStyle(tint: copied ? tint : Theme.textPrimary))
                .frame(width: 70)
                .accessibilityLabel(copied ? "Code copied" : "Copy code")
            }

            HStack(spacing: 10) {
                WaitingDots(color: tint)
                Text("Waiting for your friend to join")
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.textSecondary)
            }
            if case let .hostRoom(format) = lobby.flow {
                Text("\(format.title) · \(format.subtitle)")
                    .font(.ui(13, .semibold))
                    .foregroundColor(Theme.textTertiary)
            }
        }
    }

    // MARK: Failure

    private func failureView(_ failure: OnlineLobbyViewModel.Failure) -> some View {
        let look = FailureLook(kind: failure.kind, modeTint: mode.style.color)
        return VStack(spacing: 18) {
            Image(systemName: look.icon)
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(look.tint)
                .frame(width: 84, height: 84)
                .background(Circle().fill(look.tint.opacity(0.14)))
                .overlay(Circle().stroke(look.tint.opacity(0.3), lineWidth: 1))
            Text(failure.title)
                .font(.display(26, .black))
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(failure.message)
                .font(.ui(15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                Button {
                    Haptics.shared.tap()
                    lobby.start()
                } label: {
                    Label("Try again", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle(tint: mode.style.color))
                if failure.kind != .room {
                    // Online isn't possible right now; offer a match that needs no server.
                    Button {
                        lobby.cancel()
                        appState.playSoloInstead()
                    } label: {
                        Label("Play Solo instead", systemImage: MatchMode.solo.style.icon)
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: MatchMode.solo.style.color))
                }
                Button("Close") { appState.closeFlow() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, 6)
        }
    }
}

/// Picture for each kind of lobby failure, so a server refusal never looks like lost Wi-Fi.
private struct FailureLook {
    let icon: String
    let tint: Color

    init(kind: OnlineLobbyViewModel.Failure.Kind, modeTint: Color) {
        switch kind {
        case .offline:
            icon = "wifi.slash"
            tint = Theme.danger
        case .server:
            icon = "exclamationmark.triangle.fill"
            tint = Theme.gold
        case .room:
            icon = "number.circle.fill"
            tint = modeTint
        }
    }
}

/// Radar rings around your avatar while matchmaking, with a "?" rival orbiting.
private struct SearchRadar: View {
    let avatarId: Int
    let tint: Color
    @State private var animate = false
    @State private var orbit = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(tint.opacity(0.55), lineWidth: 2)
                    .scaleEffect(animate ? 1 : 0.3)
                    .opacity(animate ? 0 : 0.9)
                    .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(index) * 0.8), value: animate)
            }
            Circle().stroke(Theme.stroke, lineWidth: 1).padding(30)
            Circle().stroke(Theme.stroke, lineWidth: 1).padding(70)

            Text("?")
                .font(.display(22, .black))
                .foregroundColor(Theme.textSecondary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.surfaceRaised))
                .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
                .offset(y: -95)
                .rotationEffect(.degrees(orbit ? 360 : 0))
                .animation(.linear(duration: 6).repeatForever(autoreverses: false), value: orbit)

            AvatarView(avatarId: avatarId, size: 84, ring: true)
                .shadow(color: tint.opacity(0.5), radius: 24)
        }
        .onAppear {
            animate = true
            orbit = true
        }
        .accessibilityHidden(true)
    }
}

/// Three dots bouncing in turn.
struct WaitingDots: View {
    var color: Color = Theme.accent
    @State private var phase = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                    .offset(y: phase ? -4 : 2)
                    .animation(.easeInOut(duration: 0.45).repeatForever().delay(Double(index) * 0.15), value: phase)
            }
        }
        .onAppear { phase = true }
        .accessibilityHidden(true)
    }
}

struct ConnectingPanel: View {
    let title: String
    let subtitle: String
    var tint: Color = Theme.accent

    var body: some View {
        VStack(spacing: 18) {
            WaitingDots(color: tint)
                .scaleEffect(1.6)
                .frame(height: 30)
            Text(title)
                .font(.display(24, .black))
                .foregroundColor(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.ui(15))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
