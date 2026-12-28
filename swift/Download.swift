import SwiftUI

struct Project: Codable, Identifiable {
    var project_type: String? = nil
    let project_id, title, description: String
    let downloads: Int
    var id: String { project_id }
}
private struct Hits: Decodable { let hits: [Project] }
private struct Release: Decodable {
    struct File: Decodable { let url: URL; let filename: String; let primary: Bool }
    let files: [File]
}

private func modrinth(_ path: String, _ query: [String: String]) async throws -> Data {
    var c = URLComponents(string: "https://api.modrinth.com/v2/" + path)!
    c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
    var r = URLRequest(url: c.url!)
    r.setValue("BlankLauncher/1.0", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await URLSession.shared.data(for: r)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    return data
}

struct DownloadScreen: View {
    static let tabs = [("Game", "gamecontroller"), ("Modpack", "cube"), ("Mod", "puzzlepiece"),
                       ("Resource Pack", "paintbrush"), ("Saves", "globe"), ("Shader Pack", "sun.max"),
                       ("Favorites", "heart")]
    private static let types = [1: "modpack", 2: "mod", 3: "resourcepack", 5: "shader"]
    private static let folders = ["mod": "mods", "resourcepack": "resourcepacks", "shader": "shaderpacks"]

    @ObservedObject var model: LauncherModel
    @Binding var tab: Int
    @State private var loader = 0
    @State private var channel = 0
    @State private var version = ""
    @State private var text = ""
    @State private var results: [Project] = []
    @State private var message = ""
    @AppStorage("blank.favorites") private var favoritesData = Data()

    private let loaders = ["fabric", "forge", "neoforge", "quilt"]

    init(model: LauncherModel, tab: Binding<Int>) {
        self.model = model
        self._tab = tab
    }

    private var favorites: [Project] { (try? JSONDecoder().decode([Project].self, from: favoritesData)) ?? [] }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            CategoryRail(items: Self.tabs, selection: $tab)
            M3Page {
                if !message.isEmpty { Text(message).font(M3.TypeScale.bodyMedium).settingCard() }
                switch tab {
                case 0: games
                case 4: worlds
                case 6:
                    if favorites.isEmpty { Text("No favorites yet").settingCard() }
                    ForEach(favorites) { row($0) }
                default:
                    ForEach(results) { row($0) }
                    if tab == 2 { installedMods }
                }
            }
            .id(tab)
            if Self.types[tab] != nil { filters.frame(width: 210) }
        }
        .onAppear { preset(); search() }
        .onChange(of: tab) { _ in results = []; message = ""; search() }
        .onChange(of: loader) { _ in search() }
        .onChange(of: version) { _ in search() }
    }

    private var filters: some View {
        M3Page {
            TextField("Search Name", text: $text).textFieldStyle(.roundedBorder).onSubmit(search)
            Picker("Game Version", selection: $version) {
                Text("Any version").tag("")
                ForEach(model.versions.filter { $0.type == "release" }) { Text($0.id).tag($0.id) }
            }
            .settingCard()
            if tab == 1 || tab == 2 {
                Picker("Loader", selection: $loader) {
                    ForEach(loaders.indices, id: \.self) { Text(loaders[$0].capitalized).tag($0) }
                }
                .settingCard()
            }
            Text(tab == 1 ? "Installs the newest release as its own profile" : "Installs into: \(model.target?.title ?? "shared folder")")
                .font(M3.TypeScale.bodyMedium).foregroundColor(M3.Color.onSurfaceVariant)
        }
    }

    private func row(_ p: Project) -> some View {
        let liked = favorites.contains { $0.id == p.id }
        return HStack(spacing: M3.Space.s) {
            M3Row(title: p.title, subtitle: "\(p.downloads) downloads · \(p.description)", icon: "arrow.down.circle") {
                install(p)
            }
            Button {
                var list = favorites
                if liked { list.removeAll { $0.id == p.id } } else { list.append(p) }
                favoritesData = (try? JSONEncoder().encode(list)) ?? Data()
            } label: { Image(systemName: liked ? "heart.fill" : "heart").frame(width: 36, height: 44) }
            .accessibilityLabel(liked ? "Remove favorite" : "Add favorite")
        }
    }

    @ViewBuilder private var games: some View {
        M3Row(title: "Install Fabric or Quilt", subtitle: "Pick game and loader versions", icon: "shippingbox.fill") {
            model.backend?.openClassic(4)
        }
        M3Row(title: "Run a Forge or NeoForge installer", subtitle: "Choose the downloaded .jar", icon: "terminal.fill") {
            model.backend?.openClassic(3)
        }
        M3ButtonGroup(options: ["Releases", "Snapshots", "Old"], selection: $channel)
        ForEach(model.versions.filter {
            channel == 0 ? $0.type == "release" : channel == 1 ? $0.type == "snapshot" : $0.type.hasPrefix("old_")
        }) { v in
            M3Row(title: v.id, icon: "cube.fill", selected: model.target == .version(v.id)) {
                model.select(.version(v.id))
                message = "\(v.id) selected. It downloads when you launch."
            }
        }
        if model.loadFailed { Button("Couldn't load versions. Retry") { model.load() } }
    }

    @ViewBuilder private var worlds: some View {
        M3Row(title: "Import world", subtitle: "A .zip that contains level.dat", icon: "square.and.arrow.down") {
            model.backend?.importFiles("zip")
        }
        SectionTitle(text: "Worlds (touch and hold to delete)")
        ForEach(model.saves, id: \.self) { name in
            Text(name).font(M3.TypeScale.titleMedium).settingCard()
                .contextMenu {
                    Button(role: .destructive) { model.backend?.deleteSave(name); model.refresh() } label: {
                        Label("Delete \(name)", systemImage: "trash")
                    }
                }
        }
    }

    @ViewBuilder private var installedMods: some View {
        SectionTitle(text: "Installed mods (tap to remove)")
        ForEach(model.mods, id: \.self) { name in
            M3Row(title: name, icon: "trash") { model.backend?.deleteMod(name); model.refresh() }
        }
    }

    /// Start with the version and loader of the selected profile.
    private func preset() {
        guard version.isEmpty, let b = model.backend else { return }
        let id = b.version(ofProfile: b.selectedProfile())
        if let i = loaders.firstIndex(where: { id.hasPrefix($0) }) { loader = i }
        let releases = model.versions.filter { $0.type == "release" }.map(\.id)
        version = releases.first { id == $0 || id.hasSuffix("-" + $0) } ?? ""
    }

    private func search() {
        let asked = tab
        guard let type = Self.types[asked] else { return }
        var facets = ["[\"project_type:\(type)\"]"]
        if !version.isEmpty { facets.append("[\"versions:\(version)\"]") }
        if type == "mod" || type == "modpack" { facets.append("[\"categories:\(loaders[loader])\"]") }
        let query = ["query": text, "limit": "30", "facets": "[\(facets.joined(separator: ","))]"]
        Task { @MainActor in
            do {
                let found = try JSONDecoder().decode(Hits.self, from: await modrinth("search", query)).hits
                if asked == tab { results = found; message = found.isEmpty ? "No results" : "" }
            } catch { message = error.localizedDescription }
        }
    }

    private func install(_ p: Project) {
        let type = p.project_type ?? "mod"
        if type == "modpack" {
            message = "Installing \(p.title). Progress is on the home screen."
            model.backend?.installModpack(id: p.id, title: p.title)
            return
        }
        guard !version.isEmpty else { message = "Open a category and choose a game version first"; return }
        guard let folder = Self.folders[type], let root = model.backend?.gameDirectory() else { return }
        var query = ["game_versions": "[\"\(version)\"]"]
        if type == "mod" { query["loaders"] = "[\"\(loaders[loader])\"]" }
        message = "Downloading \(p.title)"
        Task { @MainActor in
            do {
                let list = try JSONDecoder().decode([Release].self, from: await modrinth("project/\(p.id)/version", query))
                guard let file = list.first?.files.first(where: { $0.primary }) ?? list.first?.files.first else {
                    message = "No file for this version"; return
                }
                let (temp, response) = try await URLSession.shared.download(from: file.url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let dir = URL(fileURLWithPath: root).appendingPathComponent(folder)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let target = dir.appendingPathComponent((file.filename as NSString).lastPathComponent)
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: temp, to: target)
                message = "Installed \(file.filename)"
                model.refresh()
            } catch { message = error.localizedDescription }
        }
    }
}
