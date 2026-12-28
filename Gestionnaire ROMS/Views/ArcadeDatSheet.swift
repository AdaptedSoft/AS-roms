import RomCore
import SwiftUI

extension ArcadeCore {
    var titleKey: LocalizedStringKey { dynamicKey("arcadeCore.\(rawValue)") }
}

/// DAT arcade par cœur (F-17) : import du -listxml MAME, téléchargement de MAME 2003-Plus et des DAT FBNeo depuis GitHub.
struct ArcadeDatSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var busy: Set<String> = []
    @State private var messages: [String: DatDownloadResult] = [:]
    @State private var fbneoItems: [ArcadeDatItem] = []
    @State private var fbneoLoading = true
    @State private var fbneoSelection: String?
    @State private var showImporter = false
    @State private var isImporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("arcade.title")
                .font(.title2)
                .bold()
            Text("arcade.description")
                .font(.callout)
                .foregroundStyle(.secondary)
            mameBox
            mame2003Box
            fbneoBox
            HStack {
                Text("arcade.hint")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("datGuide.close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 780, height: 640)
        .task { fbneoItems = await model.listFBNeoDats(); fbneoLoading = false }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: DatFileTypes.all, allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                isImporting = true
                Task {
                    await model.importDat(from: url)
                    isImporting = false
                }
            }
        }
    }

    // MARK: - MAME courant

    private var mameBox: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("arcade.mame.description")
                    .font(.callout)
                HStack(spacing: 12) {
                    importedLabel(model.mameRecord)
                    Spacer()
                    if isImporting {
                        ProgressView().controlSize(.small)
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("arcade.mame.import", systemImage: "square.and.arrow.down")
                    }
                    .disabled(isImporting)
                    Link("arcade.mame.progettoSnaps", destination: ArcadeCatalog.progettoSnapsDats)
                }
            }
            .padding(4)
        } label: {
            Label(ArcadeCore.mame.titleKey, systemImage: "cpu")
        }
    }

    // MARK: - MAME 2003-Plus

    private var mame2003Box: some View {
        let item = ArcadeCatalog.mame2003Plus
        return GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("arcade.mame2003.description")
                    .font(.callout)
                HStack(spacing: 12) {
                    importedLabel(model.arcadeRecord(for: item))
                    Spacer()
                    downloadButton(item)
                }
                if let message = messages[item.id] {
                    resultLabel(message)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(4)
        } label: {
            Label(ArcadeCore.mame2003Plus.titleKey, systemImage: "cpu")
        }
    }

    // MARK: - FBNeo

    private var fbneoBox: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("arcade.fbneo.description")
                    .font(.callout)
                if fbneoLoading {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("arcade.fbneo.loading")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Table(fbneoItems, selection: $fbneoSelection) {
                        TableColumn("arcade.column.dat") { item in
                            Text(item.name)
                        }
                        TableColumn("redump.column.imported") { item in
                            if let record = model.arcadeRecord(for: item) {
                                Text(record.version)
                            } else {
                                Text("redump.notImported")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .width(min: 150, ideal: 190)
                        TableColumn("redump.column.action") { item in
                            HStack {
                                downloadButton(item)
                                if let message = messages[item.id] {
                                    resultLabel(message)
                                }
                            }
                        }
                        .width(min: 220, ideal: 300)
                    }
                    .frame(minHeight: 200)
                    // Le tableau est trop étroit pour un message d'échec : il est écrit en entier dessous.
                    ForEach(fbneoItems.filter { item in if case .failed = messages[item.id] { true } else { false } }) { item in
                        if case .failed(let message) = messages[item.id] {
                            Label("\(item.name) : \(message)", systemImage: "xmark.circle")
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(4)
        } label: {
            Label(ArcadeCore.fbneo.titleKey, systemImage: "cpu")
        }
    }

    // MARK: - Éléments communs

    @ViewBuilder
    private func importedLabel(_ record: DatRecord?) -> some View {
        if let record {
            Label("arcade.imported \(record.name) \(record.version)", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        } else {
            Label("redump.notImported", systemImage: "circle.dashed")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func downloadButton(_ item: ArcadeDatItem) -> some View {
        if busy.contains(item.id) {
            ProgressView()
                .controlSize(.small)
        } else {
            Button {
                download(item)
            } label: {
                Label(model.arcadeRecord(for: item) == nil ? "redump.download" : "redump.update", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private func resultLabel(_ result: DatDownloadResult) -> some View {
        switch result {
        case .added(let record):
            Label("redump.result.added \(record.gameCount)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .updated(let old, let new):
            Label("redump.result.updated \(old.version) \(new.version)", systemImage: "arrow.up.circle.fill").foregroundStyle(.green)
        case .upToDate:
            Label("redump.result.upToDate", systemImage: "checkmark.circle").foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "xmark.circle").foregroundStyle(.red).help(message)
        }
    }

    private func download(_ item: ArcadeDatItem) {
        guard !busy.contains(item.id) else { return }
        busy.insert(item.id)
        messages[item.id] = nil
        Task {
            let result = await model.downloadArcade(item)
            messages[item.id] = result
            busy.remove(item.id)
        }
    }
}
