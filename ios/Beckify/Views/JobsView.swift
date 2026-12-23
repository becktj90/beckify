import SwiftUI
import UniformTypeIdentifiers
import BeckifyMath

struct JobsView: View {
    @EnvironmentObject private var jobs: JobStore
    @Environment(\.browseFieldHome) private var browseFieldHome
    @State private var document = SavedJobsDocument(data: Data())
    @State private var presentsExporter = false
    @State private var presentsImporter = false
    @State private var transferMessage: String?
    @State private var presentsTransferAlert = false

    @State private var query = ""
    @State private var path = NavigationPath()
    @State private var pendingDeletion: [SavedJob] = []

    private var matches: [SavedJob] {
        let search = WorkspaceSearch(query)
        return jobs.jobs.filter { $0.matches(search) }.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        NavigationStack(path: $path) {
            let results = matches
            Group {
                if jobs.jobs.isEmpty {
                    ContentUnavailableView {
                        Label("No saved jobs", systemImage: "note.text")
                    } description: {
                        Text("Save a result from a tool or import a Beckify archive. You can reopen inputs and compare results here.")
                    } actions: {
                        Button("Browse Field") {
                            browseFieldHome()
                        }
                        .accessibilityIdentifier("browseFieldFromJobsButton")
                        Button("Import notes") { presentsImporter = true }
                    }
                } else {
                    List {
                        ForEach(results) { job in SavedJobRow(job: job) }
                            .onDelete { offsets in pendingDeletion = offsets.map { results[$0] } }
                    }
                    .scrollContentBackground(.hidden)
                    .overlay {
                        if results.isEmpty { ContentUnavailableView.search(text: query) }
                    }
                    .searchable(text: $query, prompt: "Search jobs, tools, inputs and results")
                }
            }
            .navigationTitle("Jobs")
            .navigationDestination(for: UUID.self) { id in
                if let job = jobs.jobs.first(where: { $0.id == id }) { JobDetailView(job: job) }
            }
            .navigationDestination(for: ToolID.self) { id in
                CalculatorHostView(toolID: id).onAppear { RecentToolsStore.shared.record(id) }
            }
            .confirmationDialog("Delete selected jobs?", isPresented: Binding(
                get: { !pendingDeletion.isEmpty }, set: { if !$0 { pendingDeletion = [] } }
            ), titleVisibility: .visible, presenting: pendingDeletion) { selection in
                Button("Delete", role: .destructive) { for job in selection { jobs.delete(job) } }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsToolbarButton()
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Export saved notes…", systemImage: "square.and.arrow.up", action: export)
                            .disabled(jobs.jobs.isEmpty)
                        Button("Import saved notes…", systemImage: "square.and.arrow.down") {
                            presentsImporter = true
                        }
                    } label: {
                        Label("Transfer notes", systemImage: "arrow.left.arrow.right")
                    }
                    .accessibilityLabel("Import or export saved notes")
                }
                if !jobs.jobs.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        EditButton()
                    }
                }
            }
            .background(Theme.ambientBackground.ignoresSafeArea())
            .fileExporter(
                isPresented: $presentsExporter,
                document: document,
                contentType: .json,
                defaultFilename: "beckify-saved-jobs"
            ) { result in
                if case .failure(let error) = result, !isCancellation(error) {
                    presentTransferMessage("Could not export saved notes: \(error.localizedDescription)")
                }
            }
            .fileImporter(
                isPresented: $presentsImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false,
                onCompletion: importArchive
            )
            .alert("Saved notes", isPresented: $presentsTransferAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(transferMessage ?? "")
            }
        }
        .environment(\.openRelatedTool) { path.append($0) }
    }

    private func export() {
        do {
            document = SavedJobsDocument(data: try jobs.archiveData())
            presentsExporter = true
        } catch {
            presentTransferMessage("Could not prepare saved notes for export: \(error.localizedDescription)")
        }
    }

    private func importArchive(_ result: Result<[URL], Error>) {
        let url: URL
        do {
            guard let selectedURL = try result.get().first else { return }
            url = selectedURL
        } catch {
            guard !isCancellation(error) else { return }
            presentTransferMessage("Could not import saved notes: \(error.localizedDescription)")
            return
        }

        let importTask = Task.detached(priority: .userInitiated) { () throws -> SavedJobsArchive in
            let canAccess = url.startAccessingSecurityScopedResource()
            defer {
                if canAccess { url.stopAccessingSecurityScopedResource() }
            }
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size <= SavedJobsArchive.maximumFileSize else {
                throw SavedJobsArchiveError.fileTooLarge
            }
            let data = try Data(contentsOf: url)
            return try SavedJobsArchive.decode(data)
        }

        Task { @MainActor in
            do {
                let archive = try await importTask.value
                let imported = try jobs.importArchive(archive)
                presentTransferMessage(imported == 0
                    ? "No new notes were imported. Notes with IDs already on this device were left unchanged."
                    : "Imported \(imported) saved \(imported == 1 ? "note" : "notes"). Existing notes were left unchanged.")
            } catch {
                guard !isCancellation(error) else { return }
                presentTransferMessage("Could not import saved notes: \(error.localizedDescription)")
            }
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        return (error as? CocoaError)?.code == .userCancelled
    }

    private func presentTransferMessage(_ message: String) {
        transferMessage = message
        presentsTransferAlert = true
    }


}

private struct SavedJobsDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw SavedJobsArchiveError.invalidJob("The selected file does not contain readable data.")
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct SavedJobRow: View {
    let job: SavedJob

    private var area: ToolHomeArea { ToolboxCatalog.area(of: job.toolID) }

    var body: some View {
        NavigationLink(value: job.id) {
            HStack(spacing: 12) {
                IconWell(toolID: job.toolID, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(job.name).font(.headline)
                    HomeAreaBadge(area: area)
                }
                Text(L(ToolboxCatalog.tool(job.toolID).title))
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                Text(job.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                }
            }
        }
        .accessibilityLabel("Saved note \(job.name), \(ToolboxCatalog.tool(job.toolID).title), \(area.title)")
    }
}

struct JobDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openRelatedTool) private var openTool
    @State private var confirmDelete = false
    @State private var comparison: SavedJob?
    @State private var confirmReport = false
    @State private var makingReport = false
    @State private var report: URL?
    @State private var reportError: String?
    private var alternatives: [SavedJob] {
        jobs.jobs.filter { $0.toolID == job.toolID && $0.id != job.id }.sorted { $0.updatedAt > $1.updatedAt }
    }
    let job: SavedJob
    @EnvironmentObject private var jobs: JobStore

    private var area: ToolHomeArea { ToolboxCatalog.area(of: job.toolID) }

    var body: some View {
        List {
            Section("Tool") {
                HStack {
                    Text(L(ToolboxCatalog.tool(job.toolID).title))
                    Spacer()
                    HomeAreaBadge(area: area)
                }
            }
            Section {
                Button {
                    ToolInputStore.restore(from: job)
                    openTool(job.toolID)
                } label: {
                    Label(
                        "Open in \(ToolboxCatalog.tool(job.toolID).title)",
                        systemImage: "wrench.and.screwdriver"
                    )
                }
                .accessibilityIdentifier("openInToolButton")
                .accessibilityHint("Restores saved inputs into the tool when they still match. Opens the tool even if some fields cannot be restored.")
            }
            if !alternatives.isEmpty {
                Section {
                    Menu {
                        ForEach(alternatives) { other in
                            Button("\(other.name) · \(other.updatedAt.formatted(date: .abbreviated, time: .shortened))") {
                                comparison = other
                            }
                        }
                    } label: {
                        Label("Compare with another job", systemImage: "rectangle.split.2x1")
                    }
                    .accessibilityIdentifier("compareJobs")
                }
            }
            if let calculationBasis = job.calculationBasis {
                Section("Code & method") {
                    Text(calculationBasis)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section {
                if let report {
                    ShareLink(item: report) { Label("Share PDF report", systemImage: "square.and.arrow.up") }
                } else {
                    Button { confirmReport = true } label: {
                        Label(makingReport ? "Making PDF…" : "Create PDF report", systemImage: "doc.richtext")
                    }
                    .disabled(makingReport)
                    .accessibilityIdentifier("createReport")
                    .confirmationDialog("Send this job to api.beckify.com?", isPresented: $confirmReport, titleVisibility: .visible) {
                        Button("Send and create PDF") { makeReport() }
                    } message: {
                        Text("The job name, inputs, results and notes are sent to typeset the PDF.")
                    }
                }
                if let reportError {
                    Text(reportError).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Inputs") {
                ForEach(job.inputs.keys.sorted(), id: \.self) { key in
                    LabeledContent(key, value: job.inputs[key] ?? "")
                }
            }
            Section("Results") {
                ForEach(job.outputs.keys.sorted(), id: \.self) { key in
                    LabeledContent(key, value: job.outputs[key] ?? "")
                }
            }
            if !job.notes.isEmpty {
                Section("Notes") { Text(job.notes) }
            }
            Section {
                Button("Delete job", role: .destructive) { confirmDelete = true }
                    .confirmationDialog("Delete this saved job?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete job", role: .destructive) {
                            dismiss()
                            jobs.delete(job)
                        }
                    }
            }
        }
        .sheet(item: $comparison) { other in JobComparison(first: job, second: other) }
        .navigationTitle(job.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                CopyResultButton(text: copyBlob, compact: true, accessibilityName: "Copy saved note")
            }
        }
    }

    private func makeReport() {
        makingReport = true
        reportError = nil
        Task {
            do { report = try await JobReportClient.pdf(for: job) }
            catch { reportError = L("Couldn't make the PDF. Check your connection and try again.") }
            makingReport = false
        }
    }

    private var copyBlob: String {
        var lines = [
            job.name,
            ToolboxCatalog.tool(job.toolID).title,
            area.title,
        ]
        if let calculationBasis = job.calculationBasis {
            lines.append("Code & method: \(calculationBasis)")
        }
        if !job.inputs.isEmpty {
            lines.append("Inputs")
            for key in job.inputs.keys.sorted() {
                lines.append("\(key): \(job.inputs[key] ?? "")")
            }
        }
        if !job.outputs.isEmpty {
            lines.append("Results")
            for key in job.outputs.keys.sorted() {
                lines.append("\(key): \(job.outputs[key] ?? "")")
            }
        }
        if !job.notes.isEmpty {
            lines.append("Notes: \(job.notes)")
        }
        return lines.joined(separator: "\n")
    }
}

/// Posts one saved job for LaTeX typesetting, only after the user confirms.
private enum JobReportClient {
    private struct Row: Encodable { let label: String; let value: String }
    private struct Body: Encodable {
        let tool, name, basis, notes, date: String
        let inputs, outputs: [Row]
    }

    static func pdf(for job: SavedJob) async throws -> URL {
        func rows(_ values: [String: String]) -> [Row] {
            values.keys.sorted().map { Row(label: $0, value: values[$0] ?? "") }
        }
        var request = URLRequest(url: URL(string: "https://api.beckify.com/api/report/pdf")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(
            tool: ToolboxCatalog.tool(job.toolID).title,
            name: job.name,
            basis: job.calculationBasis ?? "",
            notes: job.notes,
            date: job.updatedAt.formatted(date: .abbreviated, time: .shortened),
            inputs: rows(job.inputs),
            outputs: rows(job.outputs)
        ))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.starts(with: Data("%PDF".utf8)) else {
            throw URLError(.badServerResponse)
        }
        let safe = job.name.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safe.isEmpty ? "Beckify job" : String(safe.prefix(60))) report.pdf")
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// Compare saved strings verbatim. Units, qualifiers and code basis matter.
private struct JobComparison: View {
    let first: SavedJob
    let second: SavedJob
    @Environment(\.dismiss) private var dismiss
    @State private var changesOnly = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    record("A", first)
                    record("B", second)
                    Toggle("Changes only", isOn: $changesOnly)
                }
                if first.calculationBasis != second.calculationBasis {
                    Section("Different calculation methods") {
                        Label("Check the calculation basis before comparing results.", systemImage: "exclamationmark.triangle")
                        pair(first.calculationBasis, second.calculationBasis)
                    }
                }
                if changesOnly && first.outputs == second.outputs && first.inputs == second.inputs {
                    Text("All saved inputs and results match.")
                }
                fields("Results", first.outputs, second.outputs)
                fields("Inputs", first.inputs, second.inputs)
            }
            .navigationTitle("Compare jobs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func record(_ letter: String, _ job: SavedJob) -> some View {
        HStack {
            Text(letter).bold().foregroundStyle(Theme.accent)
            VStack(alignment: .leading) {
                Text(job.name).font(.headline)
                Text(job.updatedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func fields(_ title: LocalizedStringKey, _ a: [String: String], _ b: [String: String]) -> some View {
        let keys = Set(a.keys).union(b.keys).sorted().filter { !changesOnly || a[$0] != b[$0] }
        if !keys.isEmpty {
            Section(title) {
                ForEach(keys, id: \.self) { key in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(key).font(.subheadline.bold())
                        pair(a[key], b[key])
                    }
                }
            }
        }
    }

    private func pair(_ a: String?, _ b: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("A", value: a ?? L("Not recorded"))
            LabeledContent("B", value: b ?? L("Not recorded"))
        }
        .monospacedDigit()
        .textSelection(.enabled)
    }
}
