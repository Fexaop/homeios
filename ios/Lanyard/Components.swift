import SwiftUI
import UIKit

// MARK: - Desktop chrome

/// The thin macOS-style menu bar at the top of the desktop.
struct MenuBar: View {
    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "apple.logo")
                .font(.system(size: 12, weight: .medium))
            Text("Lanyard")
                .font(.system(size: 12, weight: .bold))
                .padding(.leading, 10)
            Text("Share")
                .font(.system(size: 12, weight: .medium))
                .padding(.leading, 14)
            Text("Window")
                .font(.system(size: 12, weight: .medium))
                .padding(.leading, 12)
            Spacer(minLength: 6)
            Image(systemName: "wifi")
                .font(.system(size: 11, weight: .semibold))
            TimelineView(.periodic(from: .now, by: 20)) { context in
                Text(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .padding(.leading, 10)
            }
        }
        .foregroundStyle(Color.white.opacity(0.92))
        .shadow(color: Color.black.opacity(0.35), radius: 2, x: 0, y: 1)
    }
}

/// The window's title bar with the three traffic lights.
struct TitleBar: View {
    let title: String

    var body: some View {
        ZStack {
            HStack(spacing: 7) {
                Circle().fill(Color.lRed).frame(width: 11, height: 11)
                Circle().fill(Color.lYellow).frame(width: 11, height: 11)
                Circle().fill(Color.lGreen).frame(width: 11, height: 11)
                Spacer()
            }
            .padding(.horizontal, 13)
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.lDim)
                .lineLimit(1)
        }
        .frame(height: 34)
        .background(Color.white.opacity(0.03))
    }
}

/// The window's left sidebar: three sections and a live indicator.
struct Sidebar: View {
    @Binding var tab: Tab
    let running: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Tab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 15)
                        Text(item.title)
                            .font(.system(size: 11.5, weight: .medium))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(tab == item ? Color.lInk : Color.lDim)
                    .padding(.horizontal, 7)
                    .frame(height: 29)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(tab == item ? Color.lAccent.opacity(0.22) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(tab == item ? Color.lAccent.opacity(0.5) : Color.clear, lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 8)
            HStack(spacing: 5) {
                Circle()
                    .fill(running ? Color.lGreen : Color.lFaint.opacity(0.6))
                    .frame(width: 7, height: 7)
                Text(running ? "Live" : "Idle")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(running ? Color.lGreen : Color.lFaint)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 7)
        .padding(.top, 10)
        .frame(width: 106)
        .background(Color.lSidebar)
    }
}

/// The mini dock under the window.
struct Dock: View {
    @Binding var tab: Tab

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Tab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(colors: item.tint, startPoint: .top, endPoint: .bottom)
                            )
                            .frame(width: 38, height: 38)
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }
                    .overlay(alignment: .bottom) {
                        Circle()
                            .fill(Color.white.opacity(0.9))
                            .frame(width: 4, height: 4)
                            .offset(y: 5)
                            .opacity(tab == item ? 1 : 0)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(Color.white.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
    }
}

// MARK: - Building blocks

/// A rounded panel with an optional small uppercase heading.
struct Panel<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let title = title {
                Text(title.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.lFaint)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.lPanel))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.lStroke, lineWidth: 1)
        )
    }
}

/// An inline warning or error message with an optional action button.
struct Banner: View {
    let text: String
    var color: Color = .lRed
    var icon: String = "exclamationmark.triangle.fill"
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.lInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle = actionTitle, let action = action {
                    Button(actionTitle, action: action)
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color.opacity(0.13)))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(color.opacity(0.35), lineWidth: 1)
        )
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = .lAccent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(configuration.isPressed ? 0.72 : 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.lInk)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.15 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.lStroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// A labelled monospaced text field in the dark theme.
struct InputField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var disabled: Bool = false
    var capitalize: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.lDim)
            let autocapitalization: TextInputAutocapitalization = capitalize ? .words : .never
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled(true)
                .font(.system(size: 14, design: .monospaced))
                .foregroundStyle(Color.lInk)
                .tint(Color.lAccent)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.25)))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.lStroke, lineWidth: 1)
                )
                .disabled(disabled)
                .opacity(disabled ? 0.55 : 1)
        }
    }
}

/// The header of a sheet: bold title on the left, round close button on the right.
struct SheetHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.lInk)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.lDim)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

/// A tappable row that copies its value to the clipboard.
struct CopyRow: View {
    let icon: String
    let title: String
    let value: String

    @State private var copied = false

    var body: some View {
        Button(action: copy) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.lAccent)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.lInk)
                    Text(value)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Color.lDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(copied ? Color.lGreen : Color.lFaint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.045)))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy \(title): \(value)")
    }

    private func copy() {
        UIPasteboard.general.string = value
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            copied = false
        }
    }
}

struct StepRow: View {
    let number: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Text(number)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.lAccent.opacity(0.85)))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Color.lDim)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

struct InfoLine: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.lAccent)
                .frame(width: 18)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.lInk)
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.lDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct SpeedStat: View {
    let title: String
    let value: String
    let total: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.lFaint)
            }
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.lInk)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(total) total")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(Color.lDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Sparkline

struct Sparkline: Shape {
    let values: [Double]
    let peak: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = Self.points(values: values, peak: peak, in: rect)
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }

    static func points(values: [Double], peak: Double, in rect: CGRect) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let top = max(peak, 0.0001)
        let last = values.count - 1
        var points: [CGPoint] = []
        points.reserveCapacity(values.count)
        for (index, value) in values.enumerated() {
            let x = rect.minX + rect.width * CGFloat(index) / CGFloat(last)
            let fraction = CGFloat(max(0, min(1, value / top)))
            let y = rect.maxY - rect.height * fraction
            points.append(CGPoint(x: x, y: y))
        }
        return points
    }
}

struct SparklineFill: Shape {
    let values: [Double]
    let peak: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points = Sparkline.points(values: values, peak: peak, in: rect)
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: CGPoint(x: first.x, y: rect.maxY))
        for point in points {
            path.addLine(to: point)
        }
        path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
