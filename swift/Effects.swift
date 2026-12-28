import SwiftUI

/// Blur, fade and shrink while a view crosses the edge of its scroll view (iOS 17 and newer).
private struct ScrollBlur: ViewModifier {
    @AppStorage("blank.scrollblur") private var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *), enabled, !reduceMotion {
            content.scrollTransition(.interactive.threshold(.visible(0.4))) { view, phase in
                view.blur(radius: phase.isIdentity ? 0 : 8)
                    .opacity(phase.isIdentity ? 1 : 0.4)
                    .scaleEffect(phase.isIdentity ? 1 : 0.94)
            }
        } else {
            content
        }
    }
}

extension View {
    func scrollBlur() -> some View { modifier(ScrollBlur()) }

    func settingCard() -> some View {
        self.padding(M3.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(M3.Color.onSurface)
            .background(RoundedRectangle(cornerRadius: M3.Shape.large, style: .continuous).fill(M3.Color.card))
            .scrollBlur()
    }
}

/// Left column of categories; the selected one gets a pill.
struct CategoryRail: View {
    let items: [(String, String)]
    @Binding var selection: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: M3.Space.xs) {
                ForEach(items.indices, id: \.self) { i in
                    Button { withAnimation(M3.Motion.spatialFast) { selection = i } } label: {
                        HStack(spacing: M3.Space.m) {
                            Image(systemName: items[i].1).frame(width: 36, height: 28)
                                .background(Capsule().fill(selection == i ? M3.Color.primaryContainer : SwiftUI.Color.clear))
                            Text(items[i].0).font(M3.TypeScale.labelLarge).lineLimit(1)
                        }
                        .foregroundColor(selection == i ? M3.Color.primary : M3.Color.onSurface)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    }
                    .accessibilityAddTraits(selection == i ? .isSelected : [])
                }
            }
            .padding(M3.Space.s)
        }
        .frame(width: 150)
    }
}

struct SettingToggle: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(M3.TypeScale.titleMedium)
                Text(detail).font(M3.TypeScale.bodyMedium).opacity(0.7)
            }
        }
        .settingCard()
    }
}

struct SettingSlider: View {
    let title: String
    let detail: String
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: M3.Space.s) {
            Text(title).font(M3.TypeScale.titleMedium)
            Text(detail).font(M3.TypeScale.bodyMedium).opacity(0.7)
            HStack(spacing: M3.Space.m) {
                Slider(value: $value, in: range)
                Text("\(Int(value))\(unit)").font(M3.TypeScale.labelLarge)
                    .padding(.horizontal, M3.Space.m).padding(.vertical, M3.Space.s)
                    .foregroundColor(M3.Color.onPrimaryContainer)
                    .background(Capsule().fill(M3.Color.primaryContainer))
            }
        }
        .settingCard()
    }
}
