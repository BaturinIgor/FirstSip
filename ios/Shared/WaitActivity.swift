import ActivityKit
import Foundation

/// The wait after the tablet, on the Lock Screen and in the Dynamic Island.
/// Holds times only: no medicine name and no dose, because anyone can see a locked phone.
struct WaitAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var takenAt: Date
        var foodAt: Date
        var coffeeAt: Date

        var endsAt: Date { max(foodAt, coffeeAt) }
    }
}
