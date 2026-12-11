import SwiftUI

/// Profile tab: your player card, career stats, settings and data controls.
struct ProfileView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var vm = ProfileViewModel()

    private var profile: PlayerProfile { vm.profile }
    private var stats: PlayerStats { vm.stats }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                playerCard.appear(0)
                careerSection.appear(1)
                settingsSection.appear(2)
                dataSection.appear(3)
                Text("Hand Cricket Pro · v\(vm.appVersion)")
                    .font(.ui(12, .semibold))
                    .foregroundColor(Theme.textTertiary)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, MainTabView.tabBarClearance)
        }
        .background(AppBackground(glow: AvatarView.color(for: profile.avatarId)))
        .sheet(isPresented: $vm.isEditing) {
            EditProfileSheet(vm: vm)
                .presentationDetents([.large])
                .themedSheet()
        }
        .alert("Delete all your data?", isPresented: $vm.isConfirmingDelete) {
            Button("Delete", role: .destructive) { vm.deleteData { appState.startOver() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes your profile, stats and match history from this phone and from our servers. It can't be undone.")
        }
        .alert(item: $vm.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message), dismissButton: .default(Text("OK")))
        }
    }

    // MARK: Player card

    private var playerCard: some View {
        let color = AvatarView.color(for: profile.avatarId)
        return VStack(spacing: 14) {
            Button {
                Haptics.shared.tap()
                vm.beginEditing()
            } label: {
                AvatarView(avatarId: profile.avatarId, size: 96, ring: true)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .black))
                            .foregroundColor(Theme.ink)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.textPrimary))
                            .overlay(Circle().stroke(Theme.background, lineWidth: 3))
                            .offset(x: 4, y: 4)
                    }
            }
            .buttonStyle(PressableStyle(scale: 0.94))
            .accessibilityLabel("Change avatar")
            .padding(.top, 8)

            VStack(spacing: 4) {
                Text(profile.displayName)
                    .font(.display(28, .black))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(vm.memberSince)
                    .font(.ui(14))
                    .foregroundColor(Theme.textSecondary)
            }

            HStack(spacing: 8) {
                Chip(text: AvatarView.name(for: profile.avatarId), icon: AvatarView.symbol(for: profile.avatarId), color: color)
                if stats.bestStreak > 0 {
                    Chip(text: "Best streak \(stats.bestStreak)", icon: "flame.fill", color: Theme.gold)
                }
            }

            Button {
                Haptics.shared.tap()
                vm.beginEditing()
            } label: {
                Label("Edit name & avatar", systemImage: "pencil")
            }
            .buttonStyle(SecondaryButtonStyle(height: 46))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 20, tint: color)
    }

    // MARK: Career

    private var careerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Career")
            Text("Quick Match, Friends and Solo games count here. Pass & Play doesn't.")
                .font(.ui(13))
                .foregroundColor(Theme.textTertiary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                StatTile(label: "Matches", value: "\(stats.matchesPlayed)", icon: "sportscourt.fill")
                StatTile(label: "Wins", value: "\(stats.wins)", tint: Theme.accent, icon: "trophy.fill")
                StatTile(label: "Win rate", value: vm.winRateText, icon: "percent")
                StatTile(label: "Best score", value: "\(stats.highestScore)", tint: Theme.gold, icon: "star.fill")
                StatTile(label: "Total runs", value: "\(stats.totalRuns)", icon: "figure.run")
                StatTile(label: "Wickets", value: "\(stats.totalWickets)", tint: Theme.sky, icon: "scope")
            }
        }
    }

    // MARK: Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Settings")
            VStack(spacing: 0) {
                toggleRow("Haptics", detail: "Feel every run and wicket", icon: "iphone.radiowaves.left.and.right",
                          color: Theme.violet, isOn: $vm.hapticsEnabled)
                divider
                toggleRow("Sound & crowd", detail: "Bat, ball and stadium noise", icon: "speaker.wave.2.fill",
                          color: Theme.green, isOn: $vm.soundEnabled)
                divider
                toggleRow("Shot clock in Solo", detail: "5 seconds per ball against Rookie, Pro and Legend", icon: "timer",
                          color: Theme.sky, isOn: $vm.soloShotClock)
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.stroke).frame(height: 1).padding(.leading, 64)
    }

    private func toggleRow(_ title: String, detail: String, icon: String, color: Color, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.ink)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.ui(16, .semibold))
                        .foregroundColor(Theme.textPrimary)
                    Text(detail)
                        .font(.ui(13))
                        .foregroundColor(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.accent)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: Data

    private var dataSection: some View {
        let sync = vm.syncStatus
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Your data")
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: sync.icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(sync.isGood ? Theme.success : Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill((sync.isGood ? Theme.success : Theme.textSecondary).opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sync.title)
                            .font(.ui(16, .semibold))
                            .foregroundColor(Theme.textPrimary)
                        Text(sync.detail)
                            .font(.ui(13))
                            .foregroundColor(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Rectangle().fill(Theme.stroke).frame(height: 1)
                Button {
                    Haptics.shared.impact(.medium)
                    vm.isConfirmingDelete = true
                } label: {
                    HStack(spacing: 8) {
                        if vm.isDeleting {
                            ProgressView().tint(Theme.danger)
                            Text("Deleting…")
                        } else {
                            Image(systemName: "trash.fill")
                            Text("Delete my data")
                        }
                    }
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.danger, height: 50))
                .disabled(vm.isDeleting)
                Text("Removes your name, stats and history everywhere, and gives you a fresh start.")
                    .font(.ui(12))
                    .foregroundColor(Theme.textTertiary)
            }
            .cardStyle(padding: 16)
        }
    }
}

// MARK: - Edit sheet

/// Name and avatar are changed here, and only saved when the player taps Save.
struct EditProfileSheet: View {
    @ObservedObject var vm: ProfileViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.ui(16, .semibold))
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Text("Edit profile")
                    .font(.ui(17, .bold))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                Button("Save") {
                    Haptics.shared.lockIn()
                    vm.saveEdits()
                }
                .font(.ui(16, .bold))
                .foregroundColor(vm.canSaveEdits ? Theme.accent : Theme.textTertiary)
                .disabled(!vm.canSaveEdits)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 10)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    preview
                    nameField
                    avatarGrid
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }

            Button {
                Haptics.shared.lockIn()
                vm.saveEdits()
            } label: {
                Text(vm.hasEdits ? "Save changes" : "No changes yet")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!vm.canSaveEdits)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(AppBackground(glow: AvatarView.color(for: vm.draftAvatar)).animation(.easeInOut, value: vm.draftAvatar))
    }

    private var preview: some View {
        VStack(spacing: 12) {
            AvatarView(avatarId: vm.draftAvatar, size: 104, ring: true)
                .id(vm.draftAvatar)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            Text(ProfileStore.sanitizedName(vm.draftName).isEmpty ? "Your name" : ProfileStore.sanitizedName(vm.draftName))
                .font(.display(24, .black))
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("This is how rivals see you in online matches.")
                .font(.ui(13))
                .foregroundColor(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .animation(.spring(response: 0.4, dampingFraction: 0.65), value: vm.draftAvatar)
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Display name")
                .font(.ui(14, .bold))
                .foregroundColor(Theme.textSecondary)
            TextField("Your name", text: $vm.draftName)
                .font(.ui(18, .bold))
                .foregroundColor(Theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($nameFocused)
                .padding(.horizontal, 16)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surfaceSunken))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(vm.nameProblem == nil ? (nameFocused ? Theme.accent : Theme.strokeStrong) : Theme.danger, lineWidth: 1.5)
                )
                .onChange(of: vm.draftName) { newValue in
                    if newValue.count > 20 { vm.draftName = String(newValue.prefix(20)) }
                }
            Text(vm.nameProblem ?? "3–16 letters or numbers. Spaces become underscores.")
                .font(.ui(12, .medium))
                .foregroundColor(vm.nameProblem == nil ? Theme.textTertiary : Theme.danger)
        }
    }

    private var avatarGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose your avatar")
                .font(.ui(14, .bold))
                .foregroundColor(Theme.textSecondary)
            Text("Tap one to try it on. It's saved when you tap Save.")
                .font(.ui(12))
                .foregroundColor(Theme.textTertiary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 16) {
                ForEach(0..<AvatarView.count, id: \.self) { id in
                    let selected = vm.draftAvatar == id
                    Button {
                        Haptics.shared.selection()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { vm.selectDraftAvatar(id) }
                    } label: {
                        VStack(spacing: 8) {
                            AvatarView(avatarId: id, size: 58, ring: selected)
                                .scaleEffect(selected ? 1.06 : 1)
                                .overlay(alignment: .topTrailing) {
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 20, weight: .bold))
                                            .foregroundStyle(Theme.ink, AvatarView.color(for: id))
                                            .offset(x: 6, y: -6)
                                            .transition(.scale)
                                    }
                                }
                            Text(AvatarView.name(for: id))
                                .font(.ui(12, .bold))
                                .foregroundColor(selected ? Theme.textPrimary : Theme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(PressableStyle(scale: 0.92))
                    .accessibilityLabel("\(AvatarView.name(for: id)) avatar")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }
}
