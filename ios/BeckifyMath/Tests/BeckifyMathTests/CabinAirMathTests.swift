import XCTest
@testable import BeckifyMath

final class CabinAirMathTests: XCTestCase {
    private typealias Kind = CabinAirSuggestion.Kind
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func air(_ aqi: Double, pm25: Double = 5, pm10: Double = 20, dominant: AirPollutant = .ozone, pollen: [PollenKind: Double] = [:]) -> OutdoorAir {
        OutdoorAir(aqi: aqi, dominant: dominant, pm25: pm25, pm10: pm10, pollen: pollen, fetchedAt: start)
    }

    /// Runs one update a second, as the app does, and lists what was said.
    private func drive(
        minutes: Double, settings: CabinAirSettings = CabinAirSettings(), advisor: inout CabinAirAdvisor, from: Double = 0,
        _ make: (_ minute: Double) -> CabinAirInput
    ) -> [(minute: Int, kind: CabinAirSuggestion.Kind)] {
        var said: [(Int, CabinAirSuggestion.Kind)] = []
        for second in 0..<Int(minutes * 60) {
            let minute = from + Double(second) / 60
            var input = make(minute)
            input.now = start.addingTimeInterval(minute * 60)
            if let new = advisor.update(input, settings: settings, calendar: calendar) { said.append((Int(minute), new.kind)) }
        }
        return said
    }

    private func said(minutes: Double, settings: CabinAirSettings = CabinAirSettings(), _ make: (Double) -> CabinAirInput) -> [(minute: Int, kind: CabinAirSuggestion.Kind)] {
        var advisor = CabinAirAdvisor()
        return drive(minutes: minutes, settings: settings, advisor: &advisor, make)
    }

    // MARK: Triggers

    func testCleanAirSaysNothing() {
        XCTAssertTrue(said(minutes: 120) { _ in CabinAirInput(now: self.start, outdoor: self.air(42), speedKph: 90) }.isEmpty)
    }

    func testPoorAirThenClearGivesOneOfEach() {
        let result = said(minutes: 90) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(minute < 10 ? 120 : 60), speedKph: 90)
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir, .freshAir])
        XCTAssertEqual(result.map(\.minute), [0, 25])
    }

    func testHoveringAroundTheLimitDoesNotFlap() {
        let result = said(minutes: 24) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(Int(minute) % 2 == 0 ? 104 : 97), speedKph: 90)
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir])
    }

    func testExactlyAtTheLimitIsNotAbove() {
        XCTAssertTrue(said(minutes: 5) { _ in CabinAirInput(now: self.start, outdoor: self.air(100), speedKph: 90) }.isEmpty)
    }

    func testFineParticlesTriggerOnTheirOwn() {
        XCTAssertEqual(said(minutes: 5) { _ in CabinAirInput(now: self.start, outdoor: self.air(90, pm25: 40), speedKph: 90) }.map(\.kind), [.outdoorAir])
    }

    func testAirThatNeverClearsStillGetsABriefFreshAirSuggestion() {
        let result = said(minutes: 120) { _ in CabinAirInput(now: self.start, outdoor: self.air(140), speedKph: 90) }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir, .longRecirculation, .longRecirculation])
        XCTAssertEqual(result.map(\.minute), [0, 50, 100])
    }

    func testSustainedSlowTrafficTriggersOnce() {
        let result = said(minutes: 24) { minute in
            // Free flow, then stop-and-go averaging about 9 km/h.
            let creeping = Int(minute * 60) % 30 < 15 ? 18.0 : 0
            return CabinAirInput(now: self.start, outdoor: self.air(40), speedKph: minute < 5 ? 80 : creeping)
        }
        XCTAssertEqual(result.map(\.kind), [.traffic])
        XCTAssertGreaterThanOrEqual(result[0].minute, 9)
    }

    func testARedLightIsNotTraffic() {
        XCTAssertTrue(said(minutes: 12) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(40), speedKph: (5..<7).contains(minute) ? 0 : 60)
        }.isEmpty)
    }

    func testParkedCarIsNotTraffic() {
        XCTAssertTrue(said(minutes: 40) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(40), speedKph: minute < 5 ? 60 : 0)
        }.isEmpty)
    }

    func testTunnelIsAnnouncedOnceBeforeEntry() {
        let result = said(minutes: 10) { minute in
            let meters = 5_000 - minute * 1_500
            return CabinAirInput(now: self.start, outdoor: self.air(40), speedKph: 90, tunnelAheadMeters: meters < -2_000 ? nil : max(0, meters))
        }
        XCTAssertEqual(result.map(\.kind), [.tunnel])
        XCTAssertEqual(result[0].minute, 2)
    }

    /// Between two tunnels the engine reports the distance to the next
    /// one, not nil. The tunnel condition must clear in between, or the
    /// recirculation advice (and the fresh-air reminder it suppresses)
    /// sticks for the whole rest of the route.
    func testTunnelClearsBetweenTunnels() {
        var settings = CabinAirSettings()
        settings.freshAirMinutes = 3
        var advisor = CabinAirAdvisor()
        let result = drive(minutes: 8, settings: settings, advisor: &advisor) { minute in
            CabinAirInput(
                now: self.start, outdoor: self.air(40), speedKph: 90,
                tunnelAheadMeters: minute < 1 ? 500 : (minute < 2 ? 0 : 20_000)
            )
        }
        XCTAssertEqual(result.map(\.kind), [.tunnel, .freshAir])
        XCTAssertFalse(advisor.active.contains(.tunnel))
    }

    /// With no outdoor reading at all, the fresh-air timer must not claim
    /// the air outside is fine. Unknown is not the same as clear.
    func testFreshAirIsNotClaimedWhenOutdoorAirIsUnknown() {
        var settings = CabinAirSettings()
        settings.freshAirMinutes = 10
        let result = said(minutes: 30, settings: settings) { minute in
            CabinAirInput(
                now: self.start, outdoor: nil, speedKph: 90,
                tunnelAheadMeters: minute < 1 ? 300 : (minute < 2 ? 0 : nil)
            )
        }
        XCTAssertEqual(result.map(\.kind), [.tunnel])
    }

    /// Creeping at 5 km/h for a quarter of an hour is still the same
    /// drive: the advisor must not reset as if the car had parked, which
    /// used to clear the traffic advice after ten minutes.
    func testCreepingInTrafficKeepsTheDriveAlive() {
        var advisor = CabinAirAdvisor()
        let result = drive(minutes: 20, advisor: &advisor) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(40), speedKph: minute < 1 ? 60 : 5)
        }
        XCTAssertEqual(result.map(\.kind), [.traffic])
        XCTAssertTrue(advisor.isDriving)
        XCTAssertTrue(advisor.active.contains(.traffic))
    }

    /// AQI 120, then congestion, then a tunnel: the advice does not change, so
    /// it is given once, followed by one fresh-air suggestion.
    func testOverlappingReasonsAreSaidOnce() {
        let result = said(minutes: 60) { minute in
            CabinAirInput(
                now: self.start, outdoor: self.air(minute < 20 ? 120 : 50),
                speedKph: (5..<15).contains(minute) ? 8 : 80,
                tunnelAheadMeters: (16..<18).contains(minute) ? 300 : nil
            )
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir, .freshAir])
    }

    func testSmokeIsSaidEvenAfterAnotherReason() {
        let result = said(minutes: 15) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(120), speedKph: 80, smokeAlert: minute >= 5)
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir, .smoke])
    }

    func testSmokeSignature() {
        XCTAssertTrue(air(170, pm25: 90, pm10: 100, dominant: .pm25).looksLikeSmoke)
        XCTAssertFalse(air(170, pm25: 60, pm10: 200, dominant: .pm10).looksLikeSmoke, "dust")
        XCTAssertFalse(air(170, dominant: .ozone).looksLikeSmoke)
    }

    func testNothingBeforeSettingOff() {
        XCTAssertTrue(said(minutes: 30) { _ in CabinAirInput(now: self.start, outdoor: self.air(180), speedKph: 0) }.isEmpty)
    }

    func testParkingEndsTheRecirculationEstimate() {
        let result = said(minutes: 60) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(minute < 8 ? 120 : 40), speedKph: minute < 10 || minute > 40 ? 60 : 0)
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir], "a new drive starts without a fresh-air reminder")
    }

    func testPollenOncePerDay() {
        let result = said(minutes: 60) { _ in CabinAirInput(now: self.start, outdoor: self.air(30, pollen: [.ragweed: 80]), speedKph: 60) }
        XCTAssertEqual(result.map(\.kind), [.pollen])
    }

    func testSwitchedOffSaysNothing() {
        var settings = CabinAirSettings()
        settings.enabled = false
        XCTAssertTrue(said(minutes: 60, settings: settings) { _ in CabinAirInput(now: self.start, outdoor: self.air(250), speedKph: 60) }.isEmpty)
    }

    func testLimitsAreConfigurable() {
        var settings = CabinAirSettings()
        settings.aqiLimit = 150
        settings.freshAirMinutes = 10
        let result = said(minutes: 30, settings: settings) { minute in
            CabinAirInput(now: self.start, outdoor: self.air(minute < 2 ? 140 : (minute < 5 ? 160 : 50)), speedKph: 60)
        }
        XCTAssertEqual(result.map(\.minute), [2, 12])
    }

    // MARK: Sensors that do not exist yet

    func testCabinSensorReplacesTheTimer() {
        let result = said(minutes: 12) { minute in
            let now = self.start.addingTimeInterval(minute * 60)
            return CabinAirInput(
                now: now, outdoor: self.air(minute < 3 ? 120 : 40), speedKph: 60,
                cabin: CabinAirState(co2PPM: CabinAirReading(minute < 8 ? 900 : 1_700, source: .sensor, at: now))
            )
        }
        XCTAssertEqual(result.map(\.kind), [.outdoorAir, .freshAir])
        XCTAssertEqual(result[1].minute, 8)
    }

    func testFogRiskNeedsCabinHumidity() {
        func run(_ humidity: Double?) -> [Kind] {
            said(minutes: 2) { minute in
                let now = self.start.addingTimeInterval(minute * 60)
                return CabinAirInput(now: now, speedKph: 60, outsideC: 5, cabin: CabinAirState(
                    humidityPercent: humidity.map { CabinAirReading($0, source: .sensor, at: now) },
                    temperatureC: CabinAirReading(20, source: .sensor, at: now)
                ))
            }.map(\.kind)
        }
        XCTAssertEqual(run(60), [.fogRisk])
        XCTAssertEqual(run(20), [])
        XCTAssertEqual(run(nil), [])
        XCTAssertEqual(CabinAirState.dewPointC(temperatureC: 20, humidityPercent: 50)!, 9.3, accuracy: 0.1)
    }

    func testHotCabinIsForReturningToTheCar() {
        func run(speed: Double) -> [CabinAirSuggestion] {
            var advisor = CabinAirAdvisor()
            return (0..<120).compactMap { second in
                let now = start.addingTimeInterval(Double(second))
                return advisor.update(CabinAirInput(
                    now: now, speedKph: speed, outsideC: 30,
                    cabin: CabinAirState(temperatureC: CabinAirReading(48, source: .sensor, at: now)), temperatureUnit: .fahrenheit
                ), settings: CabinAirSettings(), calendar: calendar)
            }
        }
        XCTAssertEqual(run(speed: 0).map(\.text), ["Cabin is 118 °F. Consider venting it first."])
        XCTAssertTrue(run(speed: 60).isEmpty)
    }

    // MARK: Wording

    func testWordingNeverClaimsControlOrCarbonMonoxide() {
        let input = CabinAirInput(now: start, outdoor: air(120), tunnelAheadMeters: 500)
        for kind in Kind.allCases {
            let text = CabinAirAdvisor.suggestion(kind, input: input, settings: CabinAirSettings()).text
            XCTAssertLessThanOrEqual(text.count, 70, text)
            for banned in ["carbon monoxide", "CO ", "safe", "turned on", "switched to", "activated"] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(banned), text)
            }
        }
        XCTAssertFalse(OutdoorAir.requestURL(latitude: 1, longitude: 1)!.absoluteString.contains("carbon"))
    }

    func testAdviceStaysOnTheTileWhileTheReasonHolds() {
        var advisor = CabinAirAdvisor()
        let input = CabinAirInput(now: start, outdoor: air(120), speedKph: 60)
        _ = drive(minutes: 10, advisor: &advisor) { _ in input }
        XCTAssertNil(advisor.latest)
        XCTAssertEqual(advisor.advice(for: input, settings: CabinAirSettings())?.action, "RECIRC")
    }

    // MARK: Tile

    private func tile(_ glance: CabinAirGlance?) -> DriveCarPlayTile? {
        let input = DriveCarPlayTileInputs(layout: .ev, speedKph: 60, speedSource: "GPS", cabinAir: glance)
        return DriveCarPlayTiles.makePhoneFirst(input, units: DriveUnitPreference.systemDefault(measurementSystem: "us"))
            .first { $0.kind == .cabinAir }
    }

    func testTileShowsTheBandOrTheAction() {
        XCTAssertNil(tile(nil))
        XCTAssertNil(tile(CabinAirGlance(outdoor: nil, advice: nil)))
        let clean = tile(CabinAirGlance(outdoor: air(42), advice: nil))
        XCTAssertEqual(clean?.value, "42")
        XCTAssertEqual(clean?.note, "Good")
        XCTAssertEqual(clean?.isEstimate, true)
        let input = CabinAirInput(now: start, outdoor: air(120))
        let advice = CabinAirAdvisor.suggestion(.outdoorAir, input: input, settings: CabinAirSettings())
        let poor = tile(CabinAirGlance(outdoor: air(120), advice: advice))
        XCTAssertEqual(poor?.value, "RECIRC?", "a suggestion, not a status")
        XCTAssertEqual(poor?.note, "AQI 120")
        XCTAssertEqual(poor?.spoken, "AQI 120 outside. Consider recirculating.")
        XCTAssertEqual(poor?.tone, .caution)
        XCTAssertNotNil(tile(CabinAirGlance(outdoor: nil, advice: advice)), "a tunnel needs no air data")
    }

    // MARK: Data

    func testDecodesARealChicagoReply() throws {
        let json = #"{"latitude":41.90001,"longitude":-87.6,"current":{"time":1798239600,"interval":3600,"us_aqi_pm2_5":50,"us_aqi_pm10":10,"us_aqi_ozone":25,"us_aqi_nitrogen_dioxide":16,"pm2_5":14.2,"pm10":17.5,"ozone":32.0,"alder_pollen":null,"birch_pollen":null,"grass_pollen":null,"ragweed_pollen":null}}"#
        let air = try XCTUnwrap(OutdoorAir.decode(Data(json.utf8), latitude: 41.8812, longitude: -87.6298, fetchedAt: start))
        XCTAssertEqual(air.aqi, 50)
        XCTAssertEqual(air.dominant, .pm25)
        XCTAssertTrue(air.pollen.isEmpty, "no pollen data in the US must not read as zero pollen")
        XCTAssertEqual(air.latitude, 41.88)
        XCTAssertFalse(air.needsRefresh(now: start.addingTimeInterval(60), latitude: 41.8812, longitude: -87.6298))
        XCTAssertTrue(air.needsRefresh(now: start.addingTimeInterval(1_800), latitude: 41.8812, longitude: -87.6298))
        XCTAssertNil(OutdoorAir.decode(Data("{}".utf8), latitude: 0, longitude: 0, fetchedAt: start))
        let saved = try JSONDecoder().decode(OutdoorAir.self, from: JSONEncoder().encode(air))
        XCTAssertEqual(saved, air)
    }

    func testRequestsRoundTheLocation() {
        let air = OutdoorAir.requestURL(latitude: 41.881234, longitude: -87.629876)!.absoluteString
        XCTAssertTrue(air.contains("latitude=41.88&longitude=-87.63"))
        XCTAssertTrue(SmokeAlerts.requestURL(latitude: 41.881234, longitude: -87.629876)!.absoluteString.hasSuffix("point=41.88,-87.63"))
        XCTAssertNil(SmokeAlerts.requestURL(latitude: 48.86, longitude: 2.35), "Paris is not sent to a US service")
        XCTAssertNil(SmokeAlerts.requestURL(latitude: .nan, longitude: 0))
    }

    func testOnlyAlertsAboutSmokeCount() {
        func reply(_ event: String, _ text: String) -> Data {
            Data(#"{"features":[{"properties":{"event":"\#(event)","headline":null,"description":"\#(text)"}}]}"#.utf8)
        }
        XCTAssertEqual(SmokeAlerts.mentionsSmoke(reply("Air Quality Alert", "Wildfire smoke today")), true)
        XCTAssertEqual(SmokeAlerts.mentionsSmoke(reply("Dense Smoke Advisory", "Low visibility")), true)
        XCTAssertEqual(SmokeAlerts.mentionsSmoke(reply("Air Quality Alert", "High ozone")), false)
        XCTAssertEqual(SmokeAlerts.mentionsSmoke(reply("Red Flag Warning", "smoke possible")), false)
        XCTAssertNil(SmokeAlerts.mentionsSmoke(Data("<html>".utf8)))
    }

    func testSettingsKeepSavedValuesWhenFieldsAreMissing() throws {
        let settings = try JSONDecoder().decode(CabinAirSettings.self, from: Data(#"{"aqiLimit":80}"#.utf8))
        XCTAssertEqual(settings.aqiLimit, 80)
        XCTAssertEqual(settings.freshAirMinutes, 25)
        XCTAssertFalse(settings.voiceEnabled)
    }

    func testTunnelComesFromTheRouteText() {
        let points = (0...100).map { NavCoordinate(latitude: 40, longitude: -74 + Double($0) * 0.001) }
        let total = NavGeometry.cumulativeLengths(of: points).last!
        let plan = NavRoutePlan(points: points, steps: [
            NavRouteStep(instructions: "Head east", distanceMeters: 3_000),
            NavRouteStep(instructions: "Take the Lincoln Tunnel", distanceMeters: 2_000),
            NavRouteStep(instructions: "Arrive", distanceMeters: total - 5_000),
        ], expectedTravelTime: 600)
        var engine = NavigationEngine(route: plan)
        XCTAssertEqual(engine.tunnelAheadMeters!, 3_000, accuracy: 1)
        for index in 0...40 { _ = engine.update(coordinate: points[index]) }
        XCTAssertEqual(engine.tunnelAheadMeters, 0)
        for index in 41...70 { _ = engine.update(coordinate: points[index]) }
        XCTAssertNil(engine.tunnelAheadMeters)
        XCTAssertFalse(NavigationEngine.namesTunnel("Turn left onto Tunnel Rd"))
        XCTAssertTrue(NavigationEngine.namesTunnel("Continúe por el Túnel de la Línea"))
    }

    // MARK: Filter

    func testFilterCountsDirtyMilesMore() {
        var filter = CabinFilterLog(installedAt: start, miles: 1_000)
        filter.add(miles: 100, aqi: 40)
        filter.add(miles: 100, aqi: 150)
        filter.add(miles: 100, aqi: nil)
        XCTAssertEqual(filter.miles, 1_300)
        XCTAssertEqual(filter.weightedMiles, 1_500)
        XCTAssertEqual(filter.status(now: start), .fine)
        filter.add(miles: 7_000, aqi: 150)
        XCTAssertEqual(filter.status(now: start), .due)
    }

    func testFilterAgesWithoutDrivingAndNeedsAnInstallDate() {
        let filter = CabinFilterLog(installedAt: start)
        XCTAssertEqual(filter.status(now: start.addingTimeInterval(22 * 30.44 * 86_400)), .soon)
        XCTAssertEqual(filter.status(now: start.addingTimeInterval(25 * 30.44 * 86_400)), .due)
        var unset = CabinFilterLog()
        unset.add(miles: 500, aqi: 200)
        XCTAssertEqual(unset.miles, 0)
        XCTAssertEqual(unset.status(now: start), .notSet)
    }
}
