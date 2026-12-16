import SwiftUI
import UIKit

/// The colours of the paper and ink look, one value per role for light and dark mode.
enum Palette {
    struct RGB: Equatable {
        let red: Double, green: Double, blue: Double

        init(_ hex: UInt32) {
            red = Double((hex >> 16) & 0xFF) / 255
            green = Double((hex >> 8) & 0xFF) / 255
            blue = Double(hex & 0xFF) / 255
        }
    }

    enum Role: CaseIterable {
        /// The background of every screen.
        case paper
        /// The faint dot grid on the paper.
        case dot
        /// The empty part of a meter or track.
        case track
        /// Text, icons and filled buttons.
        case ink
        /// Second-line text: details, counts, footers.
        case secondary
        /// The one floating card, for what moves (the speed).
        case card
        /// The card's edge in dark mode, where a shadow doesn't show.
        case cardEdge
        /// The dot for what's live, like sharing or a connected device.
        case live
        /// Remove and other actions that can't be undone.
        case danger
    }

    static func color(_ role: Role, dark: Bool, highContrast: Bool = false) -> RGB {
        if highContrast, role == .secondary { return dark ? RGB(0xB8B7B1) : RGB(0x4A4945) }
        return dark ? darkValue(role) : lightValue(role)
    }

    private static func lightValue(_ role: Role) -> RGB {
        switch role {
        case .paper: RGB(0xFAFAF7)
        case .dot: RGB(0xE6E5DF)
        case .track: RGB(0xE6E5DF)
        case .ink: RGB(0x141413)
        case .secondary: RGB(0x676661)
        case .card: RGB(0xFFFFFF)
        case .cardEdge: RGB(0xFFFFFF)
        case .live: RGB(0xE5432F)
        case .danger: RGB(0xB3261E)
        }
    }

    private static func darkValue(_ role: Role) -> RGB {
        switch role {
        case .paper: RGB(0x0E0E0D)
        case .dot: RGB(0x262624)
        case .track: RGB(0x3F3F3C)
        case .ink: RGB(0xF2F1EC)
        case .secondary: RGB(0xA3A29C)
        case .card: RGB(0x1A1A19)
        case .cardEdge: RGB(0x2C2C2A)
        case .live: RGB(0xFF5A43)
        case .danger: RGB(0xFF7A6E)
        }
    }
}

/// The paper and ink look as SwiftUI colours and modifiers.
enum Theme {
    static let paper = color(.paper)
    static let dot = color(.dot)
    static let track = color(.track)
    static let ink = color(.ink)
    static let secondary = color(.secondary)
    static let card = color(.card)
    static let cardEdge = color(.cardEdge)
    static let live = color(.live)
    static let danger = color(.danger)

    /// A colour that follows the iPhone's appearance and its Increase Contrast setting.
    static func color(_ role: Palette.Role) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = Palette.color(role, dark: traits.userInterfaceStyle == .dark,
                                    highContrast: traits.accessibilityContrast == .high)
            return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        })
    }

    /// The gap between the dots of the grid, in points.
    static let dotSpacing: CGFloat = 16

    /// A box on the paper for what's typed or copied, and for a warning: the card's colour
    /// with a thin edge in the secondary colour. No shadow.
    static var box: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(card)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(secondary, lineWidth: 1)
            }
    }
}

/// A capsule with Apple's continuous (G2) corners: no curvature jump where the
/// straight edge meets the rounded end. Use this instead of `Capsule` for
/// buttons, pills and lines.
struct ContinuousCapsule: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let inset = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard inset.width > 0, inset.height > 0 else { return Path() }
        let radius = min(inset.width, inset.height) / 2
        return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: inset)
    }

    func inset(by amount: CGFloat) -> ContinuousCapsule {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// The dot grid, one row of dots taller than the view.
struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing = Theme.dotSpacing
            let columns = max(Int(size.width / spacing), 1)
            let left = (size.width - CGFloat(max(columns - 1, 0)) * spacing) / 2
            var dots = Path()
            var y = spacing / 2
            while y < size.height + spacing {
                for column in 0..<columns {
                    dots.addEllipse(in: CGRect(
                        x: left + CGFloat(column) * spacing - 1,
                        y: y - 1,
                        width: 2,
                        height: 2
                    ))
                }
                y += spacing
            }
            context.fill(dots, with: .color(Theme.dot))
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension View {
    /// Paper behind a screen that doesn't scroll, with the dot grid if `dots`.
    func paperBackground(dots: Bool = true) -> some View {
        background {
            ZStack {
                Theme.paper
                if dots { DotGrid() }
            }
            .ignoresSafeArea()
        }
    }

    /// A `List` on paper: the list's own background goes and the dot grid shows through.
    func paperList(dots: Bool = true) -> some View {
        scrollContentBackground(.hidden)
            .background {
                ZStack(alignment: .top) {
                    Theme.paper
                    if dots { DotGrid() }
                }
                .ignoresSafeArea()
            }
    }

    /// A row of a `paperList`: no cell background, no separators.
    func paperRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listSectionSeparator(.hidden)
    }

    /// The floating card: a shadow in light mode, a thin edge in dark mode.
    func liveCard() -> some View {
        modifier(LiveCard())
    }

    /// The small spaced-out label in capitals, like LANYARD on top of a screen.
    func monoCaps() -> some View {
        font(.system(.caption, design: .monospaced))
            .tracking(2)
            .textCase(.uppercase)
            .foregroundStyle(Theme.secondary)
    }
}

private struct LiveCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 18)
            .padding(.horizontal, 20)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.08), radius: 15, y: 10)
            }
            .overlay {
                if scheme == .dark {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Theme.cardEdge, lineWidth: 1)
                }
            }
    }
}

// MARK: - Paper typography and rows

/// A screen's large light title, the first row of its list.
struct PaperTitle: View {
    let title: String
    var live: Bool = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 52

    init(_ title: String, live: Bool = false) {
        self.title = title
        self.live = live
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: size, weight: .light))
                .tracking(-1.2)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityAddTraits(.isHeader)
            if live {
                Circle()
                    .fill(Theme.live)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
            }
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 8, trailing: 20))
        .paperRow()
    }
}

/// The large light title used in headers and pushed screens.
struct BigTitle: View {
    let title: String
    var live: Bool = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 52

    init(_ title: String, live: Bool = false) {
        self.title = title
        self.live = live
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: size, weight: .light))
                .tracking(-1.2)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityAddTraits(.isHeader)
            if live {
                Circle()
                    .fill(Theme.live)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The dash in front of a row's title.
struct DashMark: View {
    var space = false

    var body: some View {
        Text(verbatim: "–")
            .foregroundStyle(Theme.secondary)
            .accessibilityHidden(true)
            .padding(.trailing, space ? 4 : 0)
    }
}

/// A row's title after a dash in the secondary colour, with an optional short note underneath.
struct DashLabel: View {
    let title: String
    var note: String?

    init(_ title: String, note: String? = nil) {
        self.title = title
        self.note = note
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            DashMark()
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(Theme.ink)
                if let note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// What a row opens, shown by a quiet mark at its end.
enum RowMark {
    case page, sheet, link, share

    var symbol: String {
        switch self {
        case .page: "chevron.right"
        case .sheet: "chevron.up"
        case .link: "arrow.up.right"
        case .share: "square.and.arrow.up"
        }
    }
}

struct RowMarkView: View {
    let mark: RowMark

    var body: some View {
        Image(systemName: mark.symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.secondary)
            .accessibilityHidden(true)
    }
}

extension View {
    func rowMark(_ mark: RowMark) -> some View {
        HStack(spacing: 8) {
            self.frame(maxWidth: .infinity, alignment: .leading)
            RowMarkView(mark: mark)
        }
        .contentShape(.rect)
    }
}

/// A section's title in ink, with an (i) when the section has help behind it.
struct PaperHeader: View {
    let title: String
    var help: Binding<Bool>?
    var id: String = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let help {
                Button {
                    withAnimation(PaperMotion.change(reduceMotion: reduceMotion)) { help.wrappedValue.toggle() }
                } label: {
                    Image(systemName: help.wrappedValue ? "info.circle.fill" : "info.circle")
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("About \(title)")
                .accessibilityValue(help.wrappedValue ? "Shown" : "Hidden")
                .accessibilityIdentifier("\(id).info")
            }
        }
        .textCase(nil)
        .padding(.top, 8)
    }
}

/// Help text in the secondary colour, shown under a section's title once its (i) is tapped.
struct PaperHelp: View {
    let text: String
    let id: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
            .paperRow()
    }
}

/// The one ease every change on these screens uses.
enum PaperMotion {
    static let change: Animation = .easeInOut(duration: 0.25)

    static func change(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : change
    }
}

extension View {
    /// The bar of a paper screen: no visible title (the list's `PaperTitle` shows it), on paper.
    func paperNavigationBar(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                }
            }
            .paperBar()
    }

    /// A navigation bar of plain paper, without the dots.
    func paperBar() -> some View {
        toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// A circular icon button for sheet and pushed-screen toolbars.
struct CircleIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void
    @ScaledMetric(relativeTo: .title3) private var size: CGFloat = 44

    init(_ systemName: String, label: String, action: @escaping () -> Void) {
        self.systemName = systemName
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.card))
                .overlay(Circle().strokeBorder(Theme.secondary.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Formatting

/// Small formatting helpers shared by the views.
enum Fmt {
    /// "0 bytes" for nothing, not "Zero KB", so a column of numbers stays numbers.
    static func bytes(_ count: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter.string(fromByteCount: Int64(clamping: count))
    }

    /// Speed as a person reads it: Mbit/s, kbit/s and bit/s, from bytes per second.
    static func speed(_ bytesPerSecond: Double, locale: Locale = .current) -> String {
        func number(_ value: Double, digits: Int) -> String {
            value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
        }
        let bps = max(0, bytesPerSecond) * 8
        switch bps {
        case 1e6...: return "\(number(bps / 1e6, digits: 1)) Mbit/s"
        case 1e3...: return "\(number(bps / 1e3, digits: 0)) kbit/s"
        default: return "\(number(bps, digits: 0)) bit/s"
        }
    }

    /// How long ago the last handshake was. Whole minutes, like Tether.
    static func handshake(_ unix: Int64) -> String {
        guard unix > 0 else { return "Never" }
        let seconds = max(0, Int(Date().timeIntervalSince1970) - Int(unix))
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(seconds / 60) min ago" }
        if seconds < 86400 { return "\(seconds / 3600)h ago" }
        return "\(seconds / 86400)d ago"
    }
}
