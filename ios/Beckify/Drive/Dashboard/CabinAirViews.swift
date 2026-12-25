import BeckifyMath
import SwiftUI

/// The current suggestion at the top of Drive. Ignoring it is enough: it goes
/// away on its own.
struct CabinAirBanner: View {
    @ObservedObject var air: CabinAirService

    var body: some View {
        if let advice = air.advice {
            Label(advice.text, systemImage: "wind")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DriveTheme.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(DriveTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DriveTheme.warning, lineWidth: 1))
        }
        if air.filter.status(now: Date()) == .due {
            Label("Cabin filter is likely due for a change.", systemImage: "aqi.medium")
                .font(.footnote)
                .foregroundStyle(DriveTheme.muted)
        }
    }
}

struct CabinAirSettingsView: View {
    @ObservedObject var air: CabinAirService
    let units: DriveUnitPreference

    var body: some View {
        List {
            Section {
                Toggle("Air suggestions", isOn: $air.settings.enabled)
                if air.settings.enabled {
                    Toggle("Speak suggestions", isOn: $air.settings.voiceEnabled)
                }
            } footer: {
                Text("Suggestions only. Beckify can't change your car's climate settings or see whether recirculation is on. It has no carbon monoxide sensor and can't warn about it.")
            }

            if air.settings.enabled {
                Section {
                    stepper("AQI above", $air.settings.aqiLimit, 50...300, 10) { "\(Int($0))" }
                    stepper("PM2.5 above", $air.settings.pm25Limit, 10...150, 5) { "\(Int($0)) µg/m³" }
                    Toggle("Smoke", isOn: $air.settings.smokeEnabled)
                    Toggle("Tunnels on your route", isOn: $air.settings.tunnelEnabled)
                    Toggle("Slow traffic", isOn: $air.settings.trafficEnabled)
                    if air.settings.trafficEnabled {
                        stepper("Slower than", $air.settings.trafficSpeedKph, 8...40, 4) {
                            "\(Int(units.speed(fromKph: $0).rounded())) \(units.speed.label)"
                        }
                        stepper("For at least", $air.settings.trafficMinutes, 2...15, 1) { "\(Int($0)) min" }
                    }
                } header: {
                    Text("Suggest recirculating")
                } footer: {
                    Text("Tunnels are found only when your route's directions name them. Traffic is judged from your speed, not from measured exhaust.")
                }

                Section {
                    stepper("Fresh air after", $air.settings.freshAirMinutes, 10...60, 5) { "\(Int($0)) min" }
                    stepper("Repeat no sooner than", $air.settings.repeatMinutes, 5...60, 5) { "\(Int($0)) min" }
                } header: {
                    Text("Timing")
                } footer: {
                    Text("Carbon dioxide builds up in a closed cabin. The timer starts when Beckify suggests recirculating, so it is an estimate.")
                }

                Section {
                    Toggle("Pollen", isOn: $air.settings.pollenEnabled)
                    if air.settings.pollenEnabled {
                        stepper("Grass", $air.settings.grassPollenLimit, 5...200, 5) { "\(Int($0)) grains/m³" }
                        stepper("Trees", $air.settings.treePollenLimit, 10...500, 10) { "\(Int($0)) grains/m³" }
                        stepper("Ragweed", $air.settings.weedPollenLimit, 10...500, 10) { "\(Int($0)) grains/m³" }
                    }
                } footer: {
                    Text("Pollen data covers Europe only, in season.")
                }
            }

            filterSection

            Section {
                Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                Link("Copernicus Atmosphere Monitoring Service", destination: URL(string: "https://atmosphere.copernicus.eu/")!)
            } header: {
                Text("Data")
            } footer: {
                Text("Outdoor air is a model estimate for your area, not a measurement at the car. Beckify sends your location, rounded to about 1 km, to Open-Meteo. In the US, when air is poor, it also asks the National Weather Service about smoke alerts there.")
            }
        }
        .tint(DriveTheme.accent)
        .navigationTitle("Cabin Air")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Filter

    private var filterSection: some View {
        Section {
            if let installed = air.filter.installedAt {
                LabeledContent("Filter", value: statusText)
                DatePicker("Changed on", selection: Binding(
                    get: { installed },
                    set: { date in update { $0.installedAt = date } }
                ), in: ...Date(), displayedComponents: .date)
                LabeledContent("Driven since") {
                    TextField("0", value: Binding(
                        get: { (air.filter.miles * distanceFactor).rounded() },
                        set: { entered in
                            // Keep the wear already counted when only the total is corrected.
                            update {
                                let miles = max(0, entered / distanceFactor)
                                $0.weightedMiles = max(miles, $0.weightedMiles + miles - $0.miles)
                                $0.miles = miles
                            }
                        }
                    ), format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    Text(units.distanceLabel)
                }
                stepper("Change every", Binding(
                    get: { air.filter.ratedMiles }, set: { value in update { $0.ratedMiles = value } }
                ), 5_000...40_000, 2_500) { "\(Int(($0 * distanceFactor).rounded()).formatted()) \(units.distanceLabel)" }
                Button("Filter Changed Today") {
                    air.setFilter(CabinFilterLog(installedAt: Date(), ratedMiles: air.filter.ratedMiles, ratedMonths: air.filter.ratedMonths))
                }
            } else {
                Button("Track Cabin Filter") {
                    update { $0.installedAt = Date() }
                }
            }
        } header: {
            Text("Cabin filter")
        } footer: {
            Text("Distance driven in poor air counts for more, so this is an estimate. The default is the Bolt manual's 22,500 miles or 24 months. Follow your own car's manual.")
        }
    }

    private var distanceFactor: Double {
        units.distanceLabel == "mi" ? 1 : DriveUnitPreference.kmPerMile
    }

    private var statusText: String {
        let percent = Int(((air.filter.used(now: Date()) ?? 0) * 100).rounded())
        switch air.filter.status(now: Date()) {
        case .notSet: return "Not set"
        case .fine: return "About \(percent)% used"
        case .soon: return "Change soon, about \(percent)% used"
        case .due: return "Likely due"
        }
    }

    private func update(_ change: (inout CabinFilterLog) -> Void) {
        var filter = air.filter
        change(&filter)
        air.setFilter(filter)
    }

    private func stepper(
        _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double, _ text: @escaping (Double) -> String
    ) -> some View {
        Stepper(value: value, in: range, step: step) {
            LabeledContent(title, value: text(value.wrappedValue))
        }
    }
}
