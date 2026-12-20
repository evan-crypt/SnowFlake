//
//  SettingsView.swift
//  flake
//

import SwiftUI

struct SettingsView: View {
    private let wf = d0gFuncs()
    @ObservedObject private var mgr = Man.shared
    @AppStorage("snowEnabled") private var snowEnabled = true
    @AppStorage("snowAmount") private var snowAmount = 0.5
    @AppStorage("palette") private var palette = Palette.evergreen.rawValue
    @AppStorage("haptics") private var haptics = true
    @State private var toast: String?
    @State private var shareLog: IdentifiableURL?
    @State private var confirm: Reset?

    enum Reset: Identifiable {
        case collections, mercury
        var id: Self { self }
        var title: String {
            self == .collections ? "Reset Collections?" : "Reset MercuryPoster?"
        }
    }

    var body: some View {
        Form{
            Section(header: Text("Appearance")){
                Picker("Theme", selection: $palette) {
                    ForEach(Palette.allCases) { p in
                        HStack {
                            Circle().fill(p.accent).frame(width: 12, height: 12)
                            Text(p.label)
                        }
                        .tag(p.rawValue)
                    }
                }
                Toggle("Haptics", isOn: $haptics)
                    .onChange(of: haptics) { _, on in if on { Haptics.tap() } }
                Toggle("Snowfall", isOn: $snowEnabled)
                if snowEnabled {
                    HStack {
                        Image(systemName: "snowflake").font(.footnote).foregroundStyle(.secondary)
                        Slider(value: $snowAmount, in: 0...1)
                        Image(systemName: "snowflake").font(.body).foregroundStyle(.secondary)
                    }
                }
            }
            .rowStyle()

            Section {
                LogView()
                    .modifier(TerminalPlatter())
                    .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
                HStack(spacing: 10) {
                    logButton("Copy", "doc.on.doc") {
                        Logs.copy()
                        toast = "Logs copied"
                    }
                    logButton("Share", "square.and.arrow.up") {
                        if let url = Logs.file() { shareLog = IdentifiableURL(url: url) }
                    }
                    logButton("Clear", "trash") {
                        mgr.logOutput = ""
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
            } header: {
                Text("Logs")
            }
            .rowStyle()

            Section(header: Text("Cache Settings")){
                TextField("PosterBoard Container Path", text: $mgr.pbpath, axis: .vertical).lineLimit(2)

                Button("Update Path"){
                    if mgr.pbpath == ""{
                        UserDefaults.standard.removeObject(forKey: "com.apple.PosterBoard")
                        return
                    }
                    wf.save("com.apple.PosterBoard", mgr.pbpath)
                    Haptics.ok()
                    toast = "Path saved"
                }.disabled(mgr.pbpath.isEmpty)

                Button("Fetch Path"){
                    _=wf.reachContainers(skipcheck: true)
                }
            }
            .rowStyle()

            Section(header: Text("PosterBoard")){
                Button("Open PosterBoard"){
                    if let cls = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
                       let workspace = cls.perform(NSSelectorFromString("defaultWorkspace"))?.takeUnretainedValue() as? NSObject{
                        _ = workspace.perform(NSSelectorFromString("openApplicationWithBundleID:"), with: "com.apple.PosterBoard")
                    }
                }
                Button("Reset Collections", role: .destructive){ confirm = .collections }
                    .disabled(mgr.pbpath.isEmpty)
                Button("Reset MercuryPoster", role: .destructive){ confirm = .mercury }
                    .disabled(mgr.pbpath.isEmpty)
            }
            .rowStyle()

            Section(header: Text("Credits")){
                CreditsView(name: "Squair", url: "https://github.com/squairdev", desc: "Main developer")
                CreditsView(name: "lost", url: "https://github.com/lostfnm", desc: "Hotd0g exploit")
                CreditsView(name: "jailbreakdotparty", url: "https://github.com/jailbreakdotparty", desc: "Logs")
                CreditsView(name: "roooot", url: "https://github.com/rooootdev", desc: "File picker fix & credits UI")
                CreditsView(name: "leminlimez", url: "https://github.com/leminlimez", desc: "A lot of the wallpaper explorer's backend and rendering")
                CreditsView(name: "SerStars", url: "https://github.com/SerStars", desc: "Wallpaper repo")
                CreditsView(name: "gerdaroot", url: "https://github.com/gerdaroot", desc: "PosterLab wallpaper maker (MIT)")
            }
            .rowStyle()

            Section {
                Text("SnowFlake \(AppInfo.version)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Settings")
        .snowBackground()
        .toast($toast)
        .sheet(item: $shareLog) { ShareSheet(items: [$0.url]) }
        .confirmationDialog(confirm?.title ?? "", isPresented: Binding(
            get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button("Reset", role: .destructive) {
                if let c = confirm { reset(c) }
                confirm = nil
            }
        } message: {
            Text("This removes every wallpaper in that PosterBoard store. It can't be undone.")
        }
    }

    private func logButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.bordered)
    }

    private func reset(_ which: Reset) {
        _ = which == .collections ? wf.reachContainers(skipcheck: true) : wf.reachContainers()
        let e = mgr.pbpath + (which == .collections ? mgr.pbextension : mgr.mpextension)
        let dir = URL(fileURLWithPath: e, isDirectory: true)
        let tag = which == .collections ? "collections" : "mercury"
        do{
            for folders in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil){
                try FileManager.default.removeItem(at: folders)
            }
            print("[RM] reset \(tag)")
            Haptics.ok()
            toast = "Reset done"
        }catch{
            print("[RM] can't reset \(tag): \(error.localizedDescription)")
            Haptics.fail()
            toast = "Reset failed. See logs."
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }.preferredColorScheme(.dark)
}
