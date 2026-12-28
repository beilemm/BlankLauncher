import SwiftUI
import UIKit

struct Project: Codable, Identifiable {
    var project_type: String? = nil
    var icon_url: String? = nil
    var author: String? = nil
    var categories: [String]? = nil
    let project_id, title, description: String
    let downloads: Int
    var id: String { project_id }
}
private struct Hits: Decodable { let hits: [Project]; let total_hits: Int }
struct Release: Decodable, Identifiable {
    struct File: Decodable { let url: String; let filename: String; let primary: Bool }
    let id: String
    let version_number: String
    let version_type: String
    let game_versions: [String]
    let loaders: [String]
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

private func compact(_ n: Int) -> String {
    n >= 1_000_000 ? "\(n / 1_000_000)M" : n >= 1_000 ? "\(n / 1_000)K" : "\(n)"
}

struct Tag: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .foregroundColor(.black.opacity(0.75))
            .background(Capsule().fill(SwiftUI.Color(red: 0.93, green: 0.70, blue: 0.86)))
    }
}

private struct GrassBlock: View {
    var body: some View {
        VStack(spacing: 0) {
            SwiftUI.Color(red: 0.36, green: 0.62, blue: 0.24).frame(height: 10)
            SwiftUI.Color(red: 0.52, green: 0.37, blue: 0.25).frame(height: 18)
        }
        .frame(width: 28).clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
    }
}

struct DownloadScreen: View {
    static let tabs = [("Game", "gamecontroller"), ("Modpack", "cube"), ("Mod", "puzzlepiece"),
                       ("Resource Pack", "paintbrush"), ("Saves", "globe"), ("Shader Pack", "sun.max"),
                       ("Favorites", "heart")]
    private static let types = [1: "modpack", 2: "mod", 3: "resourcepack", 5: "shader"]
    private static let folders = ["mod": "mods", "resourcepack": "resourcepacks", "shader": "shaderpacks"]
    private static let sorts = [("relevance", "Relevance"), ("downloads", "Total Downloads"), ("follows", "Popularity"),
                                ("newest", "Recently Created"), ("updated", "Recently Updated")]
    private static let jokes: Set<String> = ["15w14a", "1.RV-Pre1", "3D Shareware v1.34", "20w14infinite",
                                             "22w13oneblockatatime", "23w13a_or_b", "24w14potato", "25w14craftmine"]
    private static let pageSize = 20

    @ObservedObject var model: LauncherModel
    @Binding var tab: Int
    @State private var loader = ""
    @State private var sort = "relevance"
    @State private var page = 0
    @State private var total = 0
    @State private var loading = false
    @State private var channel = 0
    @State private var version = ""
    @State private var text = ""
    @State private var gameSearch = ""
    @State private var results: [Project] = []
    @State private var message = ""
    @State private var picked: Project?
    @AppStorage("blank.favorites") private var favoritesData = Data()

    init(model: LauncherModel, tab: Binding<Int>) {
        self.model = model
        self._tab = tab
    }

    private var favorites: [Project] { (try? JSONDecoder().decode([Project].self, from: favoritesData)) ?? [] }
    private var pages: Int { max(1, (total + Self.pageSize - 1) / Self.pageSize) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            CategoryRail(items: Self.tabs, selection: $tab)
            M3Page {
                if !message.isEmpty { Text(message).font(.system(size: 13)).settingCard() }
                switch tab {
                case 0: games
                case 4: worlds
                case 6:
                    if favorites.isEmpty { Text("No favorites yet. Search and favorite the resources you like!").font(.system(size: 13)).settingCard() }
                    ForEach(favorites) { card($0) }
                default:
                    if tab == 2 { importMods }
                    pager
                    if loading { ProgressView().frame(maxWidth: .infinity).padding(40) }
                    ForEach(results) { card($0) }
                    if tab == 2 { installedMods }
                }
            }
            .id(tab)
            .transition(.blurPage)
            if Self.types[tab] != nil { filters.frame(width: 190) }
        }
        .onAppear { search() }
        .onChange(of: tab) { _ in results = []; message = ""; page = 0; total = 0; search() }
        .onChange(of: loader) { _ in restart() }
        .onChange(of: version) { _ in restart() }
        .onChange(of: sort) { _ in restart() }
        .sheet(item: $picked) { project in
            VersionPicker(project: project, initialGame: version) { release in
                picked = nil
                install(project, release)
            }
        }
    }

    private var pager: some View {
        HStack(spacing: M3.Space.l) {
            Text("\(page + 1) / \(pages)")
            Button { page -= 1; search() } label: { Image(systemName: "arrowtriangle.left.fill") }
                .disabled(page == 0).accessibilityLabel("Previous page")
            Button { page += 1; search() } label: { Image(systemName: "arrowtriangle.right.fill") }
                .disabled(page + 1 >= pages).accessibilityLabel("Next page")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundColor(M3.Color.onSurface)
        .padding(.horizontal, M3.Space.l).padding(.vertical, M3.Space.m)
        .background(Capsule().fill(M3.Color.card))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var filters: some View {
        M3Page {
            HStack {
                TextField("Search Name", text: $text).onSubmit(restart)
                Button(action: restart) { Image(systemName: "magnifyingglass") }.accessibilityLabel("Search")
            }
            .font(.system(size: 13))
            .padding(M3.Space.m)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(M3.Color.onSurfaceVariant.opacity(0.6)))
            .padding(.bottom, M3.Space.s)
            menu("Game Version", version.isEmpty ? "All" : version) {
                Picker("Game Version", selection: $version) {
                    Text("All").tag("")
                    ForEach(model.versions.filter { $0.type == "release" }) { Text($0.id).tag($0.id) }
                }
            }
            menu("Target Platform", "Modrinth") { Text("Modrinth") }
            menu("Sort By", Self.sorts.first { $0.0 == sort }?.1 ?? "") {
                Picker("Sort By", selection: $sort) {
                    ForEach(Self.sorts, id: \.0) { Text($0.1).tag($0.0) }
                }
            }
            if tab == 1 || tab == 2 {
                menu("Mod Loader", loader.isEmpty ? "All" : loader.capitalized) {
                    Picker("Mod Loader", selection: $loader) {
                        Text("All").tag("")
                        ForEach(["fabric", "forge", "neoforge", "quilt"], id: \.self) { Text($0.capitalized).tag($0) }
                    }
                }
            }
        }
    }

    private func menu<C: View>(_ title: String, _ value: String, @ViewBuilder _ items: () -> C) -> some View {
        Menu(content: items) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundColor(M3.Color.onSurface)
                    Tag(text: value)
                }
                Spacer()
                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 9)).foregroundColor(M3.Color.onSurface)
            }
            .settingCard()
        }
    }

    private func card(_ p: Project) -> some View {
        let liked = favorites.contains { $0.id == p.id }
        return Button { picked = p } label: {
            HStack(alignment: .top, spacing: M3.Space.m) {
                AsyncImage(url: p.icon_url.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    M3.Color.primaryContainer.opacity(0.4)
                }
                .frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text("\(p.author ?? "")  ↓ \(compact(p.downloads))").font(.system(size: 10)).opacity(0.65)
                    Text(p.description).font(.system(size: 11)).opacity(0.85).lineLimit(1)
                    Text((p.categories ?? []).prefix(5).map(\.capitalized).joined(separator: "  "))
                        .font(.system(size: 10)).opacity(0.65).lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing) {
                    Text("Modrinth").font(.system(size: 9, weight: .bold)).foregroundColor(.black)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(SwiftUI.Color(red: 0.11, green: 0.85, blue: 0.42)))
                    Spacer()
                    Image(systemName: "arrow.down.to.line").font(.system(size: 11, weight: .bold))
                        .frame(width: 26, height: 26)
                        .foregroundColor(M3.Color.onPrimary).background(Circle().fill(M3.Color.primary))
                }
                .frame(height: 56)
            }
            .settingCard()
        }
        .buttonStyle(PressStyle())
        .contextMenu {
            Button {
                var list = favorites
                if liked { list.removeAll { $0.id == p.id } } else { list.append(p) }
                favoritesData = (try? JSONEncoder().encode(list)) ?? Data()
            } label: { Label(liked ? "Remove favorite" : "Add favorite", systemImage: liked ? "heart.slash" : "heart") }
        }
    }

    @ViewBuilder private var games: some View {
        HStack(spacing: M3.Space.s) {
            ForEach(Array(["Release", "Snapshot", "April Fools", "Old Version"].enumerated()), id: \.offset) { i, label in
                Button { withAnimation(M3.Motion.spatialFast) { channel = i } } label: {
                    Text((channel == i ? "✓ " : "") + label).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(height: 30)
                        .foregroundColor(M3.Color.onSurface)
                        .background(RoundedRectangle(cornerRadius: 8).fill(channel == i ? M3.Color.primaryContainer : SwiftUI.Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(M3.Color.onSurfaceVariant.opacity(channel == i ? 0 : 0.5)))
                }
            }
            TextField("Search", text: $gameSearch).font(.system(size: 12))
                .padding(.horizontal, 10).frame(height: 30)
                .background(Capsule().fill(M3.Color.card))
            Button { model.load() } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Refresh")
        }
        HStack {
            Button("Install Fabric or Quilt") { model.backend?.openClassic(4) }
            Spacer()
            Button("Run Forge/NeoForge installer") { model.backend?.openClassic(3) }
        }
        .font(.system(size: 12, weight: .medium)).padding(.vertical, M3.Space.s)
        ForEach(shownVersions) { v in
            HStack(spacing: M3.Space.m) {
                Button {
                    model.select(.version(v.id))
                    message = "\(v.id) selected. It downloads when you launch."
                } label: {
                    HStack(spacing: M3.Space.m) {
                        GrassBlock()
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(v.id).font(.system(size: 13, weight: .semibold))
                                Tag(text: v.type == "release" ? "Release" : v.type == "snapshot" ? "Snapshot" : "Old")
                            }
                            Text(date(v.releaseTime)).font(.system(size: 10)).opacity(0.65)
                        }
                        Spacer()
                    }
                }
                Button {
                    let page = v.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? v.id
                    if let url = URL(string: "https://minecraft.wiki/w/Java_Edition_" + page) { UIApplication.shared.open(url) }
                } label: { Image(systemName: "link") }
                .accessibilityLabel("Open wiki")
            }
            .settingCard()
        }
        if model.loadFailed { Button("Couldn't load versions. Retry") { model.load() } }
    }

    private var shownVersions: [MCVersion] {
        model.versions.filter { v in
            let joke = Self.jokes.contains(v.id)
            let inChannel = channel == 0 ? v.type == "release" && !joke : channel == 1 ? v.type == "snapshot" && !joke
                : channel == 2 ? joke : v.type.hasPrefix("old_")
            return inChannel && (gameSearch.isEmpty || v.id.localizedCaseInsensitiveContains(gameSearch))
        }
    }

    private func date(_ iso: String?) -> String {
        guard let iso = iso, let d = ISO8601DateFormatter().date(from: iso) else { return "" }
        return DateFormatter.localizedString(from: d, dateStyle: .medium, timeStyle: .short)
    }

    @ViewBuilder private var worlds: some View {
        M3Row(title: "Import world", subtitle: "A .zip that contains level.dat", icon: "square.and.arrow.down") {
            model.backend?.importFiles("zip")
        }
        SectionTitle(text: "Worlds (touch and hold to delete)")
        ForEach(model.saves, id: \.self) { name in
            Text(name).font(.system(size: 13, weight: .semibold)).settingCard()
                .contextMenu {
                    Button(role: .destructive) { model.backend?.deleteSave(name); model.refresh() } label: {
                        Label("Delete \(name)", systemImage: "trash")
                    }
                }
        }
    }

    @ViewBuilder private var importMods: some View {
        Menu {
            ForEach(model.profiles, id: \.self) { name in
                Button(name) { model.select(.profile(name)) }
            }
        } label: {
            HStack {
                Text("Mods for: " + (model.target?.title ?? "none")).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
            }
            .foregroundColor(M3.Color.onSurface)
            .settingCard()
        }
        M3Row(title: "Import mods (.jar)", subtitle: "Copy files from the Files app into this version", icon: "plus") {
            model.backend?.importFiles("jar")
        }
    }

    @ViewBuilder private var installedMods: some View {
        SectionTitle(text: "Installed mods (tap to remove)")
        ForEach(model.mods, id: \.self) { name in
            M3Row(title: name, icon: "trash") { model.backend?.deleteMod(name); model.refresh() }
        }
    }

    private func restart() { page = 0; search() }

    private func search() {
        let asked = tab
        guard let type = Self.types[asked] else { return }
        var facets = ["[\"project_type:\(type)\"]"]
        if !version.isEmpty { facets.append("[\"versions:\(version)\"]") }
        if !loader.isEmpty && (type == "mod" || type == "modpack") { facets.append("[\"categories:\(loader)\"]") }
        let query = ["query": text, "limit": "\(Self.pageSize)", "offset": "\(page * Self.pageSize)", "index": sort,
                     "facets": "[\(facets.joined(separator: ","))]"]
        let askedPage = page
        loading = true
        Task { @MainActor in
            do {
                let found = try JSONDecoder().decode(Hits.self, from: await modrinth("search", query))
                guard asked == tab, askedPage == page else { return }
                withAnimation(M3.Motion.spatialDefault) { results = found.hits }
                total = found.total_hits
                message = found.hits.isEmpty ? "No results" : ""
            } catch { message = error.localizedDescription }
            loading = false
        }
    }

    private func install(_ p: Project, _ release: Release) {
        guard let file = release.files.first(where: { $0.primary }) ?? release.files.first else {
            message = "No file for this version"; return
        }
        let type = p.project_type ?? "mod"
        if type == "modpack" {
            message = "Installing \(p.title) \(release.version_number). Progress is on the home screen."
            model.backend?.installModpack(id: p.id, title: p.title, url: file.url)
            return
        }
        guard let folder = Self.folders[type], let root = model.backend?.gameDirectory(),
              let source = URL(string: file.url) else { return }
        message = "Downloading \(p.title)"
        Task { @MainActor in
            do {
                let (temp, response) = try await URLSession.shared.download(from: source)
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

/// Every file version of a project, filtered by game version.
private struct VersionPicker: View {
    let project: Project
    let onPick: (Release) -> Void
    @State private var game: String
    @State private var releases: [Release] = []
    @State private var status = "Loading"
    @Environment(\.dismiss) private var dismiss

    init(project: Project, initialGame: String, onPick: @escaping (Release) -> Void) {
        self.project = project
        self.onPick = onPick
        self._game = State(initialValue: initialGame)
    }

    private var games: [String] {
        var seen = Set<String>()
        return releases.flatMap(\.game_versions).filter { seen.insert($0).inserted }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
    }

    var body: some View {
        VStack(spacing: M3.Space.s) {
            HStack {
                Text(project.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Spacer()
                Picker("Game Version", selection: $game) {
                    Text("All versions").tag("")
                    ForEach(games, id: \.self) { Text($0).tag($0) }
                    if !game.isEmpty && !games.contains(game) { Text(game).tag(game) }
                }
                Button("Close") { dismiss() }
            }
            .padding([.horizontal, .top], M3.Space.l)
            M3Page {
                if !status.isEmpty { Text(status).font(.system(size: 13)).settingCard() }
                ForEach(releases.filter { game.isEmpty || $0.game_versions.contains(game) }) { r in
                    M3Row(title: r.version_number,
                          subtitle: "\(r.version_type.capitalized) · \(r.loaders.joined(separator: ", ")) · \(r.game_versions.suffix(4).joined(separator: ", "))",
                          icon: "arrow.down.circle") { onPick(r) }
                }
            }
        }
        .background(M3.Color.surface.ignoresSafeArea())
        .task {
            do {
                releases = try JSONDecoder().decode([Release].self, from: await modrinth("project/\(project.id)/version", [:]))
                status = releases.isEmpty ? "No versions" : ""
            } catch { status = error.localizedDescription }
        }
    }
}
