import XCTest
@testable import BeckifyMath

/// Run the production matcher against the catalog extracted from the app.
final class ToolSearchKeywordTests: XCTestCase {
    /// Keyword → the tool id it must surface. Every keyword in the listing doc needs an entry here.
    static let expectedTool: [String: String] = [
        // Keywords line
        "voltage drop": "voltageDrop",
        "conduit fill": "conduitFill",
        "ampacity": "wireAmpacity",
        "wire size": "wireAmpacity",
        "nec": "necCircuit",
        "hazloc": "hazardousLocations",
        "transformer": "transformer",
        "breaker": "panelDirectory",
        "load calc": "loadWorksheet",
        // "Search tools… (try …)" list
        "switchgear": "switchgearLogicLab",
        "room & rig": "setupCheck",
        "setup check": "setupCheck",
        "egc": "equipmentGround",
        "250.122": "equipmentGround",
        "equipment ground": "equipmentGround",
        "pink noise": "setupCheck",
        "soow": "flexibleCable",
        "type w": "flexibleCable",
        "400.5": "flexibleCable",
        "ebike": "eBikeTorqueRPM",
        "sprocket": "eBikeSprocket",
        "range": "eBikeRange",
        "18650": "eBikePackDesigner",
        "conductor cost": "conductorCost",
        "conductor length": "conductorLength",
        "milliohm": "conductorLength",
        "shorted parallel": "conductorLength",
        "conduit": "conduitFill",
        "tap": "tapChanger",
        "thd": "harmonicsTHD",
        "ups": "upsSizing",
        "nameplate": "motorNameplate",
        "ocr": "motorNameplateOCR",
        "heater": "heaterDesign",
        "solar": "solarDesign",
        "pv": "solarDesign",
        "op amp": "analogWorkbench",
        "lm317": "linearRegulator",
        "snr": "noiseSNR",
        "adc": "adcDac",
        "pid": "controlSystems",
        "bode": "controlSystems",
        "mpc": "controlStrategies",
        "adrc": "controlStrategies",
        "receptacle": "receptacleSelector",
        "outlets per circuit": "receptacleCircuit",
        "5-20r": "receptacleCircuit",
        "motor": "motorFLA",
        "phasor": "phasorImpedance",
        "fiber": "fiberLink",
        "led": "ledRC",
        "wifi": "wifiStatus",
        "captive": "wifiStatus",
        "cellular": "cellularStatus",
        "lte": "cellularStatus",
        "5g": "cellularStatus",
        "statistics": "statistics",
        "correlation": "statistics",
        "distribution": "statistics",
    ]

    /// Store-only discovery words that name the audience, not a tool. Allowed to return nothing in-app.
    static let storeOnlyKeywords: Set<String> = ["electrician"]

    /// Common field terms from #489 and the listing's "search still finds …" aliases.
    static let sanityTerms: [String: String] = [
        "ampacity": "wireAmpacity",
        "voltage drop": "voltageDrop",
        "conduit fill": "conduitFill",
        "wifi": "wifiStatus",
        "wi-fi": "wifiStatus",
        "cellular": "cellularStatus",
        "milliohm": "conductorLength",
        "conductor length": "conductorLength",
        "nameplate": "motorNameplateOCR",
        "panel directory": "panelDirectory",
        "noise meter": "noiseMeter",
        "spanish translator": "spanishTranslator",
        "crew talk": "spanishTranslator",
        "rigscope": "setupCheck",
    ]

    private func search(_ query: String, in tools: [RepoSourceFixtures.CatalogTool]) -> [String] {
        let search = WorkspaceSearch(query)
        return tools.compactMap { tool in
            search.score(title: tool.title, details: tool.searchBlob).map { (tool.id, $0) }
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    func testRankingAndNormalization() throws {
        let tools = try RepoSourceFixtures.catalog().listed
        XCTAssertEqual(search(" DROP  voltage ", in: tools).first, "voltageDrop")
        XCTAssertEqual(search("three phase power", in: tools).first, "threePhasePower")
        XCTAssertEqual(search("power", in: tools).first, "power")
        XCTAssertNotNil(WorkspaceSearch("CAIDA tension").score(title: "Caída de tensión", details: ""))
        XCTAssertNil(WorkspaceSearch("voltage bananas").score(title: "Voltage Drop", details: "wire"))
        XCTAssertEqual(search("   ", in: tools), tools.map(\.id))
    }

    /// Keywords line (comma-separated, under `**Keywords`) and the quoted "Search tools… (try …)" list.
    private func listingKeywords() throws -> [String] {
        let doc = try RepoSourceFixtures.appStoreDoc()
        var keywords: [String] = []
        let keywordLine = RepoSourceFixtures.matches(#"\*\*Keywords[^\n]*\n([^\n]+)"#, in: doc).first?[1] ?? ""
        XCTAssertFalse(keywordLine.isEmpty, "APP_STORE.md lost its Keywords line")
        XCTAssertLessThanOrEqual(keywordLine.count, 100, "App Store keywords are capped at 100 characters")
        keywords += keywordLine.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        let tryList = RepoSourceFixtures.matches(#"(?m)^Search tools… \(try (.*?)\)\."#, in: doc).first?[1] ?? ""
        XCTAssertFalse(tryList.isEmpty, "APP_STORE.md lost its “Search tools… (try …)” list")
        keywords += RepoSourceFixtures.matches(#"“([^”]+)”"#, in: tryList).map { $0[1] }
        return keywords.map { $0.lowercased() }.filter { !$0.isEmpty }
    }

    func testEveryListingKeywordFindsItsShippedTool() throws {
        let tools = try RepoSourceFixtures.catalog().listed
        let keywords = try listingKeywords()
        XCTAssertGreaterThan(keywords.count, 50, "keyword parse broke")
        for keyword in keywords where !Self.storeOnlyKeywords.contains(keyword) {
            guard let expected = Self.expectedTool[keyword] else {
                XCTFail("listing keyword “\(keyword)” has no expected tool — add it to expectedTool or fix the doc")
                continue
            }
            let hits = search(keyword, in: tools)
            XCTAssertTrue(hits.contains(expected), "search “\(keyword)” should find \(expected); got \(hits)")
        }
    }

    func testExpectedTableHasNoStaleKeywords() throws {
        let keywords = Set(try listingKeywords())
        let stale = Set(Self.expectedTool.keys).subtracting(keywords).sorted()
        XCTAssertTrue(stale.isEmpty, "expectedTool lists keywords the doc no longer advertises: \(stale)")
        XCTAssertTrue(Self.storeOnlyKeywords.isSubset(of: keywords), "storeOnlyKeywords must still be in the doc")
    }

    func testCommonFieldTermsResolveToTheRightTool() throws {
        let tools = try RepoSourceFixtures.catalog().listed
        for (term, expected) in Self.sanityTerms.sorted(by: { $0.key < $1.key }) {
            let hits = search(term, in: tools)
            XCTAssertTrue(hits.contains(expected), "search “\(term)” should find \(expected); got \(hits)")
            // Case and surrounding spaces do not matter, same as the app.
            XCTAssertEqual(search("  \(term.uppercased()) ", in: tools), hits)
        }
    }

    func testSearchNeverSurfacesHiddenRetiredOrWebsiteOnlyTools() throws {
        let catalog = try RepoSourceFixtures.catalog()
        let listedIDs = Set(catalog.listed.map(\.id))
        XCTAssertTrue(listedIDs.isDisjoint(with: catalog.hidden.map(\.id)), "hidden deep-link tools are not searchable")
        XCTAssertFalse(listedIDs.contains("breathFlute"), "retired tool must not be searchable")
        // Website-only studios have no in-app result.
        for term in ["lqr", "kalman"] {
            XCTAssertTrue(search(term, in: catalog.listed).isEmpty, "“\(term)” is website-only; got \(search(term, in: catalog.listed))")
        }
        XCTAssertEqual(search("", in: catalog.listed).count, catalog.listed.count, "empty query lists every tool")
    }
}
