import SwiftUI

/// Pill that morphs to a squircle while pressed.
struct M3ButtonStyle: ButtonStyle {
    var container = M3.Color.primary
    var content = M3.Color.onPrimary
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(M3.TypeScale.titleMedium)
            .padding(.horizontal, M3.Space.xl)
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundColor(content)
            .background(RoundedRectangle(cornerRadius: configuration.isPressed ? M3.Shape.medium : height / 2,
                                         style: .continuous).fill(container))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(M3.Motion.spatialFast, value: configuration.isPressed)
    }
}

/// Connected button group: the selected segment becomes fully round.
struct M3ButtonGroup: View {
    let options: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let on = i == selection
                Button { withAnimation(M3.Motion.spatialFast) { selection = i } } label: {
                    Text(options[i])
                        .font(M3.TypeScale.labelLarge)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .foregroundColor(on ? M3.Color.onPrimary : M3.Color.onSecondaryContainer)
                        .background(RoundedRectangle(cornerRadius: on ? 20 : M3.Shape.small, style: .continuous)
                            .fill(on ? M3.Color.primary : M3.Color.secondaryContainer))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct M3WavyProgress: View {
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let phase = timeline.date.timeIntervalSinceReferenceDate * 6
                let end: CGFloat = max(2, (size.width - 4) * CGFloat(min(max(value, 0), 1)))
                let amplitude: CGFloat = reduceMotion ? 0 : 3
                let style = StrokeStyle(lineWidth: 4, lineCap: .round)
                var wave = Path()
                for x in stride(from: CGFloat(2), through: end, by: 2) {
                    let y = size.height / 2 + amplitude * CGFloat(sin(Double(x) / 40 * 2 * .pi - phase))
                    if x == 2 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(wave, with: .color(M3.Color.primary), style: style)
                if end + 8 < size.width - 2 {
                    var track = Path()
                    track.move(to: CGPoint(x: end + 8, y: size.height / 2))
                    track.addLine(to: CGPoint(x: size.width - 2, y: size.height / 2))
                    context.stroke(track, with: .color(M3.Color.secondaryContainer), style: style)
                }
            }
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}
