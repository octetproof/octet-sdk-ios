import Foundation
import Combine

/// Sample preferences, persisted in `UserDefaults`.
@MainActor
final class AppSettings: ObservableObject {
    /// Applied at `Octet.start`; flipping it shows a "needs restart" hint.
    @Published var uploadsEnabled: Bool {
        didSet { UserDefaults.standard.set(uploadsEnabled, forKey: "uploadsEnabled") }
    }

    /// `AdvancedConfig.acceptPlausibleContainment`, set at `Octet.start`. On in the
    /// sample (the SDK default is off); changing it restarts the SDK. Mirrors Android.
    @Published var answerAreaAtPlausible: Bool {
        didSet { UserDefaults.standard.set(answerAreaAtPlausible, forKey: "answerAreaAtPlausible") }
    }

    init() {
        uploadsEnabled = UserDefaults.standard.object(forKey: "uploadsEnabled") as? Bool ?? true
        answerAreaAtPlausible = UserDefaults.standard.object(forKey: "answerAreaAtPlausible") as? Bool ?? true
    }

    /// The Generate screen's region type and parameters, kept across restarts.
    /// Coordinates are not part of the encoding (see `RegionChoice`).
    func loadRegion() -> RegionChoice {
        guard let data = UserDefaults.standard.data(forKey: "regionChoice"),
              let choice = try? JSONDecoder().decode(RegionChoice.self, from: data),
              RegionKind.offered.contains(choice.kind)
        else { return RegionChoice() }
        return choice
    }

    func saveRegion(_ choice: RegionChoice) {
        if let data = try? JSONEncoder().encode(choice) {
            UserDefaults.standard.set(data, forKey: "regionChoice")
        }
    }
}
