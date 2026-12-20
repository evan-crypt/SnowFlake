//
//  WallpaperView.swift
//  Flake
//

import SwiftUI
import WebKit
import GIFImage

// lots of stuff below is inspired and from https://github.com/leminlimez/Pocket-Poster/blob/main/Pocket%20Poster/Views/NavigatorViews/ExploreView.swift
struct WallpaperView: View{
    private let waf = FetchWallpapers()
    @State private var walls: [wallpapers] = []
    @State private var cache: [Int: [wallpapers]] = [:]
    @State private var query = ""
    @State private var wallType = 0
    @State private var loading = false
    @State private var failure: String?
    @State private var downloading: Set<String> = []
    @State private var toast: String?
    @AppStorage("ipadNoticeSeen") private var ipadNoticeSeen = false
    @State private var showIpadNotice = false

    private var kinds: [String] { ["custom", "apple"] }

    private var shown: [wallpapers] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return walls }
        return walls.filter {
            $0.name.lowercased().contains(q)
                || ($0.authors ?? "").lowercased().contains(q)
                || ($0.description ?? "").lowercased().contains(q)
        }
    }

    var body: some View{
        ScrollView{
            Picker("Source", selection: $wallType){
                Text("Custom").tag(0)
                Text("Apple").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 4)

            content
                .padding()
        }
        .refreshable { await load(force: true) }
        .searchable(text: $query, prompt: "Search wallpapers")
        .navigationTitle("Explore")
        .snowBackground()
        .task { await load(force: false) }
        .onChange(of: wallType){ _, _ in
            Task { await load(force: false) }
        }
        .onAppear {
            if UIDevice.current.userInterfaceIdiom == .pad && !ipadNoticeSeen {
                showIpadNotice = true
            }
        }
        .alert("iPad Layout", isPresented: $showIpadNotice) {
            Button("OK") { ipadNoticeSeen = true }
        } message: {
            Text("Explore isn't fully tuned for iPad yet, but everything works.")
        }
        .toast($toast)
    }

    @ViewBuilder
    private var content: some View {
        if loading && walls.isEmpty {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .padding(.top, 120)
        } else if let failure, walls.isEmpty {
            ContentUnavailableView {
                Label("Couldn't Load Wallpapers", systemImage: "wifi.exclamationmark")
            } description: {
                Text(failure)
            } actions: {
                Button("Try Again") { Task { await load(force: true) } }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.top, 60)
        } else if shown.isEmpty {
            ContentUnavailableView.search(text: query)
                .padding(.top, 60)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14){
                ForEach(shown){ wall in
                    Walls(wall: wall, busy: downloading.contains(wall.url)){
                        download(wall)
                    }
                }
            }
        }
    }

    private func load(force: Bool) async {
        let type = wallType
        if !force, let hit = cache[type] {
            walls = hit
            failure = nil
            return
        }
        loading = true
        failure = nil
        if !force { walls = [] }
        do {
            let result = try await waf.FetchWalls(kinds[type])
            guard type == wallType else { return }
            cache[type] = result
            walls = result
        } catch {
            guard type == wallType else { return }
            failure = error.localizedDescription
        }
        loading = false
    }

    private func download(_ wall: wallpapers) {
        guard !downloading.contains(wall.url) else { return }
        downloading.insert(wall.url)
        Haptics.tap()
        Task{
            print("[DW] downloading \(wall.name)")
            let ok = await waf.DownloadWallpaper(wall.url, wall.name)
            downloading.remove(wall.url)
            ok ? Haptics.ok() : Haptics.fail()
            toast = ok ? "Added \(wall.name) to Home" : "Download failed. Check your connection."
        }
    }
}

struct Walls: View{
    let wall: wallpapers
    var busy = false
    let download: () -> Void
    @State private var animate = false

    var body: some View{
        let preview = FetchWallpapers.link(wall.preview)
        ZStack(alignment: .bottom){
            Group {
                if wall.IsGif(), let preview {
                    GIFImage(url: preview.absoluteString, animate: $animate)
                        .aspectRatio(contentMode: .fit)
                } else {
                    AsyncImage(url: preview){ phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fit)
                        case .failure:
                            Image(systemName: "photo")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 300)
                        default:
                            ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .background(Theme.surface)

            Button(action: download){
                HStack(alignment: .center, spacing: 12){
                    VStack(alignment: .leading, spacing: 2){
                        Text(wall.name)
                            .font(.headline)
                            .lineLimit(1)
                        if let authors = wall.authors, !authors.isEmpty {
                            Text(authors)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                        if let d = wall.description, wall.preview.contains("apple/") {
                            Text(d)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Group {
                        if busy {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 30))
                        }
                    }
                    .frame(width: 34, height: 34)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(10)
            }
            .buttonStyle(.plain)
            .disabled(busy)
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Theme.stroke))
        .onAppear{ animate = true }
        .onDisappear{ animate = false }
    }
}

#Preview{
    NavigationStack { WallpaperView() }.preferredColorScheme(.dark)
}
