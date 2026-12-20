//
//  RootView.swift
//  SnowFlake
//

import SwiftUI

struct RootView: View {
    @State private var library = Library()
    @AppStorage("palette") private var palette = Palette.evergreen.rawValue
    @State private var tab = 0
    @State private var incoming: URL?
    @State private var openInMaker: WallpaperProject?
    @State private var toast: String?
    @State private var busy = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "snowflake", value: 0) {
                NavigationStack { WorseView() }
            }
            Tab("Explore", systemImage: "safari", value: 1) {
                NavigationStack { WallpaperView() }
            }
            Tab("Maker", systemImage: "paintbrush.pointed", value: 2) {
                GalleryView(incoming: $openInMaker)
                    .environment(library)
            }
            Tab("Settings", systemImage: "gearshape", value: 3) {
                NavigationStack { SettingsView() }
            }
        }
        .id(palette)
        .tint(Theme.accent)
        .onChange(of: tab) { _, _ in Haptics.pick() }
        .preferredColorScheme(.dark)
        .onOpenURL { url in
            guard url.isFileURL else { return }
            incoming = url
        }
        .confirmationDialog(incoming?.deletingPathExtension().lastPathComponent ?? "",
                            isPresented: Binding(get: { incoming != nil }, set: { if !$0 { incoming = nil } }),
                            titleVisibility: .visible) {
            Button("Add to Wallpapers") {
                if let url = incoming { addToHome(url) }
                incoming = nil
            }
            Button("Edit in Maker") {
                if let url = incoming { editInMaker(url) }
                incoming = nil
            }
            Button("Cancel", role: .cancel) { incoming = nil }
        } message: {
            Text("What do you want to do with this file?")
        }
        .overlay {
            if busy {
                ProgressView("Importing")
                    .padding(22)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .toast($toast)
    }

    private func addToHome(_ url: URL) {
        tab = 0
        busy = true
        Task {
            let n = await PosterFuncs.shared.importAsync([url]).first?.1 ?? 0
            busy = false
            n > 0 ? Haptics.ok() : Haptics.fail()
            toast = n > 0 ? "Imported \(url.deletingPathExtension().lastPathComponent)"
                          : "No wallpaper found in that file. See logs."
        }
    }

    private func editInMaker(_ url: URL) {
        tab = 2
        if let project = TendiesImporter.project(from: url) {
            library.upsert(project)
            openInMaker = project
            Haptics.ok()
        } else {
            Haptics.fail()
            toast = "Couldn't read that file in Maker"
        }
    }
}

#Preview {
    RootView()
}
