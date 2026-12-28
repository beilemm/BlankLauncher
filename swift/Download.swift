import SwiftUI

struct Project: Decodable, Identifiable {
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
    @ObservedObject var model: LauncherModel
    @State private var kind = 0
    @State private var loader = 0
    @State private var version = ""
    @State private var text = ""
    @State private var results: [Project] = []
    @State private var message = ""

    private let types = ["mod", "resourcepack", "shader"]
    private let folders = ["mods", "resourcepacks", "shaderpacks"]
    private let loaders = ["fabric", "forge", "neoforge", "quilt"]

    var body: some View {
        M3Page(title: "Download") {
            M3ButtonGroup(options: ["Mods", "Resource packs", "Shaders"], selection: $kind)
            HStack {
                TextField("Search Modrinth", text: $text).textFieldStyle(.roundedBorder).onSubmit(search)
                Picker("Version", selection: $version) {
                    Text("Any version").tag("")
                    ForEach(model.versions.filter { $0.type == "release" }) { Text($0.id).tag($0.id) }
                }
            }
            if kind == 0 { M3ButtonGroup(options: ["Fabric", "Forge", "NeoForge", "Quilt"], selection: $loader) }
            if !message.isEmpty { Text(message).font(M3.TypeScale.bodyMedium) }
            ForEach(results) { p in
                M3Row(title: p.title, subtitle: "\(p.downloads) downloads · \(p.description)", icon: "arrow.down.circle") {
                    install(p, kind)
                }
            }
            if kind == 0 {
                SectionTitle(text: "Installed mods (tap to remove)")
                ForEach(model.mods, id: \.self) { name in
                    M3Row(title: name, icon: "trash") { model.backend?.deleteMod(name); model.refresh() }
                }
            }
        }
        .onAppear(perform: search)
        .onChange(of: kind) { _ in results = []; search() }
        .onChange(of: loader) { _ in search() }
        .onChange(of: version) { _ in search() }
    }

    private func search() {
        var facets = ["[\"project_type:\(types[kind])\"]"]
        if !version.isEmpty { facets.append("[\"versions:\(version)\"]") }
        if kind == 0 { facets.append("[\"categories:\(loaders[loader])\"]") }
        let query = ["query": text, "limit": "30", "facets": "[\(facets.joined(separator: ","))]"]
        let asked = kind
        Task { @MainActor in
            do {
                let found = try JSONDecoder().decode(Hits.self, from: await modrinth("search", query)).hits
                if asked == kind { results = found; message = found.isEmpty ? "No results" : "" }
            } catch { message = error.localizedDescription }
        }
    }

    private func install(_ p: Project, _ k: Int) {
        guard !version.isEmpty else { message = "Choose a game version first"; return }
        guard let root = model.backend?.gameDirectory() else { return }
        var query = ["game_versions": "[\"\(version)\"]"]
        if k == 0 { query["loaders"] = "[\"\(loaders[loader])\"]" }
        message = "Downloading \(p.title)"
        Task { @MainActor in
            do {
                let list = try JSONDecoder().decode([Release].self, from: await modrinth("project/\(p.id)/version", query))
                guard let file = list.first?.files.first(where: { $0.primary }) ?? list.first?.files.first else {
                    message = "No file for this version"; return
                }
                let (temp, response) = try await URLSession.shared.download(from: file.url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let dir = URL(fileURLWithPath: root).appendingPathComponent(folders[k])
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
