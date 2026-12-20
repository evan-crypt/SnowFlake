import SwiftUI
import UniformTypeIdentifiers

struct GalleryView: View {
    @Environment(Library.self) private var library
    @Binding var incoming: WallpaperProject?
    @State private var editing: WallpaperProject?
    @State private var showTemplates = false
    @State private var importing = false
    @State private var toast: String?
    @State private var renaming: WallpaperProject?
    @State private var newName = ""
    @State private var deleting: WallpaperProject?
    @State private var shareURL: IdentifiableURL?

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 210), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if library.projects.isEmpty {
                    emptyState
                } else {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(library.projects) { project in
                            ProjectThumbnail(project: project)
                                .contentShape(Rectangle())
                                .onTapGesture { Haptics.tap(); editing = project }
                                .contextMenu { menu(project) }
                        }
                    }
                    .padding(16)
                }
            }
            .snowBackground()
            .navigationTitle("Maker")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showTemplates = true } label: { Label("New Wallpaper", systemImage: "plus") }
                        Button { importing = true } label: { Label("Open .tendies", systemImage: "folder") }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.tendies, .zip]) { result in
                openTendies(result)
            }
            .fullScreenCover(item: $editing) { project in
                EditorView(project: project).environment(library)
            }
            .sheet(isPresented: $showTemplates) {
                TemplatePicker { project in
                    showTemplates = false
                    library.upsert(project)
                    editing = project
                }
                .presentationDetents([.large])
            }
            .sheet(item: $shareURL) { ShareSheet(items: [$0.url]) }
            .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Save") {
                    if var p = renaming { p.name = newName; library.upsert(p) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .confirmationDialog("Delete \(deleting?.name ?? "")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let p = deleting { Haptics.warn(); withAnimation { library.delete(p) } }
                    deleting = nil
                }
            }
            .onChange(of: incoming) { _, new in
                if let new { editing = new; incoming = nil }
            }
            .toast($toast)
        }
    }

    @ViewBuilder
    private func menu(_ project: WallpaperProject) -> some View {
        Button("Add to Home", systemImage: "tray.and.arrow.down") { addToHome(project) }
        Button("Share .tendies", systemImage: "square.and.arrow.up") { share(project) }
        Button("Rename", systemImage: "pencil") { newName = project.name; renaming = project }
        Button("Duplicate", systemImage: "plus.square.on.square") { Haptics.tap(); library.duplicate(project) }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { deleting = project }
    }

    private func openTendies(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        if let project = TendiesImporter.project(from: url) {
            library.upsert(project)
            editing = project
            Haptics.ok()
        } else {
            Haptics.fail()
            toast = "Couldn't read that file"
        }
    }

    private func share(_ project: WallpaperProject) {
        Task { @MainActor in
            do {
                shareURL = IdentifiableURL(url: try TendiesExporter.export(project, fileName: project.name))
                Haptics.ok()
            } catch {
                Haptics.fail()
                toast = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    private func addToHome(_ project: WallpaperProject) {
        Task { @MainActor in
            do {
                let url = try TendiesExporter.export(project, fileName: project.name)
                let n = PosterFuncs.shared.importwall(.success(url))
                n > 0 ? Haptics.ok() : Haptics.fail()
                toast = n > 0 ? "Added to Home" : "Couldn't add it. See logs."
            } catch {
                Haptics.fail()
                toast = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "paintbrush.pointed")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.accent2)
            Text("Make your own")
                .font(Theme.display(26))
                .foregroundStyle(Theme.textPrimary)
            Text("Start from a template or a blank canvas.\nAdd text, shapes, photos and snow.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
            Button {
                showTemplates = true
            } label: {
                Text("New Wallpaper")
                    .font(.headline)
                    .padding(.horizontal, 22).padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 110)
    }
}

struct ProjectThumbnail: View {
    let project: WallpaperProject

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                WallpaperCanvas(project: project,
                                size: CGSize(width: geo.size.width,
                                             height: geo.size.width / project.device.aspect),
                                animated: false, showClock: true)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1))
            }
            .aspectRatio(project.device.aspect, contentMode: .fit)
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)

            Text(project.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

struct TemplatePicker: View {
    let onPick: (WallpaperProject) -> Void
    @Environment(\.dismiss) private var dismiss
    private let templates = Templates.all

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 16)], spacing: 18) {
                    ForEach(Array(templates.enumerated()), id: \.offset) { _, item in
                        Button { Haptics.tap(); onPick(item.1) } label: {
                            ProjectThumbnail(project: item.1)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Theme.bg)
            .navigationTitle("Start From")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}
