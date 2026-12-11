import SwiftUI

/// Root of the main app: a real `TabView` (each tab keeps its scroll position and state) with
/// the system bar hidden behind a custom floating tab bar.
struct MainTabView: View {
    @EnvironmentObject private var appState: AppState

    /// Bottom padding every tab's scroll content needs to clear the floating bar.
    static let tabBarClearance: CGFloat = 120

    var body: some View {
        TabView(selection: $appState.tab) {
            PlayView()
                .tag(AppState.Tab.play)
                .toolbar(.hidden, for: .tabBar)
            MatchesView()
                .tag(AppState.Tab.matches)
                .toolbar(.hidden, for: .tabBar)
            ProfileView()
                .tag(AppState.Tab.profile)
                .toolbar(.hidden, for: .tabBar)
        }
        .overlay(alignment: .bottom) {
            FloatingTabBar(selection: $appState.tab)
                .padding(.bottom, 6)
        }
        // Soft scrim under the status bar so scrolled content doesn't collide with the clock.
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .background(Theme.backgroundTop.opacity(0.94).ignoresSafeArea(edges: .top))
        }
        .ignoresSafeArea(.keyboard)
        .sheet(item: $appState.setupSheet, onDismiss: appState.setupSheetDismissed) { sheet in
            Group {
                switch sheet {
                case .solo: SoloSetupSheet()
                case .passAndPlay: PassAndPlaySetupSheet()
                case .friendsHost: FriendsSetupSheet(startHosting: true)
                case .friendsJoin: FriendsSetupSheet(startHosting: false)
                }
            }
            .environmentObject(appState)
            .presentationDetents([.large])
            .themedSheet()
        }
    }
}

private struct FloatingTabBar: View {
    @Binding var selection: AppState.Tab
    @Namespace private var pill

    private let items: [(tab: AppState.Tab, title: String, icon: String)] = [
        (.play, "Play", "hand.raised.fill"),
        (.matches, "Matches", "clock.arrow.circlepath"),
        (.profile, "Profile", "person.crop.circle.fill"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.tab) { item in
                let selected = selection == item.tab
                Button {
                    guard !selected else { return }
                    Haptics.shared.selection()
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { selection = item.tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .symbolBounce(value: selected)
                        Text(item.title)
                            .font(.ui(11, .bold))
                    }
                    .foregroundColor(selected ? Theme.ink : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Theme.accent)
                                .shadow(color: Theme.accent.opacity(0.4), radius: 10, y: 3)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle(scale: 0.92))
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Capsule().fill(.ultraThinMaterial))
        .background(Capsule().fill(Theme.surface.opacity(0.75)))
        .overlay(Capsule().stroke(Theme.strokeStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
        .padding(.horizontal, 28)
        .environment(\.colorScheme, .dark)
    }
}
