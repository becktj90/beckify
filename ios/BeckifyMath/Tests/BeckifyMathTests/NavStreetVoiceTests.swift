import XCTest
@testable import BeckifyMath

final class NavStreetVoiceTests: XCTestCase {
    private func voice(_ name: String, _ tier: NavSystemVoice.Tier, male: Bool = true, language: String = "en-US", unusual: Bool = false) -> NavSystemVoice {
        NavSystemVoice(id: name, name: name, language: language, tier: tier, isMale: male, isNoveltyOrPersonal: unusual)
    }

    func testABetterTierWinsWhateverTheVoice() {
        let picked = NavSystemVoice.best(of: [voice("Evan", .enhanced), voice("Zoe", .premium, male: false), voice("Fred", .standard)])
        XCTAssertEqual(picked?.name, "Zoe")
    }

    func testWithinATierALowerVoiceSitsNextToRay() {
        XCTAssertEqual(NavSystemVoice.best(of: [voice("Ava", .enhanced, male: false), voice("Zed", .enhanced)])?.name, "Zed")
        XCTAssertEqual(NavSystemVoice.best(of: [voice("Tom", .enhanced), voice("Evan", .enhanced), voice("Aaron", .enhanced)])?.name, "Evan")
    }

    func testTheOrderVoicesAreListedInDoesNotMatter() {
        let all = [voice("Tom", .enhanced), voice("Zed", .enhanced), voice("Abe", .enhanced), voice("Ava", .enhanced, male: false)]
        XCTAssertEqual(NavSystemVoice.best(of: all), NavSystemVoice.best(of: all.reversed()))
    }

    func testNothingBetterInstalledKeepsTheSystemsOwnChoice() {
        XCTAssertNil(NavSystemVoice.best(of: [voice("Samantha", .standard, male: false), voice("Reed", .standard)]))
        XCTAssertNil(NavSystemVoice.best(of: []))
    }

    func testNoveltyPersonalAndOtherLanguagesAreNeverPicked() {
        XCTAssertNil(NavSystemVoice.best(of: [
            voice("Zarvox", .premium, unusual: true), voice("Jamie", .premium, language: "en-GB"), voice("Jorge", .enhanced, language: "es-ES"),
        ]))
    }

    func testAbbreviationsAreSpokenAsWords() {
        for (written, spoken) in [
            "S Patrick Dr": "South Patrick Drive",
            "N Alafaya Trl": "North Alafaya Trail",
            "Semoran Blvd": "Semoran Boulevard",
            "San Jose Blvd W": "San Jose Boulevard West",
            "St Johns St": "Saint Johns Street",
            "St Cloud Ave NE": "Saint Cloud Avenue Northeast",
            "St. Augustine Rd": "Saint Augustine Road",
            "Pineda Cswy": "Pineda Causeway",
            "SR-520 E": "State Road 520 East",
            "US-1": "U.S. 1",
            "I-95 N toward Jacksonville": "I-95 North toward Jacksonville",
            "Dr Martin Luther King Jr Blvd": "Doctor Martin Luther King Junior Boulevard",
            "Avenue E": "Avenue E",
            "E St": "E Street",
            "42nd St N": "42nd Street North",
            "Turn left onto S Patrick Dr": "Turn left onto South Patrick Drive",
            "Main St, then keep right": "Main Street, then keep right",
            "Turn right onto Avenue E": "Turn right onto Avenue E",
            "Turn right onto Ave E toward Main St": "Turn right onto Avenue E toward Main Street",
            "Turn left onto E St": "Turn left onto E Street",
            "Turn left onto 42nd St N": "Turn left onto 42nd Street North",
        ] {
            XCTAssertEqual(SpokenRoad.text(written), spoken, written)
        }
    }
}
