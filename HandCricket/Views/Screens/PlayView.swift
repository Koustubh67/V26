import SwiftUI

/// Play tab: who you are, the headline Quick Match, your form, and the other three modes.
struct PlayView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = HomeViewModel()
    @State private var showRules = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                header.appear(0)
                QuickMatchHero(
                    connection: vm.connection,
                    errorMessage: vm.connectionError,
                    onPlay: {
                        Haptics.shared.impact(.medium)
                        appState.launch(.online(.quickMatch))
                    },
                    onRetry: vm.retryConnection
                )
                .appear(1)
                formCard.appear(2)
                moreModes.appear(3)
                recent.appear(4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, MainTabView.tabBarClearance)
        }
        .background(AppBackground())
        .sheet(isPresented: $showRules) {
            HowToPlayView().themedSheet()
        }
        .sheet(item: $vm.selectedMatch) { match in
            ScorecardSheet(match: match).themedSheet()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.shared.selection()
                appState.tab = .profile
            } label: {
                AvatarView(avatarId: vm.profile.avatarId, size: 48)
            }
            .buttonStyle(PressableStyle(scale: 0.9))
            .accessibilityLabel("Your profile")

            VStack(alignment: .leading, spacing: 1) {
                Text(vm.greeting)
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.textSecondary)
                Text(vm.profile.displayName)
                    .font(.display(22))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            CircleIconButton(icon: "info", accessibility: "How to play") { showRules = true }
        }
    }

    // MARK: Form guide

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your form")
                        .font(.display(20, .bold))
                        .foregroundColor(Theme.textPrimary)
                    if let streak = vm.streakText {
                        Label(streak, systemImage: "flame.fill")
                            .font(.ui(13, .semibold))
                            .foregroundColor(Theme.gold)
                    }
                }
                Spacer()
                Button {
                    Haptics.shared.selection()
                    appState.tab = .matches
                } label: {
                    HStack(spacing: 3) {
                        Text("All matches")
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .font(.ui(14, .semibold))
                    .foregroundColor(Theme.accent)
                }
            }

            if vm.form.isEmpty {
                HStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { _ in
                        Circle()
                            .strokeBorder(Theme.strokeStrong, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                            .frame(width: 34, height: 34)
                    }
                }
                Text("Your last five results show up here. Win a few to start a streak.")
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(vm.form.enumerated()), id: \.offset) { index, outcome in
                        FormDot(outcome: outcome, isLatest: index == vm.form.count - 1)
                    }
                    Spacer(minLength: 0)
                }
            }

            Rectangle().fill(Theme.stroke).frame(height: 1)

            HStack(spacing: 0) {
                miniStat("Played", "\(vm.stats.matchesPlayed)")
                miniStat("Win rate", vm.winRateText, tint: Theme.accent)
                miniStat("Best", "\(vm.stats.highestScore)")
                miniStat("Wickets", "\(vm.stats.totalWickets)")
            }
        }
        .cardStyle()
    }

    private func miniStat(_ label: String, _ value: String, tint: Color = Theme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.number(22))
                .foregroundColor(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(.ui(12, .semibold))
                .foregroundColor(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Other modes

    private var moreModes: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: "More ways to play")
            FriendsCard(
                onHost: { appState.setupSheet = .friendsHost },
                onJoin: { appState.setupSheet = .friendsJoin }
            )
            HStack(spacing: 12) {
                ModeTile(mode: .solo, subtitle: "Rookie, Pro or Legend. No internet needed.") {
                    appState.setupSheet = .solo
                }
                ModeTile(mode: .passAndPlay, subtitle: "Two players take turns on this phone.") {
                    appState.setupSheet = .passAndPlay
                }
            }
        }
    }

    // MARK: Recent

    @ViewBuilder
    private var recent: some View {
        if !vm.recentMatches.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Recent matches", actionTitle: "See all") {
                    Haptics.shared.selection()
                    appState.tab = .matches
                }
                ForEach(vm.recentMatches) { match in
                    Button {
                        Haptics.shared.selection()
                        vm.selectedMatch = match
                    } label: {
                        MatchRow(match: match)
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                    .accessibilityIdentifier("matchRow")
                    .accessibilityHint("Opens the full scorecard")
                }
            }
        }
    }
}

// MARK: - Quick Match hero

private struct QuickMatchHero: View {
    let connection: HomeViewModel.Connection
    let errorMessage: String?
    let onPlay: () -> Void
    let onRetry: () -> Void

    /// Hands "shake" three times, then throw numbers, like a real round.
    @State private var throwNumbers: (Int, Int)?
    @State private var timer = Timer.publish(every: 2.4, on: .main, in: .common).autoconnect()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(colors: [Color(hex: 0xFFE066), Theme.accent, Color(hex: 0xF5A40C)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            // Pitch rings in the corner.
            ZStack {
                ForEach(0..<4, id: \.self) { ring in
                    Circle()
                        .stroke(Theme.ink.opacity(0.07), lineWidth: 18)
                        .frame(width: CGFloat(120 + ring * 70), height: CGFloat(120 + ring * 70))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .offset(x: 90, y: -70)
            .clipShape(shape)

            // Sits in the open space right of the subtitle, clear of the title and button.
            hands
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 20)
                .padding(.top, 112)

            VStack(alignment: .leading, spacing: 10) {
                liveBadge
                Text("Quick Match")
                    .font(.display(34, .black))
                    .foregroundColor(Theme.ink)
                    .padding(.top, 4)
                Text("Face a live player.\nOne over. One wicket.")
                    .font(.ui(15, .semibold))
                    .foregroundColor(Theme.ink.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 14)
                Button(action: onPlay) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                        Text("Find a match")
                    }
                }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.ink, foreground: Theme.accent))
                .accessibilityIdentifier("quickMatchButton")

                if let errorMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(errorMessage).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("Retry", action: onRetry).font(.ui(13, .heavy))
                    }
                    .font(.ui(13, .semibold))
                    .foregroundColor(Theme.ink.opacity(0.8))
                }
            }
            .padding(20)
        }
        .frame(minHeight: 268)
        .shadow(color: Theme.accent.opacity(0.22), radius: 30, y: 14)
        .onReceive(timer) { _ in cycleHands() }
    }

    private var hands: some View {
        HStack(spacing: -6) {
            PumpingHand(number: throwNumbers?.0, tint: Theme.ink.opacity(0.9), size: 62,
                        pumping: throwNumbers == nil, outlineColor: Theme.accent.opacity(0.9))
                .rotationEffect(.degrees(-10))
            PumpingHand(number: throwNumbers?.1, tint: Color.white.opacity(0.92), size: 62,
                        pumping: throwNumbers == nil, outlineColor: Theme.accentDeep)
                .scaleEffect(x: -1, y: 1)
                .rotationEffect(.degrees(10))
        }
        .accessibilityHidden(true)
    }

    private func cycleHands() {
        if throwNumbers == nil {
            var a = Int.random(in: 1...6)
            let b = Int.random(in: 1...6)
            if Bool.random() { a = b }   // sometimes show an "out"
            throwNumbers = (a, b)
        } else {
            throwNumbers = nil
        }
    }

    @ViewBuilder
    private var liveBadge: some View {
        HStack(spacing: 7) {
            switch connection {
            case let .online(players):
                LiveDot(color: Theme.success, size: 7)
                Text("\(players) online now")
            case .connecting:
                ProgressView().tint(Theme.accent).scaleEffect(0.6).frame(width: 8, height: 8)
                Text("Connecting…")
            case .offline:
                Circle().fill(Theme.danger).frame(width: 7, height: 7)
                Text("Offline")
            case .unavailable:
                Circle().fill(Theme.gold).frame(width: 7, height: 7)
                Text("Online unavailable")
            }
        }
        .font(.ui(12, .bold))
        .foregroundColor(Theme.accent)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.ink.opacity(0.9)))
    }
}

// MARK: - Mode cards

private struct FriendsCard: View {
    let onHost: () -> Void
    let onJoin: () -> Void

    var body: some View {
        let style = MatchMode.friends.style
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                ModeBadge(mode: .friends, size: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Play with friends")
                        .font(.display(20))
                        .foregroundColor(Theme.textPrimary)
                    Text("Make a private room, then share the code or invite link.")
                        .font(.ui(14))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                Button {
                    Haptics.shared.tap()
                    onHost()
                } label: {
                    Label("Host a room", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle(tint: style.color, height: 48))

                Button {
                    Haptics.shared.tap()
                    onJoin()
                } label: {
                    Label("Join with code", systemImage: "number")
                }
                .buttonStyle(SecondaryButtonStyle(tint: style.color, height: 48))
            }
        }
        .cardStyle(tint: style.color)
    }
}

private struct ModeTile: View {
    let mode: MatchMode
    let subtitle: String
    let action: () -> Void

    var body: some View {
        let style = mode.style
        Button {
            Haptics.shared.tap()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    ModeBadge(mode: mode, size: 46)
                    Spacer()
                    Chip(text: style.availability, color: style.color)
                }
                Spacer(minLength: 18)
                Text(style.title)
                    .font(.display(20))
                    .foregroundColor(Theme.textPrimary)
                Text(subtitle)
                    .font(.ui(13))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
            .cardStyle(padding: 16, tint: style.color)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: style.icon)
                    .font(.system(size: 70, weight: .black))
                    .foregroundColor(style.color.opacity(0.07))
                    .offset(x: 6, y: 8)
                    .clipped()
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(style.title). \(subtitle)")
    }
}

private struct FormDot: View {
    let outcome: MatchSummary.Outcome
    var isLatest = false

    var body: some View {
        let (letter, fill, text): (String, Color, Color) = {
            switch outcome {
            case .won: return ("W", Theme.accent, Theme.ink)
            case .lost: return ("L", Theme.danger, Theme.ink)
            case .tied: return ("T", Theme.gold, Theme.ink)
            }
        }()
        Text(letter)
            .font(.ui(14, .black))
            .foregroundColor(text)
            .frame(width: 34, height: 34)
            .background(Circle().fill(fill))
            .overlay(Circle().stroke(Color.white.opacity(isLatest ? 0.9 : 0), lineWidth: 2).padding(-4))
            .accessibilityLabel(outcome.rawValue)
    }
}
