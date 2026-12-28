import SwiftUI

/// Scrolling column. Items blur and shrink as they leave the screen.
struct M3Page<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 3) { content() }
                .padding(M3.Space.m)
        }
    }
}

struct M3Row: View {
    let title: String
    var subtitle: String? = nil
    var icon: String
    var selected = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: M3.Space.l) {
                Image(systemName: icon).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(M3.TypeScale.titleMedium)
                    if let subtitle = subtitle { Text(subtitle).font(M3.TypeScale.bodyMedium).opacity(0.75) }
                }
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill") }
            }
            .padding(.horizontal, M3.Space.l)
            .padding(.vertical, M3.Space.m)
            .foregroundColor(selected ? M3.Color.onPrimaryContainer : M3.Color.onSurface)
            .background(RoundedRectangle(cornerRadius: selected ? M3.Shape.extraLarge : M3.Shape.medium,
                                         style: .continuous)
                .fill(selected ? M3.Color.primaryContainer : M3.Color.card))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .scrollBlur()
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(M3.TypeScale.labelLarge).foregroundColor(M3.Color.primary)
            .padding(.top, M3.Space.l).padding(.bottom, M3.Space.s)
    }
}

struct VersionsScreen: View {
    @ObservedObject var model: LauncherModel
    let installNew: () -> Void
    @State private var filter = 0
    @AppStorage("blank.isolate") private var isolate = false

    init(model: LauncherModel, installNew: @escaping () -> Void) {
        self.model = model
        self.installNew = installNew
    }

    private func modded(_ name: String) -> Bool {
        let id = (model.backend?.version(ofProfile: name) ?? "").lowercased()
        return id.contains("fabric") || id.contains("forge") || id.contains("quilt")
    }

    var body: some View {
        let vanilla = model.profiles.filter { !modded($0) }
        let moddable = model.profiles.filter { modded($0) }
        let shown = filter == 0 ? model.profiles : filter == 1 ? vanilla : moddable
        HStack(alignment: .top, spacing: 0) {
            M3Page {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Default Game Folder").font(M3.TypeScale.titleMedium)
                    Text(model.backend?.gameDirectory() ?? "").font(M3.TypeScale.bodyMedium).opacity(0.7)
                        .lineLimit(1).truncationMode(.head)
                }.settingCard()
                SettingToggle(title: "Version isolation", detail: "Separate mods, saves and configs",
                              isOn: $isolate)
                    .onChange(of: isolate) { _ in model.reapplySelection() }
                M3Row(title: "Profile settings", icon: "slider.horizontal.3") { model.backend?.openClassic(1) }
            }
            .frame(width: 230)
            M3Page {
                HStack {
                    Button { model.load() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    Spacer()
                    Button(action: installNew) { Label("Install New", systemImage: "arrow.down.to.line") }
                }
                .font(M3.TypeScale.labelLarge).settingCard()
                M3ButtonGroup(options: ["All (\(model.profiles.count))", "Vanilla (\(vanilla.count))",
                                        "Moddable (\(moddable.count))"], selection: $filter)
                if shown.isEmpty {
                    Text("No installed versions").font(M3.TypeScale.bodyMedium).settingCard()
                }
                ForEach(shown, id: \.self) { name in
                    M3Row(title: name, icon: "cube.fill", selected: model.target == .profile(name)) {
                        model.select(.profile(name))
                    }
                }
            }
        }
    }
}

