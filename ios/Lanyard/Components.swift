import SwiftUI
import UIKit

// MARK: - Buttons

/// The one filled button of a page: paper text on an ink capsule.
struct InkCapsuleButtonStyle: ButtonStyle {
    var dimmed = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.paper)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.vertical, 4)
            .padding(.horizontal, 20)
            .background(dimmed ? Theme.secondary : Theme.ink, in: ContinuousCapsule())
            .contentShape(ContinuousCapsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The secondary capsule: ink text on paper inside an ink outline.
struct InkOutlineButtonStyle: ButtonStyle {
    var dimmed = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(dimmed ? Theme.secondary : Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.vertical, 2)
            .padding(.horizontal, 16)
            .overlay {
                ContinuousCapsule().strokeBorder(dimmed ? Theme.secondary : Theme.ink, lineWidth: 1.5)
            }
            .contentShape(ContinuousCapsule())
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

// MARK: - Boxes, warnings and inputs

/// A warning or note in a paper box.
struct WarningBox: View {
    let title: String?
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    init(_ text: String, title: String? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.text = text
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button {
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.subheadline)
                        .underline()
                        .foregroundStyle(Theme.ink)
                        .frame(minHeight: 32, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Theme.box }
    }
}

/// A labelled text field in a paper box.
struct InputField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var disabled: Bool = false
    var capitalize: Bool = false

    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityHidden(true)
            let autocapitalization: TextInputAutocapitalization = capitalize ? .words : .never
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(Theme.secondary))
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled(true)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background { Theme.box }
                .overlay {
                    if focused {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Theme.ink, lineWidth: 1.5)
                    }
                }
                .disabled(disabled)
                .opacity(disabled ? 0.5 : 1)
                .accessibilityLabel(title)
        }
    }
}

// MARK: - Copying

/// Copies `text` and turns its icon into a tick for a moment.
struct CopyButton: View {
    let text: String
    let label: String
    var fill: Color = Theme.card
    @State private var ticked = false
    @State private var reset: Task<Void, Never>?

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            ticked = true
            reset?.cancel()
            reset = Task {
                guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                ticked = false
            }
        } label: {
            Image(systemName: ticked ? "checkmark" : "doc.on.doc")
                .font(.body.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .animation(.easeInOut(duration: 0.2), value: ticked)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .accessibilityLabel(label)
        .accessibilityValue(ticked ? "Copied" : "")
    }
}

/// A boxed address with a copy button, like Tether's server and port rows.
struct CopyRow: View {
    let title: String
    let value: String
    var caption: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(caption ?? title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .accessibilityHidden(true)
                Text(value)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(title)
                    .accessibilityValue(value)
            }
            CopyButton(text: value, label: "Copy \(title)", fill: Theme.card)
        }
        .padding(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 6))
        .background { Theme.box }
    }
}

// MARK: - Steps

enum StepMarkLook: Equatable {
    case done, current, waiting, later
}

/// A step's mark: a paper tick on ink when done, the number in an ink ring for the current
/// step, and a secondary ring for later steps.
struct StepMark: View {
    let number: Int
    let look: StepMarkLook

    var body: some View {
        ZStack {
            switch look {
            case .done:
                ZStack {
                    Circle().fill(Theme.ink)
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.paper)
                }
            case .current:
                ZStack {
                    Circle().strokeBorder(Theme.ink, lineWidth: 1.5)
                    Text("\(number)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
            case .waiting:
                ZStack {
                    Circle().strokeBorder(Theme.ink, lineWidth: 1.5)
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                }
            case .later:
                ZStack {
                    Circle().strokeBorder(Theme.secondary, lineWidth: 1.5)
                    Text("\(number)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// One step on the line: its mark, title and content, with a line down to the next step.
struct StepRow<Content: View>: View {
    let number: Int
    let mark: StepMarkLook
    let lineDone: Bool?
    let title: String
    let content: Content
    @ScaledMetric(relativeTo: .headline) private var markSize: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(number: Int, mark: StepMarkLook, lineDone: Bool? = nil, title: String, @ViewBuilder content: () -> Content) {
        self.number = number
        self.mark = mark
        self.lineDone = lineDone
        self.title = title
        self.content = content()
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                StepMark(number: number, look: mark)
                    .frame(width: markSize, height: markSize)
                text
            }
            .padding(.bottom, lineDone == nil ? 0 : 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 0) {
                    StepMark(number: number, look: mark)
                        .frame(width: markSize, height: markSize)
                    if let lineDone {
                        ContinuousCapsule()
                            .fill(lineDone ? Theme.ink : Theme.secondary.opacity(0.3))
                            .frame(width: 2)
                            .frame(maxHeight: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: markSize + 4)
                text
                    .padding(.top, 4)
                    .padding(.bottom, lineDone == nil ? 0 : 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title3)
                .foregroundStyle(mark == .later ? Theme.secondary : Theme.ink)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

// MARK: - Speed card

/// Download in ink and upload in the secondary colour, the numbers rolling to each new value.
struct SpeedRow: View {
    let down: Double
    let up: Double
    @Environment(\.dynamicTypeSize) private var textSize

    private var layout: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        layout {
            speed("arrow.down", down, label: "Download")
                .foregroundStyle(Theme.ink)
            speed("arrow.up", up, label: "Upload")
                .foregroundStyle(Theme.secondary)
        }
        .animation(.snappy(duration: 0.3), value: [down, up])
        .accessibilityElement(children: .contain)
    }

    /// "↓ 3.2" big, with "Mbit/s" small and secondary after it.
    private func speed(_ symbol: String, _ bytesPerSecond: Double, label: String) -> some View {
        let text = Fmt.speed(bytesPerSecond)
        let space = text.lastIndex(of: " ") ?? text.endIndex
        let number = String(text[..<space])
        let unit = space < text.endIndex ? String(text[space...]) : ""
        return Text("\(Text(Image(systemName: symbol)).font(.title2)) \(number)\(Text(unit).font(.subheadline.weight(.regular)).foregroundStyle(Theme.secondary))")
            .font(.title.weight(.medium).monospacedDigit())
            .contentTransition(.numericText(value: bytesPerSecond))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: textSize.isAccessibilitySize ? nil : .infinity, alignment: .leading)
            .accessibilityLabel("\(label) \(text)")
    }
}

/// The last 30 seconds as one ink line for download, upload as faint dots, and a red dot
/// at now on the download line.
struct SpeedHistoryGraph: View {
    let down: [Double]
    let up: [Double]
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .caption) private var scaledHeight: CGFloat = 104

    private var peak: Double { max(down.max() ?? 0, up.max() ?? 0) }
    /// The speed at the top of the chart: the peak with room above it, and at least 1 kbit/s.
    private var top: Double { max(125, peak) * 1.15 }

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geometry in
                let size = geometry.size
                let downPoints = SpeedCurve.points(values: down, top: top, size: size)
                let upPoints = SpeedCurve.points(values: up, top: top, size: size)
                ZStack(alignment: .topLeading) {
                    DotLineShape(points: upPoints)
                        .fill(Theme.secondary)
                    SpeedLineShape(points: downPoints)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    if let last = downPoints.last {
                        LiveDot()
                            .position(last)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
            }
            .frame(height: min(scaledHeight, 160))
            footer
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Speed history, last 30 seconds")
        .accessibilityValue("Peak download \(Fmt.speed(down.max() ?? 0)), peak upload \(Fmt.speed(up.max() ?? 0))")
    }

    @ViewBuilder private var footer: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("Peak ") + Text(Fmt.speed(peak))
                Text("30 s")
            }
            .monoCaps()
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text("Peak ") + Text(Fmt.speed(peak))
                Spacer(minLength: 8)
                Text("30 s")
            }
            .monoCaps()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The red dot at now: a solid dot in a faint ring.
private struct LiveDot: View {
    var body: some View {
        ZStack {
            Circle().fill(Theme.live.opacity(0.16)).frame(width: 18, height: 18)
            Circle().fill(Theme.live).frame(width: 8, height: 8)
        }
    }
}

private struct SpeedLineShape: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        SpeedCurve.path(through: points)
    }
}

private struct DotLineShape: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for dot in SpeedCurve.dots(through: points) {
            path.addEllipse(in: CGRect(x: dot.x - 0.8, y: dot.y - 0.8, width: 1.6, height: 1.6))
        }
        return path
    }
}

/// G2-continuous natural cubic spline for the speed chart: the curve, its slope and its
/// curvature are continuous at every point, like the smooth curves in Apple's charts.
enum SpeedCurve {
    struct Segment {
        let control1: CGPoint
        let control2: CGPoint
        let to: CGPoint
    }

    static func points(values: [Double], top: Double, size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let last = values.count - 1
        let scale = max(top, 0.0001)
        return values.enumerated().map { index, value in
            let x = size.width * CGFloat(index) / CGFloat(last)
            let fraction = CGFloat(max(0, min(1, value / scale)))
            return CGPoint(x: x, y: size.height - size.height * fraction)
        }
    }

    static func curve(through points: [CGPoint]) -> [Segment] {
        guard points.count > 1 else { return [] }
        let n = points.count
        if n == 2 {
            let third = (points[1].x - points[0].x) / 3
            return [Segment(
                control1: CGPoint(x: points[0].x + third, y: points[0].y),
                control2: CGPoint(x: points[1].x - third, y: points[1].y),
                to: points[1]
            )]
        }

        // Solve the natural cubic spline's tridiagonal system for the second
        // derivatives at each point. The endpoints are free (zero curvature).
        let h = (0..<n - 1).map { points[$0 + 1].x - points[$0].x }
        guard h.allSatisfy({ $0 > 0 }) else { return [] }
        var lower = [CGFloat](repeating: 0, count: n)
        var diagonal = [CGFloat](repeating: 1, count: n)
        var upper = [CGFloat](repeating: 0, count: n)
        var rhs = [CGFloat](repeating: 0, count: n)
        for i in 1..<n - 1 {
            lower[i] = h[i - 1]
            diagonal[i] = 2 * (h[i - 1] + h[i])
            upper[i] = h[i]
            rhs[i] = 6 * ((points[i + 1].y - points[i].y) / h[i]
                - (points[i].y - points[i - 1].y) / h[i - 1])
        }

        // Thomas algorithm.
        var cPrime = [CGFloat](repeating: 0, count: n)
        var dPrime = [CGFloat](repeating: 0, count: n)
        cPrime[0] = upper[0] / diagonal[0]
        dPrime[0] = rhs[0] / diagonal[0]
        for i in 1..<n {
            let denominator = diagonal[i] - lower[i] * cPrime[i - 1]
            cPrime[i] = upper[i] / denominator
            dPrime[i] = (rhs[i] - lower[i] * dPrime[i - 1]) / denominator
        }
        var second = [CGFloat](repeating: 0, count: n)
        second[n - 1] = dPrime[n - 1]
        for i in stride(from: n - 2, through: 0, by: -1) {
            second[i] = dPrime[i] - cPrime[i] * second[i + 1]
        }

        return (0..<n - 1).map { i in
            let from = points[i], to = points[i + 1]
            let hi = h[i]
            let slope = (to.y - from.y) / hi
            let startTangent = slope - hi * (2 * second[i] + second[i + 1]) / 6
            let endTangent = slope + hi * (second[i] + 2 * second[i + 1]) / 6
            let third = hi / 3
            return Segment(
                control1: CGPoint(x: from.x + third, y: from.y + startTangent * third),
                control2: CGPoint(x: to.x - third, y: to.y - endTangent * third),
                to: to
            )
        }
    }

    static func path(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for segment in curve(through: points) {
            path.addCurve(to: segment.to, control1: segment.control1, control2: segment.control2)
        }
        return path
    }

    /// Upload dots every half step along the smoothed curve.
    static func dots(through points: [CGPoint]) -> [CGPoint] {
        guard points.count > 1 else { return points }
        let segments = curve(through: points)
        var dots: [CGPoint] = []
        for (index, segment) in segments.enumerated() {
            let from = points[index]
            for u in [CGFloat(0), CGFloat(0.5)] {
                let v = 1 - u
                let x = v * v * v * from.x + 3 * v * v * u * segment.control1.x + 3 * v * u * u * segment.control2.x + u * u * u * segment.to.x
                let y = v * v * v * from.y + 3 * v * v * u * segment.control1.y + 3 * v * u * u * segment.control2.y + u * u * u * segment.to.y
                dots.append(CGPoint(x: x, y: y))
            }
        }
        if let last = points.last { dots.append(last) }
        return dots
    }
}

// MARK: - Config box

/// A horizontally scrollable monospaced config inside a paper box.
struct ConfigBox: View {
    let text: String

    var body: some View {
        ScrollView(.horizontal) {
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
                .padding(12)
                .fixedSize(horizontal: true, vertical: true)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Theme.box }
    }
}
