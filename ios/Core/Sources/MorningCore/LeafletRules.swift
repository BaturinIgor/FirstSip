import Foundation

/// What each country's official text says about taking a levothyroxine tablet.
///
/// The texts disagree, so there is no shared default: a rule a source does not state stays nil,
/// and the app says so instead of borrowing a number from another country.
/// Checked against the sources on 2026-12-24. Change a number only together with its source.
public enum LeafletCountry: String, CaseIterable, Codable, Sendable {
    case de, us, gb, ca, au, fr, es, nl
}

public struct LeafletRules: Equatable, Sendable {
    /// What to do about a tablet that was forgotten.
    public enum Missed: Equatable, Sendable {
        /// Carry on with the next one at the usual time, never double.
        case continueAsUsual
        /// Take it when you remember, unless the next one is nearly due. Never two at once.
        case takeWhenRemembered
        /// The source we read says nothing.
        case notStated
    }

    /// Biotin can distort thyroid blood tests.
    public enum Biotin: Equatable, Sendable {
        case stopBefore(days: Int)
        case tellTheLab
    }

    public let country: LeafletCountry
    /// Shortest wait before breakfast, in minutes.
    public let foodMinutes: Int
    /// The longer end when the source gives a range.
    public let foodMinutesUpper: Int?
    /// Shortest wait before coffee. Nil: not mentioned, so coffee follows breakfast.
    public let coffeeMinutes: Int?
    public let coffeeMinutesUpper: Int?
    /// Wait after the tablet before calcium or iron. Nil: the source gives no number.
    public let mineralsAfterMinutes: Int?
    /// Wait after calcium or iron before the tablet. Nil: the source gives no number.
    public let mineralsBeforeMinutes: Int?
    /// Wait after the tablet before colestyramine or colestipol. Nil: not in the text we read.
    public let resinAfterMinutes: Int?
    /// Weeks after a dose change when the text says TSH is checked. Nil: the text gives no such number.
    public let recheckWeeks: ClosedRange<Int>?
    public let missed: Missed
    public let biotin: Biotin
    public let sources: [URL]

    public static func of(_ country: LeafletCountry) -> LeafletRules {
        switch country {
        case .de:
            // "morgens nüchtern mindestens eine halbe Stunde vor dem Frühstück";
            // coffee "eine halbe bis eine Stunde"; calcium, iron, aluminium: tablet "mindestens zwei Stunden vor diesen";
            // Missed: "holen Sie die versäumte Dosis nicht nach, sondern verbleiben Sie im festgelegten Rhythmus".
            // The second source is a Gebrauchsinformation on the public leaflet service of Rote Liste (Stand 09/2026), read 2026-12-24.
            // colestyramine, colestipol: "erst 4 bis 5 Stunden nach" the tablet. No interval for TSH checks after a dose change.
            return LeafletRules(
                country: .de, foodMinutes: 30, foodMinutesUpper: nil, coffeeMinutes: 30, coffeeMinutesUpper: 60,
                mineralsAfterMinutes: 120, mineralsBeforeMinutes: nil, resinAfterMinutes: 240, recheckWeeks: nil, missed: .continueAsUsual, biotin: .tellTheLab,
                sources: urls("https://www.fachinfo.de/pdf/003011",
                              "https://www.patienteninfo-service.de/gi/15902/pdf3"))
        case .us:
            // "on an empty stomach, one-half to one hour before breakfast";
            // "at least 4 hours before or after drugs known to interfere"; biotin: stop "at least 2 days prior";
            // "monitor serum TSH levels after an interval of 6 to 8 weeks after any change in dose".
            return LeafletRules(
                country: .us, foodMinutes: 30, foodMinutesUpper: 60, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: 240, mineralsBeforeMinutes: 240, resinAfterMinutes: 240, recheckWeeks: 6...8, missed: .notStated, biotin: .stopBefore(days: 2),
                sources: urls("https://www.accessdata.fda.gov/drugsatfda_docs/label/2026/021342s028lbl.pdf"))
        case .gb:
            // NHS: 30 to 60 minutes before food, tea or coffee. SmPC: "an interval of several hours", no number.
            return LeafletRules(
                country: .gb, foodMinutes: 30, foodMinutesUpper: 60, coffeeMinutes: 30, coffeeMinutesUpper: 60,
                mineralsAfterMinutes: nil, mineralsBeforeMinutes: nil, resinAfterMinutes: nil, recheckWeeks: nil, missed: .takeWhenRemembered, biotin: .tellTheLab,
                sources: urls("https://www.nhs.uk/medicines/levothyroxine/",
                              "https://www.medicines.org.uk/emc/product/12322/smpc"))
        case .ca:
            // Health Canada product monograph, Patient Medication Information (revised 12 Nov 2024):
            // "on an empty stomach; 30 minutes to one hour before breakfast";
            // "at least 4 hours before or after you take medications that can impact the absorption";
            // "Take the missed dose as soon as you remember it." "Do not take a double dose";
            // biotin: "stop taking biotin at least 2 days before you have a thyroid function test". Coffee is not mentioned.
            return LeafletRules(
                country: .ca, foodMinutes: 30, foodMinutesUpper: 60, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: 240, mineralsBeforeMinutes: 240, resinAfterMinutes: 240, recheckWeeks: nil, missed: .takeWhenRemembered, biotin: .stopBefore(days: 2),
                sources: urls("https://pdf.hres.ca/dpd_pm/00077698.PDF"))
        case .au:
            // Consumer Medicine Information (revised January 2025): "first thing in the morning on an empty stomach,
            // at least 30 minutes and preferably 60 minutes" before food. Calcium, iron, antacids and cholestyramine are
            // listed as interfering, with no interval in the consumer text. Coffee is not mentioned.
            return LeafletRules(
                country: .au, foodMinutes: 30, foodMinutesUpper: 60, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: nil, mineralsBeforeMinutes: nil, resinAfterMinutes: nil, recheckWeeks: nil, missed: .takeWhenRemembered, biotin: .tellTheLab,
                sources: urls("https://www.nps.org.au/medicine-finder/eutroxsig-tablets"))

        case .fr:
            // Notice (ANSM, mise à jour 04/03/2024): "de préférence, le matin à jeun une demi-heure avant le petit-déjeuner";
            // iron, calcium, antacids, resins: "à distance ... (plus de 2 heures si possible)". Coffee is not mentioned.
            // Missed: only "Si plusieurs doses ont été omises, contactez votre médecin."
            return LeafletRules(
                country: .fr, foodMinutes: 30, foodMinutesUpper: nil, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: 120, mineralsBeforeMinutes: 120, resinAfterMinutes: 120, recheckWeeks: nil, missed: .notStated, biotin: .tellTheLab,
                sources: urls("https://base-donnees-publique.medicaments.gouv.fr/medicament/64067524/extrait"))
        case .es:
            // Prospecto (AEMPS CIMA, revisión 07/2024): "con el estómago vacío por la mañana (al menos media hora antes del desayuno)";
            // "al menos 2 horas antes de estos medicamentos" (antacids, aluminium, iron, calcium);
            // "4-5 horas antes" (colestiramina, colestipol); "No tome una doble dosis ... tome la dosis normal al día siguiente."
            return LeafletRules(
                country: .es, foodMinutes: 30, foodMinutesUpper: nil, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: 120, mineralsBeforeMinutes: nil, resinAfterMinutes: 240, recheckWeeks: nil, missed: .continueAsUsual, biotin: .tellTheLab,
                sources: urls("https://cima.aemps.es/cima/dochtml/p/64011/Prospecto.html"))
        case .nl:
            // Bijsluiter (CBG, goedgekeurd oktober 2025): "één keer per dag innemen, een half uur voor het ontbijt";
            // "minstens 2 uur voor deze medicijnen" (antacids, aluminium, iron, calcium); "4 – 5 uur voor" (cholestyramine, cholestipol);
            // "Neem geen dubbele dosis ... Neem de volgende dosis bij het volgende ontbijt."
            return LeafletRules(
                country: .nl, foodMinutes: 30, foodMinutesUpper: nil, coffeeMinutes: nil, coffeeMinutesUpper: nil,
                mineralsAfterMinutes: 120, mineralsBeforeMinutes: nil, resinAfterMinutes: 240, recheckWeeks: nil, missed: .continueAsUsual, biotin: .tellTheLab,
                sources: urls("https://www.geneesmiddeleninformatiebank.nl/bijsluiters/h135805.pdf"))
        }
    }

    // (ca, au, fr, es and nl were read on 2026-12-24.)
    private static func urls(_ s: String...) -> [URL] { s.compactMap(URL.init(string:)) }
}

/// The waits the user follows: the leaflet's, or what their own doctor or pharmacist told them.
public struct Waits: Equatable, Codable, Sendable {
    public var food: Int
    public var coffee: Int
    /// Nil until the user enters a number, where the leaflet gives none.
    public var minerals: Int?

    public init(food: Int, coffee: Int, minerals: Int?) {
        self.food = food
        self.coffee = coffee
        self.minerals = minerals
    }

    public init(rules: LeafletRules) {
        self.init(food: rules.foodMinutes, coffee: rules.coffeeMinutes ?? rules.foodMinutes, minerals: rules.mineralsAfterMinutes)
    }

    /// True when any wait is shorter than the leaflet says, so the app can point it out.
    public func isShorter(than rules: LeafletRules) -> Bool {
        if food < rules.foodMinutes { return true }
        if coffee < rules.coffeeMinutes ?? rules.foodMinutes { return true }
        if let r = rules.mineralsAfterMinutes, let m = minerals, m < r { return true }
        return false
    }
}
