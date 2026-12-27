import BeckifyMath
import SwiftUI

/// Phone-only review. The dashboard keeps owning the session while the sheet is up.
struct TripReviewSheet: View {
    @ObservedObject var model: DashboardModel
    let units: DriveUnitPreference
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selected: DriveTripSummary?
    @State private var confirmReset = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let trip = model.tripSummary() {
                        TripBreakdown(trip: trip, units: units)
                        saveControls
                    } else {
                        Label("A summary appears after five seconds of movement with GPS or OBD speed.",
                              systemImage: "car.fill")
                            .foregroundStyle(DriveTheme.muted)
                    }
                    if model.trip.startedAt != nil {
                        Button("Discard current trip", role: .destructive) { confirmReset = true }
                            .confirmationDialog("Reset all current trip readings?", isPresented: $confirmReset, titleVisibility: .visible) {
                                Button("Discard trip", role: .destructive) {
                                    model.resetTrip()
                                    name = ""
                                }
                            } message: {
                                Text("Your saved trips will stay in the journal.")
                            }
                    }
                } header: {
                    Text("Current trip")
                } footer: {
                    Text("Review when parked. Saving starts a new trip and resets the trip gauges. Summaries stay on this device. Drive saves no routes.")
                }
                .listRowBackground(DriveTheme.elevated)

                Section("Saved trips · \(model.journal.entries.count) of \(DriveTripJournal.limit)") {
                    if model.journal.entries.isEmpty {
                        Text("Use the same name for repeat drives to compare them automatically.")
                            .foregroundStyle(DriveTheme.muted)
                    }
                    ForEach(model.journal.entries) { trip in
                        Button { selected = trip } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(trip.title).font(.headline)
                                    Text(trip.dateLabel).font(.caption).foregroundStyle(DriveTheme.muted)
                                    Text("\(trip.distance(units)) · \(clockText(trip.elapsed))")
                                        .font(.subheadline.monospacedDigit())
                                    if let score = trip.driverScore {
                                        Text("\(Int(score.rounded())) · \(DriveSkillTier.tier(for: score).title)")
                                            .font(.subheadline)
                                            .foregroundStyle(DriveSkillTier.tier(for: score).tint)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(DriveTheme.muted)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("drive.savedTrip")
                    }
                }
                .listRowBackground(DriveTheme.elevated)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(DriveTheme.background)
            .navigationTitle("Trips")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(item: $selected) { trip in
                SavedTripDetail(trip: trip, units: units, journal: model.journal) {
                    guard model.deleteTrip(trip.id) else {
                        saveFailed = true
                        return
                    }
                    selected = nil
                }
            }
            .alert("Couldn’t update saved trips", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The current trip and saved summaries are unchanged.")
            }
        }
        .tint(DriveTheme.accent)
    }

    @ViewBuilder private var saveControls: some View {
        if model.journal.entries.count >= DriveTripJournal.limit {
            Text("The journal is full. Open a saved trip and delete it to make room.")
                .foregroundStyle(DriveTheme.warning)
        } else {
            HStack {
                TextField("Trip name (optional)", text: $name)
                    .onChange(of: name) { _, new in
                        if new.count > 60 { name = String(new.prefix(60)) }
                    }
                let names = model.journal.entries.map(\.name).filter { !$0.isEmpty }
                if !names.isEmpty {
                    Menu {
                        ForEach(Array(Set(names)).sorted(), id: \.self) { choice in
                            Button(choice) { name = choice }
                        }
                    } label: {
                        Label("Reuse a trip name", systemImage: "chevron.down.circle")
                            .labelStyle(.iconOnly)
                    }
                }
            }
            Button {
                guard let saved = model.saveTrip(name: name) else {
                    saveFailed = true
                    return
                }
                name = ""
                selected = saved
            } label: {
                Label("Save and start new trip", systemImage: "plus.circle.fill")
                    .font(.headline)
            }
            .accessibilityIdentifier("drive.saveTrip")
        }
    }
}

private struct SavedTripDetail: View {
    let trip: DriveTripSummary
    let units: DriveUnitPreference
    let journal: DriveTripJournal
    let delete: () -> Void
    @State private var referenceID: Date?
    @State private var confirmDelete = false

    init(trip: DriveTripSummary, units: DriveUnitPreference, journal: DriveTripJournal, delete: @escaping () -> Void) {
        self.trip = trip
        self.units = units
        self.journal = journal
        self.delete = delete
        _referenceID = State(initialValue: journal.previous(for: trip)?.id)
    }

    var body: some View {
        List {
            Section(trip.dateLabel) {
                TripBreakdown(trip: trip, units: units)
            }
            .listRowBackground(DriveTheme.elevated)

            if let pattern = journal.pattern(for: trip) {
                Section {
                    LabeledContent("Typical time", value: clockText(pattern.median))
                    LabeledContent("Typical time stopped", value: clockText(pattern.medianStopped))
                    LabeledContent("Shortest time", value: clockText(pattern.shortest))
                    LabeledContent("Longest time", value: clockText(pattern.longest))
                } header: {
                    Text("Repeat drives · \(pattern.count)")
                } footer: {
                    Text("Typical times are medians for saved trips with this name and complete speed data. Drive groups trips by name alone.")
                }
                .listRowBackground(DriveTheme.elevated)
            }

            Section("Compare trips") {
                if journal.entries.count > 1 {
                    Picker("Compare with", selection: $referenceID) {
                        Text("Choose a trip").tag(Date?.none)
                        ForEach(journal.entries.filter { $0.id != trip.id }) { other in
                            Text("\(other.title) · \(other.dateLabel)").tag(Optional(other.id))
                        }
                    }
                    .pickerStyle(.navigationLink)
                    if let reference = journal.entries.first(where: { $0.id == referenceID }) {
                        LabeledContent("Reference", value: "\(reference.distance(units)) · \(clockText(reference.elapsed))")
                        if let difference = trip.compared(to: reference) {
                            TripComparison(difference: difference)
                        } else {
                            Label("At least one trip has missing speed data. A time breakdown would be unreliable.",
                                  systemImage: "antenna.radiowaves.left.and.right.slash")
                                .foregroundStyle(DriveTheme.warning)
                        }
                    }
                } else {
                    Text("Save another drive under the same name to see where your time changed.")
                        .foregroundStyle(DriveTheme.muted)
                }
            }
            .listRowBackground(DriveTheme.elevated)

            Button("Delete saved trip", role: .destructive) { confirmDelete = true }
                .listRowBackground(DriveTheme.elevated)
                .confirmationDialog("Delete this saved trip?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete trip", role: .destructive, action: delete)
                }
        }
        .scrollContentBackground(.hidden)
        .background(DriveTheme.background)
        .navigationTitle(trip.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct TripBreakdown: View {
    let trip: DriveTripSummary
    let units: DriveUnitPreference

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    distance
                    Spacer()
                    duration
                }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading) {
                    distance
                    duration
                }
            }
            GeometryReader { size in
                HStack(spacing: 0) {
                    DriveTheme.accent.frame(width: size.size.width * trip.moving / trip.elapsed)
                    DriveTheme.warning.frame(width: size.size.width * trip.stopped / trip.elapsed)
                    DriveTheme.track
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            if let score = trip.driverScore {
                driverScore(score)
                Divider()
            }
            timeRow("Moving", seconds: trip.moving, color: DriveTheme.accent)
            timeRow("Stopped", seconds: trip.stopped, color: DriveTheme.warning)
            if trip.missing >= 0.001 {
                timeRow("No signal or paused", seconds: trip.missing, color: DriveTheme.muted)
            }
            Divider()
            LabeledContent("Moving average", value: speed(trip.movingKph))
            LabeledContent("Peak speed", value: speed(trip.peakKph))
            LabeledContent("Stops of 3 seconds or more", value: "\(trip.stops)")
            if trip.stops > 0 {
                LabeledContent("Longest stop", value: clockText(trip.longestStop))
            }
            Text("From first to last movement. Intervals below \(units.speed == .mph ? "1.2 mph" : "2 km/h") count as stopped and add no distance here.")
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
        }
        .font(.subheadline.monospacedDigit())
        .padding(.vertical, 6)
    }

    private func driverScore(_ score: Double) -> some View {
        let tier = DriveSkillTier.tier(for: score)
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Driver score").foregroundStyle(DriveTheme.muted)
                Text(tier.title).font(.headline).foregroundStyle(tier.tint)
            }
            Spacer()
            Text("\(Int(score.rounded()))")
                .font(.title.weight(.semibold).monospacedDigit())
                .foregroundStyle(tier.tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Driver score \(Int(score.rounded())) out of 100, \(tier.title)")
    }

    private var distance: some View {
        Text(trip.distance(units))
            .font(.system(.title, design: .rounded, weight: .bold))
            .foregroundStyle(DriveTheme.accent)
    }

    private var duration: some View {
        Text(clockText(trip.elapsed))
            .font(.title3.monospacedDigit().weight(.semibold))
            .accessibilityLabel("Elapsed time \(clockText(trip.elapsed))")
    }

    private func timeRow(_ label: String, seconds: Double, color: Color) -> some View {
        LabeledContent {
            Text(clockText(seconds))
        } label: {
            HStack {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label)
            }
        }
    }

    private func speed(_ kph: Double) -> String {
        "\(units.speed(fromKph: kph).formatted(.number.precision(.fractionLength(1)))) \(units.speed.label)"
    }
}

private struct TripComparison: View {
    let difference: DriveTripSummary.Difference

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(headline)
                .font(.title3.weight(.semibold))
            row("Stopped time", difference.stopped)
            row("Distance change", difference.distanceEffect)
            row("Moving pace", difference.paceEffect)
            Text("Distance shows how much time the extra or shorter distance would take at the reference pace. Moving pace explains the rest of the difference in motion. Times round to the nearest second.")
                .font(.caption)
                .foregroundStyle(DriveTheme.muted)
        }
        .padding(.vertical, 4)
    }

    private var headline: String {
        let seconds = difference.elapsed.rounded()
        if seconds == 0 { return "Same elapsed time" }
        return "\(clockText(abs(seconds))) \(seconds > 0 ? "longer" : "shorter")"
    }

    private func row(_ title: String, _ seconds: Double) -> some View {
        let sign = seconds.rounded() == 0 ? "" : (seconds > 0 ? "+" : "−")
        return LabeledContent(title, value: sign + clockText(abs(seconds)))
            .monospacedDigit()
    }
}

private func clockText(_ seconds: Double) -> String {
    Duration.seconds(seconds.rounded()).formatted(.time(pattern: .hourMinuteSecond))
}

private extension DriveTripSummary {
    var title: String { name.isEmpty ? "Trip" : name }
    var dateLabel: String { start.formatted(date: .abbreviated, time: .shortened) }

    func distance(_ units: DriveUnitPreference) -> String {
        let number = units.distance(fromKilometers: kilometers).formatted(.number.precision(.fractionLength(2)))
        return "\(number) \(units.distanceLabel)"
    }
}

#if DEBUG
#Preview("Trip review") {
    TripReviewSheet(
        model: DashboardFixtures.model(
            profile: .generic, book: .init(), live: false,
            trip: DashboardFixtures.trip(minutes: 22, kph: 55), tripSource: .gps
        ),
        units: DashboardFixtures.usUnits
    )
    .preferredColorScheme(.dark)
}
#endif
