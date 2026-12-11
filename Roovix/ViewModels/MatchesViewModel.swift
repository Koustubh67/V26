import Combine
import Foundation

/// Matches tab: full history grouped by day, filterable by mode, with a summary for the filter.
@MainActor
final class MatchesViewModel: ObservableObject {
    struct Section: Identifiable {
        let id: String
        let title: String
        let matches: [MatchSummary]
    }

    struct Summary {
        var played = 0
        var won = 0
        var lost = 0
        var tied = 0
        var winRate: Double { played == 0 ? 0 : Double(won) / Double(played) }
    }

    /// `nil` shows every mode.
    @Published var filter: MatchMode?
    /// Match whose full scorecard is open.
    @Published var selectedMatch: MatchSummary?

    private let profileStore: ProfileStore
    private var cancellables = Set<AnyCancellable>()

    init() {
        profileStore = .shared
        profileStore.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var allMatches: [MatchSummary] { profileStore.recentMatches }
    var isEmpty: Bool { allMatches.isEmpty }
    var filters: [MatchMode?] { [nil] + MatchMode.allCases }

    var filtered: [MatchSummary] {
        guard let filter else { return allMatches }
        return allMatches.filter { $0.resolvedKind == filter }
    }

    func count(for mode: MatchMode?) -> Int {
        guard let mode else { return allMatches.count }
        return allMatches.filter { $0.resolvedKind == mode }.count
    }

    /// Wins and losses for the current filter. Pass & Play is two local players, so it has no
    /// "you won" — it's left out of the record.
    var summary: Summary {
        var result = Summary()
        for match in filtered where match.resolvedKind.countsTowardStats {
            result.played += 1
            switch match.outcome {
            case .won: result.won += 1
            case .lost: result.lost += 1
            case .tied: result.tied += 1
            }
        }
        return result
    }

    var bestScore: Int { profileStore.profile.stats.highestScore }

    var sections: [Section] {
        let calendar = Calendar.current
        var order: [String] = []
        var groups: [String: [MatchSummary]] = [:]
        for match in filtered {
            let day = calendar.startOfDay(for: match.date)
            let key = "\(day.timeIntervalSince1970)"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(match)
        }
        return order.compactMap { key in
            guard let matches = groups[key], let first = matches.first else { return nil }
            return Section(id: key, title: Self.dayTitle(for: first.date), matches: matches)
        }
    }

    private static func dayTitle(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate(
            calendar.isDate(date, equalTo: Date(), toGranularity: .year) ? "EEEEdMMMM" : "dMMMMyyyy"
        )
        return formatter.string(from: date)
    }
}
