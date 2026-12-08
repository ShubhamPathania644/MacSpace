import AppKit
import SwiftUI

// MARK: - Page structure

/// Scrollable page body with an optional sticky selection bar at the bottom.
struct Page<Content: View, Bar: View>: View {
    @ViewBuilder var content: () -> Content
    @ViewBuilder var bar: () -> Bar

    var body: some View {
        // The bar sits below the scroll view instead of in `.safeAreaInset`: on macOS a bottom
        // safe-area inset on a ScrollView stops clicks from reaching the buttons inside it.
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content() }
                    .padding(.horizontal, 36)
                    .padding(.top, 30)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 1240, alignment: .leading)
                    .frame(maxWidth: .infinity)
            }
            bar()
        }
    }
}

extension Page where Bar == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
        self.bar = { EmptyView() }
    }
}

struct PageHeader<Action: View>: View {
    let eyebrow: String
    let title: String
    let description: String
    @ViewBuilder var action: () -> Action

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(eyebrow.uppercased())
                    .font(.ui(11, .medium)).tracking(0.5)
                    .foregroundStyle(Theme.mutedForeground)
                Text(title)
                    .font(.ui(26, .semibold))
                    .foregroundStyle(Theme.foreground)
                Text(description)
                    .font(.ui(13.5))
                    .foregroundStyle(Theme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 640, alignment: .leading)
            }
            Spacer(minLength: 0)
            action()
        }
        .padding(.bottom, 26)
    }
}

extension PageHeader where Action == EmptyView {
    init(eyebrow: String, title: String, description: String) {
        self.init(eyebrow: eyebrow, title: title, description: description) { EmptyView() }
    }
}

struct SectionHeader<Action: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var action: () -> Action

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.ui(13, .semibold)).foregroundStyle(Theme.foreground)
                if let detail {
                    Text(detail).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                }
            }
            Spacer(minLength: 8)
            action()
        }
        .padding(.bottom, 14)
    }
}

extension SectionHeader where Action == EmptyView {
    init(title: String, detail: String? = nil) {
        self.init(title: title, detail: detail) { EmptyView() }
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
    }
}

/// Table container: a card with a header row and divided rows.
struct TableCard<Header: View, Rows: View>: View {
    @ViewBuilder var header: () -> Header
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        VStack(spacing: 0) {
            header()
                .font(.ui(11, .medium))
                .foregroundStyle(Theme.mutedForeground)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background(Theme.muted.opacity(0.6))
            Divider().overlay(Theme.border)
            LazyVStack(spacing: 0) { rows() }
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
    }
}

struct RowDivider: View {
    var body: some View { Rectangle().fill(Theme.border.opacity(0.7)).frame(height: 1) }
}

/// Bottom bar summarising a selection, with the primary action.
struct SelectionBar: View {
    let text: String
    let buttonTitle: String
    var icon = "eye"
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            Text(text).font(.ui(13)).foregroundStyle(Theme.mutedForeground)
            Spacer()
            Button(action: action) { Label(buttonTitle, systemImage: icon) }
                .buttonStyle(.primary)
                .disabled(!enabled)
        }
        .padding(.horizontal, 36)
        .padding(.vertical, 12)
        .background(Theme.card)
        .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
    }
}

// MARK: - Controls

struct DSButtonStyle: ButtonStyle {
    enum Kind { case primary, outline, ghost, destructive }
    let kind: Kind
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, kind: kind, compact: compact)
    }

    private struct StyledButton: View {
        let configuration: Configuration
        let kind: Kind
        let compact: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.ui(compact ? 12 : 13, .medium))
                .lineLimit(1)
                .padding(.horizontal, compact ? 9 : 14)
                .frame(height: compact ? 28 : 34)
                .foregroundStyle(foreground)
                .background(RoundedRectangle(cornerRadius: 6).fill(background))
                .overlay {
                    if kind == .outline {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.border, lineWidth: 1)
                    }
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }

        private var foreground: Color {
            switch kind {
            case .primary: return Theme.primaryForeground
            case .destructive: return .white
            case .outline, .ghost: return Theme.foreground
            }
        }

        private var background: Color {
            switch kind {
            case .primary: return hovering && isEnabled ? Theme.primary.opacity(0.9) : Theme.primary
            case .destructive: return Theme.destructive
            case .outline: return hovering && isEnabled ? Theme.accent : Theme.card
            case .ghost: return hovering && isEnabled ? Theme.accent.opacity(0.8) : .clear
            }
        }
    }
}

extension ButtonStyle where Self == DSButtonStyle {
    static var primary: DSButtonStyle { DSButtonStyle(kind: .primary) }
    static var outline: DSButtonStyle { DSButtonStyle(kind: .outline) }
    static var ghost: DSButtonStyle { DSButtonStyle(kind: .ghost) }
    static var destructive: DSButtonStyle { DSButtonStyle(kind: .destructive) }
    static var ghostCompact: DSButtonStyle { DSButtonStyle(kind: .ghost, compact: true) }
    static var outlineCompact: DSButtonStyle { DSButtonStyle(kind: .outline, compact: true) }
}

/// Square icon button used in table rows and the header.
struct IconButton: View {
    let symbol: String
    var help: String = ""
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.ui(13))
                .frame(width: 28, height: 28)
                .foregroundStyle(Theme.mutedForeground)
                .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Theme.accent : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

struct SafetyBadge: View {
    let safety: SafetyLevel

    var body: some View {
        let color = Theme.color(for: safety)
        HStack(spacing: 5) {
            Image(systemName: safety.symbol).font(.ui(10, .semibold))
            Text(safety.rawValue).lineLimit(1)
        }
        .font(.ui(11, .medium))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        .background(RoundedRectangle(cornerRadius: 4).fill(color.opacity(0.1)))
        .fixedSize()
    }
}

struct SearchField: View {
    @Binding var text: String
    var placeholder = "Search"

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.ui(12)).foregroundStyle(Theme.mutedForeground)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.ui(13))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.mutedForeground)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.input, lineWidth: 1))
    }
}

/// A design-styled drop-down (native menu underneath).
struct FilterMenu: View {
    @Binding var selection: String
    let options: [String]
    var width: CGFloat = 170

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    if option == selection { Label(option, systemImage: "checkmark") } else { Text(option) }
                }
            }
        } label: {
            HStack {
                Text(selection).font(.ui(13)).foregroundStyle(Theme.foreground).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.ui(10)).foregroundStyle(Theme.mutedForeground)
            }
            .padding(.horizontal, 10)
            .frame(width: width, height: 34)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.input, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct CheckBox: View {
    let isOn: Bool
    var disabled = false
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(isOn ? Theme.primary : Theme.card)
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(isOn ? Theme.primary : Theme.border, lineWidth: 1)
                if isOn {
                    Image(systemName: "checkmark").font(.ui(9, .bold)).foregroundStyle(Theme.primaryForeground)
                }
            }
            .frame(width: 16, height: 16)
            .opacity(disabled ? 0.35 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - Feedback

struct InfoBanner: View {
    var icon = "info.circle"
    let text: Text
    var tint: Color = Theme.primary

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.ui(13)).foregroundStyle(tint).padding(.top, 1)
            text.font(.ui(13)).foregroundStyle(Theme.mutedForeground).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(tint.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tint.opacity(0.2), lineWidth: 1))
    }
}

/// Dismissible status message (scan results, notices).
struct StatusBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let message = model.statusMessage {
            HStack {
                Label(message, systemImage: "checkmark.circle")
                    .font(.ui(13, .medium))
                    .foregroundStyle(Theme.safe)
                Spacer()
                IconButton(symbol: "xmark", help: "Dismiss message") { model.statusMessage = nil }
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.safe.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.safe.opacity(0.25), lineWidth: 1))
            .padding(.bottom, 18)
        }
    }
}

struct ProgressLine: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.muted)
                Capsule().fill(Theme.primary).frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 4)
        .animation(.easeOut(duration: 0.3), value: value)
    }
}

struct FootNote: View {
    var icon = "info.circle"
    let text: String

    var body: some View {
        Label(text, systemImage: icon)
            .font(.ui(12))
            .foregroundStyle(Theme.mutedForeground)
            .padding(.top, 16)
    }
}

struct EmptyState: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.ui(26)).foregroundStyle(Theme.mutedForeground.opacity(0.7))
            Text(text).font(.ui(13)).foregroundStyle(Theme.mutedForeground).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }
}

/// Icon tile used for list rows (accent background).
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 32
    var tint: Color = Theme.primary

    var body: some View {
        Image(systemName: symbol)
            .font(.ui(size * 0.45))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.accent.opacity(0.8)))
    }
}

struct AppIconView: View {
    let url: URL
    var size: CGFloat = 32

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// The MacSpace logo; switches between the light and dark version with the appearance.
struct LogoTile: View {
    var size: CGFloat = 32
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let logo = scheme == .dark ? Brand.logoDark : Brand.logoLight {
            Image(nsImage: logo)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityLabel("MacSpace")
        } else {
            Text("M")
                .font(.ui(size * 0.45, .bold))
                .foregroundStyle(Theme.primaryForeground)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.25).fill(Theme.primary))
        }
    }
}

/// "Scan My Mac" button with scanning state.
struct ScanButton: View {
    @EnvironmentObject var model: AppModel
    var title = "Scan My Mac"
    var style: DSButtonStyle = .primary

    var body: some View {
        Button { model.scanAll() } label: {
            Label(model.isScanning ? "Scanning…" : title, systemImage: "sparkles")
        }
        .buttonStyle(style)
        .disabled(model.isScanning)
    }
}

/// Scan progress line + stage text, shown under page headers while scanning.
struct ScanProgress: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if model.isScanning {
            VStack(alignment: .leading, spacing: 6) {
                ProgressLine(value: model.scanProgress)
                Text(model.scanStage).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
            }
            .padding(.bottom, 18)
        }
    }
}
