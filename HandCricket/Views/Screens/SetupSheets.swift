import SwiftUI

// MARK: - Shared pieces

/// Sheet layout shared by all three setup sheets: mode header with an ⓘ button, scrolling
/// options, and a pinned start button.
private struct SetupScaffold<Content: View, Footer: View>: View {
    let mode: MatchMode
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    @State private var showRules = false

    var body: some View {
        let style = mode.style
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        ModeBadge(mode: mode, size: 54)
                        VStack(alignment: .leading, spacing: 6) {
                            Chip(text: style.availability, icon: style.isOnline ? "wifi" : "wifi.slash", color: style.color)
                            Text(title)
                                .font(.display(28, .black))
                                .foregroundColor(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        CircleIconButton(icon: "info", accessibility: "How to play", size: 38) { showRules = true }
                    }
                    .appear(0)
                    Text(subtitle)
                        .font(.ui(15))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .appear(1)
                    content.appear(2)
                }
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 24)
            }
            footer
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .background(AppBackground(glow: style.color))
        .sheet(isPresented: $showRules) { HowToPlayView().themedSheet() }
    }
}

private struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.ui(15, .bold))
            .foregroundColor(Theme.textPrimary)
    }
}

/// Match length picker. Each option draws its balls (one dot per ball) and wickets, so the
/// difference between formats is visible, not just written.
struct FormatPicker: View {
    @Binding var selection: MatchFormat
    var tint: Color = Theme.accent

    var body: some View {
        VStack(spacing: 10) {
            ForEach(MatchFormat.all) { format in
                let selected = selection == format
                Button {
                    Haptics.shared.selection()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { selection = format }
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(format.title)
                                .font(.ui(17, .bold))
                                .foregroundColor(Theme.textPrimary)
                            Text("about \(format.approxMinutes) min")
                                .font(.ui(13, .semibold))
                                .foregroundColor(Theme.textTertiary)
                            Spacer()
                            ZStack {
                                Circle().stroke(selected ? tint : Theme.strokeStrong, lineWidth: 2)
                                if selected {
                                    Circle().fill(tint).padding(5).transition(.scale)
                                }
                            }
                            .frame(width: 24, height: 24)
                        }
                        Text(format.blurb)
                            .font(.ui(14))
                            .foregroundColor(Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 14) {
                            BallDots(overs: format.overs, tint: selected ? tint : Theme.textTertiary)
                            Spacer(minLength: 0)
                            HStack(spacing: 5) {
                                ForEach(0..<format.wickets, id: \.self) { _ in
                                    Stumps(color: selected ? Theme.cream : Theme.textTertiary)
                                }
                            }
                        }
                        HStack {
                            Text("\(format.totalBalls) balls each")
                            Spacer()
                            Text("\(format.wickets) wicket\(format.wickets == 1 ? "" : "s")")
                        }
                        .font(.ui(12, .semibold))
                        .foregroundColor(Theme.textTertiary)
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(selected ? tint.opacity(0.1) : Theme.surface))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(selected ? tint : Theme.stroke, lineWidth: selected ? 1.5 : 1))
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                .accessibilityLabel("\(format.title), \(format.subtitle), about \(format.approxMinutes) minute\(format.approxMinutes == 1 ? "" : "s")")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// One dot per ball, grouped by over.
private struct BallDots: View {
    let overs: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<overs, id: \.self) { _ in
                HStack(spacing: 3) {
                    ForEach(0..<6, id: \.self) { _ in
                        Circle().fill(tint).frame(width: 5, height: 5)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Three little stumps, one set per wicket.
private struct Stumps: View {
    let color: Color

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(color).frame(width: 2.5, height: 13)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Solo

struct SoloSetupSheet: View {
    @EnvironmentObject private var appState: AppState
    @State private var difficulty: AIDifficulty = .pro
    @State private var format: MatchFormat = .quickBlitz

    var body: some View {
        let tint = MatchMode.solo.style.color
        SetupScaffold(mode: .solo, title: "Solo match",
                      subtitle: "Play offline against the computer. Pick who you want to face and how long to play.") {
            VStack(alignment: .leading, spacing: 12) {
                FieldLabel(text: "Your opponent")
                ForEach(AIDifficulty.allCases) { level in
                    opponentRow(level, tint: tint)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                FieldLabel(text: "Match length")
                FormatPicker(selection: $format, tint: tint)
            }
        } footer: {
            Button {
                Haptics.shared.impact(.medium)
                appState.launch(.match(MatchSetup(kind: .ai(difficulty), format: format)))
            } label: {
                Label("Start match", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle(tint: tint))
        }
    }

    private func opponentRow(_ level: AIDifficulty, tint: Color) -> some View {
        let selected = difficulty == level
        return Button {
            Haptics.shared.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { difficulty = level }
        } label: {
            HStack(alignment: .top, spacing: 14) {
                OpponentBadge(difficulty: level, size: 48)
                    .saturation(selected ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(level.title)
                            .font(.ui(18, .bold))
                            .foregroundColor(Theme.textPrimary)
                        DifficultyMeter(level: level.stars, color: tint)
                        Text(level.level)
                            .font(.ui(12, .bold))
                            .foregroundColor(Theme.textTertiary)
                    }
                    Text(level.blurb)
                        .font(.ui(14))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(selected ? tint.opacity(0.1) : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(selected ? tint : Theme.stroke, lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .accessibilityLabel("\(level.title), \(level.level). \(level.blurb)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Pass & Play

struct PassAndPlaySetupSheet: View {
    @EnvironmentObject private var appState: AppState
    @State private var player1 = "Player 1"
    @State private var player2 = "Player 2"
    @State private var format: MatchFormat = .classicShort

    var body: some View {
        let tint = MatchMode.passAndPlay.style.color
        SetupScaffold(mode: .passAndPlay, title: "Pass & Play",
                      subtitle: "Two players share this phone. Each picks in private, and a cover screen hides the numbers between turns.") {
            VStack(alignment: .leading, spacing: 12) {
                FieldLabel(text: "Players")
                nameField("Player 1", text: $player1, tint: Theme.accent)
                nameField("Player 2", text: $player2, tint: Theme.cream)
            }
            VStack(alignment: .leading, spacing: 12) {
                FieldLabel(text: "Match length")
                FormatPicker(selection: $format, tint: tint)
            }
        } footer: {
            Button {
                Haptics.shared.impact(.medium)
                let p1 = clean(player1, fallback: "Player 1")
                var p2 = clean(player2, fallback: "Player 2")
                if p1 == p2 { p2 += " 2" }
                appState.launch(.match(MatchSetup(kind: .passAndPlay(p1, p2), format: format)))
            } label: {
                Label("Start match", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle(tint: tint))
        }
    }

    private func clean(_ name: String, fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(14))
    }

    private func nameField(_ label: String, text: Binding<String>, tint: Color) -> some View {
        HStack(spacing: 12) {
            HandGlyph(number: nil, tint: tint, size: 22, outlineColor: Theme.surface)
                .frame(width: 28, height: 28)
            TextField(label, text: text)
                .font(.ui(17, .bold))
                .foregroundColor(Theme.textPrimary)
                .autocorrectionDisabled()
                .submitLabel(.done)
            Image(systemName: "pencil")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.textTertiary)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

// MARK: - Friends

struct FriendsSetupSheet: View {
    @EnvironmentObject private var appState: AppState
    @State private var hosting: Bool
    @State private var format: MatchFormat = .classicShort
    @State private var code = ""
    @FocusState private var codeFocused: Bool
    @Namespace private var segment

    init(startHosting: Bool) {
        _hosting = State(initialValue: startHosting)
    }

    var body: some View {
        let tint = MatchMode.friends.style.color
        SetupScaffold(mode: .friends, title: "Play with friends",
                      subtitle: hosting
                        ? "Create a private room, then send your friend the 6-digit code or invite link."
                        : "Type the 6-digit code your friend sent you.") {
            HStack(spacing: 4) {
                segmentButton("Host a room", selected: hosting, tint: tint) { hosting = true }
                segmentButton("Join a room", selected: !hosting, tint: tint) { hosting = false }
            }
            .padding(4)
            .background(Capsule().fill(Theme.surfaceSunken))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

            if hosting {
                VStack(alignment: .leading, spacing: 12) {
                    FieldLabel(text: "Match length")
                    FormatPicker(selection: $format, tint: tint)
                }
                .transition(.opacity.combined(with: .move(edge: .leading)))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    FieldLabel(text: "Room code")
                    CodeEntry(code: $code, tint: tint, focused: $codeFocused)
                }
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        } footer: {
            if hosting {
                Button {
                    Haptics.shared.impact(.medium)
                    appState.launch(.online(.hostRoom(format)))
                } label: {
                    Label("Create room", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle(tint: tint))
            } else {
                Button {
                    Haptics.shared.impact(.medium)
                    appState.launch(.online(.joinRoom(code)))
                } label: {
                    Label("Join room", systemImage: "arrow.right")
                }
                .buttonStyle(PrimaryButtonStyle(tint: tint))
                .disabled(code.count != 6)
            }
        }
        .onChange(of: hosting) { isHosting in codeFocused = !isHosting }
        .onAppear {
            if !hosting {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { codeFocused = true }
            }
        }
    }

    private func segmentButton(_ title: String, selected: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.selection()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { action() }
        } label: {
            Text(title)
                .font(.ui(15, .bold))
                .foregroundColor(selected ? Theme.ink : Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background {
                    if selected {
                        Capsule().fill(tint).matchedGeometryEffect(id: "segment", in: segment)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Six code boxes over a real text field, so typing, pasting and one-time-code autofill all work.
private struct CodeEntry: View {
    @Binding var code: String
    let tint: Color
    var focused: FocusState<Bool>.Binding

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { index in
                    let digit = index < code.count ? String(Array(code)[index]) : ""
                    let isCursor = index == min(code.count, 5) && focused.wrappedValue
                    Text(digit)
                        .font(.number(28, .heavy))
                        .foregroundColor(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 64)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surfaceSunken))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isCursor || code.count == 6 ? tint : Theme.strokeStrong, lineWidth: isCursor ? 2 : 1)
                        )
                        .scaleEffect(digit.isEmpty ? 1 : 1.02)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: code)
                        .padding(.leading, index == 3 ? 8 : 0)
                }
            }
            .allowsHitTesting(false)

            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .foregroundColor(.clear)
                .tint(.clear)
                .frame(height: 64)
                .focused(focused)
                .accessibilityLabel("Room code")
                .onChange(of: code) { newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(6))
                    if digits != newValue { code = digits }
                    if digits.count == 6 { Haptics.shared.impact(.light) }
                }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
    }
}
