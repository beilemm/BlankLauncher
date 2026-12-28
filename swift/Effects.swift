import SwiftUI

/// Blur, fade and shrink while a view crosses the edge of its scroll view (iOS 17 and newer).
private struct ScrollBlur: ViewModifier {
    @AppStorage("blank.scrollblur") private var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *), enabled, !reduceMotion {
            content.scrollTransition(.interactive.threshold(.visible(0.35))) { view, phase in
                view.blur(radius: abs(phase.value) * 14)
                    .opacity(1 - abs(phase.value) * 0.55)
                    .scaleEffect(1 - abs(phase.value) * 0.09)
                    .offset(y: phase.value * 8)
            }
        } else {
            content
        }
    }
}

/// Frosted glass that fades out downwards, so content melts into it while scrolling.
struct ProgressiveBlur: View {
    var body: some View {
        Rectangle().fill(.ultraThinMaterial)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55),
                                         .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }
}

private struct BlurPage: ViewModifier {
    let amount: Double
    func body(content: Content) -> some View {
        content.blur(radius: amount * 18).opacity(1 - amount).scaleEffect(1 - amount * 0.05)
    }
}

extension AnyTransition {
    static var blurPage: AnyTransition { .modifier(active: BlurPage(amount: 1), identity: BlurPage(amount: 0)) }
}

/// Small shrink on touch.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(M3.Motion.spatialFast, value: configuration.isPressed)
    }
}

/// Card with separate top and bottom corner radii, for stacked groups.
private struct Segment: Shape {
    let top, bottom: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + top, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: top)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: bottom)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: bottom)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: top)
        p.closeSubpath()
        return p
    }
}

extension View {
    func segment(height: CGFloat, top: CGFloat, bottom: CGFloat) -> some View {
        self.font(.system(size: 13, weight: .medium))
            .padding(.horizontal, M3.Space.l)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundColor(M3.Color.onSurface)
            .background(Segment(top: top, bottom: bottom).fill(M3.Color.card))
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

/// Left column of categories: icon pill with the label underneath.
struct CategoryRail: View {
    let items: [(String, String)]
    @Binding var selection: Int
    @Namespace var pill

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: M3.Space.m) {
                ForEach(items.indices, id: \.self) { i in
                    Button { withAnimation(M3.Motion.spatialDefault) { selection = i } } label: {
                        VStack(spacing: M3.Space.xs) {
                            Image(systemName: items[i].1).font(.system(size: 17))
                                .frame(width: 44, height: 28)
                                .background {
                                    if selection == i {
                                        Capsule().fill(M3.Color.primaryContainer).matchedGeometryEffect(id: "pill", in: pill)
                                    }
                                }
                            Text(items[i].0).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundColor(M3.Color.onSurface)
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityAddTraits(selection == i ? .isSelected : [])
                    .scrollBlur()
                }
            }
            .padding(.vertical, M3.Space.s)
        }
        .frame(width: 84)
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
