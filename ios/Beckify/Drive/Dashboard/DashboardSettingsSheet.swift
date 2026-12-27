import BeckifyMath
import SwiftUI

/// Units, appearance, and which cards show in what order. Tap Edit to drag.
struct DashboardSettingsSheet: View {
    @ObservedObject var preferences: DashboardPreferences
    let layout: DriveLayout
    let cabinAir: CabinAirService
    @ObservedObject var model: DashboardModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Speed", selection: $preferences.units.speed) {
                        ForEach(DriveSpeedUnit.allCases, id: \.self) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                    Picker("Temperature", selection: $preferences.units.temperature) {
                        ForEach(DriveTemperatureUnit.allCases, id: \.self) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                    Picker("Power", selection: $preferences.units.power) {
                        ForEach(DrivePowerUnit.allCases, id: \.self) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                    Picker("Torque", selection: $preferences.units.torque) {
                        ForEach(DriveTorqueUnit.allCases, id: \.self) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                    Button("Use Region Settings") {
                        preferences.useSystemUnits()
                    }
                } header: {
                    Text("Units")
                } footer: {
                    Text("Distance, altitude, and pressure follow the speed unit.")
                }

                Section {
                    LabeledContent("Electricity, per kWh") { priceField($preferences.electricityPrice) }
                    LabeledContent(preferences.units.speed == .mph ? "Fuel, per gallon" : "Fuel, per liter") {
                        priceField($preferences.fuelPrice)
                    }
                } header: {
                    Text("Trip cost")
                } footer: {
                    Text("Enter what you pay to see what each route costs. Charging losses and tolls are not included.")
                }

                Section("Appearance") {
                    Picker("Appearance", selection: $preferences.appearance) {
                        ForEach(DriveAppearance.allCases) { appearance in
                            Text(appearance.title).tag(appearance)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if !NavVoiceLibrary.packs.isEmpty {
                    Section {
                        Picker("Navigation voice", selection: $preferences.navigationVoice) {
                            ForEach(NavVoiceLibrary.packs, id: \.pack.id) { voice in
                                Text(voice.pack.name).tag(voice.pack.id)
                            }
                            Text("System").tag(NavVoiceLibrary.systemID)
                        }
                        if preferences.navigationVoice != NavVoiceLibrary.systemID {
                            Picker("Small talk", selection: $preferences.coDriver) {
                                Text("Off").tag(CoDriver.Chattiness.off)
                                Text("Some").tag(CoDriver.Chattiness.some)
                                Text("Plenty").tag(CoDriver.Chattiness.plenty)
                            }
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("A recorded voice reads directions in English, and can chat about the trip in between. Directions always come first. Street names show on the screen. The system voice reads anything not recorded.")
                            // An app can't download a voice, only say where to.
                            if SystemGuidanceVoice.shared.best == nil, Locale.preferredLanguages.first?.hasPrefix("en") == true {
                                Text("For a better system voice, download an Enhanced or Premium English voice, such as Evan or Nathan: in iOS Settings, open Accessibility, then Read & Speak (Spoken Content before iOS 26), then Voices. Beckify uses it automatically.")
                            }
                        }
                    }
                }

                Section {
                    NavigationLink("Cabin Air") {
                        CabinAirSettingsView(air: cabinAir, units: preferences.units)
                    }
                }

                ForEach(DashboardSection.sections(for: layout), id: \.self) { section in
                    Section(section.title) {
                        ForEach(preferences.layout.cards(in: section, for: layout, includeHidden: true), id: \.self) { card in
                            Toggle(card.title, isOn: visibility(of: card))
                        }
                        .onMove { offsets, destination in
                            preferences.layout.move(in: section, for: layout, from: offsets, to: destination)
                        }
                    }
                }

                Section {
                    Text(model.learnedSummary ?? "Nothing learned for this car yet")
                        .foregroundStyle(DriveTheme.muted)
                    Button("Forget What Drive Learned", role: .destructive) { model.forgetLearnedEconomy() }
                        .disabled(model.learned.isEmpty)
                } header: {
                    Text("Route estimates")
                } footer: {
                    Text("With an adapter, Drive compares what each car uses with its published figure and tunes route estimates to match. It keeps running totals on this iPhone, not places or trips. Figures you typed are never changed.")
                }

                Section {
                    Button("Reset Card Layout", role: .destructive) {
                        preferences.layout.reset()
                    }
                } footer: {
                    Text("Tap Edit to drag cards within a section. Hidden cards keep their place.")
                }
            }
            .tint(DriveTheme.accent)
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func visibility(of card: DashboardCardID) -> Binding<Bool> {
        Binding(
            get: { !preferences.layout.isHidden(card) },
            set: { preferences.layout.setHidden(card, !$0) }
        )
    }

    private func priceField(_ text: Binding<String>) -> some View {
        TextField("Not set", text: text)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
    }
}
