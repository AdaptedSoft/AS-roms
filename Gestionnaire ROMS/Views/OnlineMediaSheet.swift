import RomCore
import SwiftUI

/// Images en ligne (F-03, F-11) : types voulus, périmètre, sources contactées, progression et bilan.
struct OnlineMediaSheet: View {
    let projectID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("onlineMediaKinds") private var kindsRaw = "screenshot,cover"
    @AppStorage("onlineMediaIncludedOnly") private var includedOnly = true

    private var project: Project? { model.project(projectID) }
    private var session: OnlineMediaSession? { model.onlineMediaSession(for: projectID) }
    private var kinds: [MediaKind] { kindsRaw.split(separator: ",").compactMap { MediaKind(rawValue: String($0)) } }
    private var system: String? { project.flatMap { model.libretroSystem(for: $0) } }
    private var screenScraperReady: Bool { ScreenScraperAccount.credentials != nil }
    private var entriesCount: (included: Int, total: Int) {
        guard let selection = model.selectionSession(for: projectID), let result = selection.result else { return (0, 0) }
        let known = selection.entries.filter { !$0.isUnknown }
        let included = Set(result.decisions.filter(\.included).map(\.name))
        return (known.filter { included.contains($0.name) }.count, known.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("onlineMedia.title")
                .font(.title2)
                .bold()
            Text("onlineMedia.description")
                .font(.callout)
                .foregroundStyle(.secondary)
            GroupBox("onlineMedia.sources") {
                VStack(alignment: .leading, spacing: 6) {
                    if let system {
                        Label("onlineMedia.libretro \(system)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("onlineMedia.libretro.noDat", systemImage: "xmark.circle").foregroundStyle(.orange)
                    }
                    if screenScraperReady {
                        Label("onlineMedia.screenscraper.ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("onlineMedia.screenscraper.missing", systemImage: "minus.circle").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            GroupBox("onlineMedia.kinds") {
                HStack(spacing: 16) {
                    ForEach([MediaKind.screenshot, .cover, .titleScreen], id: \.self) { kind in
                        Toggle(isOn: Binding(
                            get: { kinds.contains(kind) },
                            set: { on in
                                var current = kinds.filter { $0 != kind }
                                if on { current.append(kind) }
                                kindsRaw = current.map(\.rawValue).joined(separator: ",")
                            }
                        )) {
                            Label(kind.titleKey, systemImage: kind.symbolName)
                        }
                    }
                    Spacer()
                }
                .toggleStyle(.checkbox)
                .padding(4)
                if screenScraperReady {
                    Text("onlineMedia.kinds.screenscraperHint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            GroupBox("onlineMedia.scope") {
                Picker("onlineMedia.scope", selection: $includedOnly) {
                    Text("onlineMedia.scope.included \(entriesCount.included)").tag(true)
                    Text("onlineMedia.scope.all \(entriesCount.total)").tag(false)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .padding(4)
            }
            progressSection
            Spacer()
            HStack {
                Text("onlineMedia.hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if session?.isRunning == true {
                    Button("analysis.cancel", role: .cancel) { model.cancelOnlineMedia(for: projectID) }
                } else {
                    Button("datGuide.close") { dismiss() }
                    Button("onlineMedia.start") {
                        model.startOnlineMedia(for: projectID, kinds: kinds, includedOnly: includedOnly)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(system == nil || kinds.isEmpty || entriesCount.total == 0)
                }
            }
        }
        .padding(20)
        .frame(width: 620, height: 560)
    }

    @ViewBuilder
    private var progressSection: some View {
        if let session, session.isRunning {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(session.progress.done), total: Double(max(1, session.progress.total)))
                Text("onlineMedia.progress \(session.progress.done) \(session.progress.total) \(session.progress.currentGame)")
                    .font(.callout)
                    .truncationMode(.middle)
                    .lineLimit(1)
                summaryLine(session.progress)
            }
        } else if let result = session?.lastResult {
            VStack(alignment: .leading, spacing: 6) {
                if result.interrupted {
                    Label("onlineMedia.interrupted", systemImage: "wifi.slash").foregroundStyle(.orange)
                } else {
                    Label("onlineMedia.done", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
                summaryLine(result)
                if let error = result.lastError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }

    private func summaryLine(_ state: OnlineMediaProgress) -> some View {
        HStack(spacing: 14) {
            Label("onlineMedia.count.downloaded \(state.downloaded)", systemImage: "arrow.down.circle")
            Label("onlineMedia.count.cached \(state.cached)", systemImage: "internaldrive")
            Label("onlineMedia.count.notFound \(state.notFound)", systemImage: "questionmark.circle")
            if state.failed > 0 { Label("onlineMedia.count.failed \(state.failed)", systemImage: "xmark.circle").foregroundStyle(.red) }
            if state.metadataFetched > 0 { Label("onlineMedia.count.metadata \(state.metadataFetched)", systemImage: "text.book.closed") }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
