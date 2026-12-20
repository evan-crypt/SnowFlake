//
//  Worse.swift
//  flake
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct WorseView: View {
    @ObservedObject var qf = PosterFuncs.shared
    @State private var importing = false
    @State private var busy = false
    @State private var applyactive: applydone? = nil
    @State private var toast: String?
    @State private var pendingDelete: imported?
    @State private var confirmClear = false

    var body: some View {
        Form {
            Section {
                header
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                Button {
                    Haptics.tap()
                    importing = true
                } label: {
                    Label("Import Wallpapers", systemImage: "square.and.arrow.down")
                }
                Button {
                    Haptics.thud()
                    apply()
                } label: {
                    Label("Apply to PosterBoard", systemImage: "checkmark.seal")
                }
                .disabled(qf.imports.isEmpty)
            } footer: {
                Text("Imports .tendies or .zip files. You can also open them from Files or Safari with SnowFlake.")
            }
            .rowStyle()

            Section {
                if qf.imports.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "snowflake")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(Theme.accent2)
                        Text("No wallpapers yet")
                            .font(.headline)
                        Text("Import a file, grab one from Explore, or make your own in Maker.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                } else {
                    ForEach(qf.imports) { item in
                        ImportRow(item: item)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    pendingDelete = item
                                }
                            }
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    pendingDelete = item
                                }
                            }
                    }
                }
            } header: {
                HStack {
                    Text("Imported")
                    Spacer()
                    if !qf.imports.isEmpty {
                        Button("Clear All") { confirmClear = true }
                            .font(.footnote.weight(.semibold))
                            .textCase(nil)
                    }
                }
            }
            .rowStyle()
        }
        .onAppear { qf.refresh() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.tendies, .zip],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): runImport(urls)
            case .failure(let error): Haptics.fail(); toast = error.localizedDescription
            }
        }
        .overlay {
            if busy {
                ProgressView("Importing")
                    .padding(22)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .alert(item: $applyactive) { alert in
            switch alert {
            case .success:
                return Alert(
                    title: Text("Applied"),
                    message: Text("An app will open next. Close it from the app switcher instead of swiping home."),
                    dismissButton: .default(Text("Open PosterBoard"), action: openPosterBoard)
                )
            case .error:
                return Alert(
                    title: Text("Couldn't Apply"),
                    message: Text("Something went wrong while applying. Check the logs in Settings."),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
        .confirmationDialog("Delete \(pendingDelete?.names ?? "")?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let item = pendingDelete {
                    Haptics.warn()
                    Task { await Thumbs.shared.forget(item.url) }
                    withAnimation { qf.deleteimported(item) }
                }
                pendingDelete = nil
            }
        }
        .confirmationDialog("Remove all imported wallpapers?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Remove All", role: .destructive) {
                Haptics.warn()
                withAnimation { for item in qf.imports { qf.deleteimported(item) } }
            }
        } message: {
            Text("This only clears SnowFlake's list. Wallpapers already applied stay on your device.")
        }
        .toast($toast)
        .navigationTitle("SnowFlake")
        .snowBackground()
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(qf.imports.count) ready")
                    .font(Theme.display(30))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
                Text("Version \(AppInfo.version)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
    }

    private func runImport(_ urls: [URL]) {
        busy = true
        Task {
            let results = await qf.importAsync(urls)
            let total = results.reduce(0) { $0 + $1.1 }
            let failed = results.filter { $0.1 == 0 }.map { $0.0.deletingPathExtension().lastPathComponent }
            busy = false
            failed.isEmpty ? Haptics.ok() : (total == 0 ? Haptics.fail() : Haptics.warn())
            if failed.isEmpty {
                toast = total == 1 ? "Imported 1 wallpaper" : "Imported \(total) wallpapers"
            } else if total == 0 {
                toast = "No wallpaper found in \(failed.joined(separator: ", ")). See logs."
            } else {
                toast = "Imported \(total). Skipped \(failed.joined(separator: ", "))."
            }
        }
    }

    private func apply() {
        let ok = qf.checkimports()
        ok ? Haptics.ok() : Haptics.fail()
        applyactive = ok ? .success : .error
    }

    private func openPosterBoard() {
        if let cls = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
           let workspace = cls.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject {
            _ = workspace.perform(NSSelectorFromString("openApplicationWithBundleID:"), with: "com.apple.PosterBoard")
        }
    }
}

private struct ImportRow: View {
    let item: imported
    @State private var thumb: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.surfaceHigh)
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 38, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.stroke))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.names)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .task(id: item.url) {
            thumb = await Thumbs.shared.image(for: item.url)
        }
    }

    private var subtitle: String {
        let n = item.count
        let posters = n == 1 ? "1 poster" : "\(n) posters"
        return item.isMercury ? "\(posters) · Mercury" : posters
    }
}

enum applydone: Identifiable{
    case success
    case error
    var id: Self {self}
}

extension UTType{
    static let tendies = UTType(filenameExtension: "tendies", conformingTo: .zip) ?? .zip
}

#Preview {
    NavigationStack { WorseView() }.preferredColorScheme(.dark)
}
