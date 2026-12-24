import AppKit
import SwiftUI

// MARK: - Snap-to-Fit 6-Column Row Packing (1, 2, or 3 buttons per row)

struct SnapButtonRow: Identifiable {
    let buttons: [HubButton]
    var id: String { buttons.map { $0.id.uuidString }.joined(separator: "_") }
    var totalColumns: Int { buttons.reduce(0) { $0 + $1.width.columns } }
}

func packSnapButtonRows(_ buttons: [HubButton]) -> [SnapButtonRow] {
    var rows: [SnapButtonRow] = []
    var current: [HubButton] = []
    var used = 0

    for btn in buttons where btn.visible {
        let cols = btn.width.columns
        if used + cols > 6 && !current.isEmpty {
            rows.append(SnapButtonRow(buttons: current))
            current = [btn]
            used = cols
        } else {
            current.append(btn)
            used += cols
        }
        if used == 6 {
            rows.append(SnapButtonRow(buttons: current))
            current = []
            used = 0
        }
    }
    if !current.isEmpty {
        rows.append(SnapButtonRow(buttons: current))
    }
    return rows
}


struct PreviewLayout {
    var frames: [UUID: CGRect]
    var totalHeight: CGFloat
}

/// Pure slot geometry for the preview grid (same packing as the real Hub panel:
/// 268 pt wide, 10 pt spacing, rows stretch to fill when not full).
func computePreviewLayout(buttons: [HubButton], totalWidth: CGFloat = 268, spacing: CGFloat = 10) -> PreviewLayout {
    let rows = packSnapButtonRows(buttons)
    var frames: [UUID: CGRect] = [:]
    var y: CGFloat = 0
    for row in rows {
        let count = row.buttons.count
        let usable = max(60, totalWidth - CGFloat(max(0, count - 1)) * spacing)
        let spanSum = CGFloat(max(1, row.totalColumns))
        let rowHeight = row.buttons.map { $0.size.height }.max() ?? 86
        var x: CGFloat = 0
        for btn in row.buttons {
            let w = usable * CGFloat(btn.width.columns) / spanSum
            let h = btn.size.height
            frames[btn.id] = CGRect(x: x, y: y + (rowHeight - h) / 2, width: w, height: h)
            x += w + spacing
        }
        y += rowHeight + spacing
    }
    return PreviewLayout(frames: frames, totalHeight: rows.isEmpty ? 0 : y - spacing)
}

/// Moves button id into the slot currently held by target (array order).
func reorderButtons(_ buttons: [HubButton], moving id: UUID, to target: UUID) -> [HubButton] {
    var list = buttons
    guard id != target,
          let from = list.firstIndex(where: { $0.id == id }),
          let to = list.firstIndex(where: { $0.id == target }) else { return buttons }
    let moved = list.remove(at: from)
    list.insert(moved, at: to)
    return list
}

/// Which visible tile (other than dragged) contains point, if any.
func previewHitTest(_ layout: PreviewLayout, point: CGPoint, excluding dragged: UUID?) -> UUID? {
    layout.frames.first(where: { $0.key != dragged && $0.value.contains(point) })?.key
}

// MARK: - Tile & Pill Components (Exact Hub Aesthetic)

struct ActionTile: View {
    let title: String
    let symbol: String
    let tint: Color
    let width: ButtonWidth
    let size: ButtonSize
    var isActive: Bool = false
    var isSelected: Bool = false
    let action: () -> Void
    @State private var hover = false

    var isCompactTile: Bool {
        width == .third || size == .compact
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: isCompactTile ? 5 : 8) {
                Image(systemName: symbol.isEmpty ? "star.fill" : symbol)
                    .font(.system(size: width == .third ? min(size.iconSize, 21) : size.iconSize, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(height: isCompactTile ? 22 : 30)
                Text(title)
                    .font(.system(size: width == .third ? 11 : (size == .compact ? 12 : 13), weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, width == .third ? 5 : 8)
            .frame(maxWidth: .infinity)
            .frame(height: size.height)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isActive
                            ? tint.opacity(hover ? 0.24 : 0.17)
                            : Color.primary.opacity(hover ? 0.11 : 0.06)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? Color.accentColor
                            : (isActive ? tint.opacity(0.5) : Color.primary.opacity(0.06)),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .shadow(color: isSelected ? Color.accentColor.opacity(0.25) : .clear, radius: 6, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct TopIndicatorPill: View {
    let snapshot: TopIndicatorSnapshot

    var body: some View {
        if snapshot.visible {
            HStack(spacing: 5) {
                if let sym = snapshot.symbol {
                    Image(systemName: sym)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(snapshot.tone.color)
                } else {
                    Circle()
                        .fill(snapshot.tone.color)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
                        .shadow(color: snapshot.glow ? snapshot.tone.color.opacity(0.6) : .clear, radius: 3)
                }
                Text(snapshot.text)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(Capsule().fill(Color.primary.opacity(0.055)))
            .help(tooltip)
        }
    }

    var tooltip: String {
        var t = snapshot.detail.isEmpty ? snapshot.text : snapshot.detail
        if let d = snapshot.updatedAt {
            t += "\nUpdated " + d.formatted(date: .omitted, time: .shortened)
        }
        return t
    }
}

struct BrightnessRow: View {
    @ObservedObject var model: HubModel
    var setBrightness: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sun.min.fill").font(.system(size: 11)).foregroundStyle(.secondary)
            Slider(
                value: Binding(
                    get: { model.brightness },
                    set: { v in model.brightness = v; setBrightness(Int(v.rounded())) }
                ),
                in: 0...100
            )
            .controlSize(.small)
            .disabled(!model.brightnessAvailable)
            Image(systemName: "sun.max.fill").font(.system(size: 14)).foregroundStyle(.secondary)
            Text("\(Int(model.brightness.rounded()))%")
                .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 34, alignment: .trailing)
        }
        .help(model.activeBrightnessDescription.isEmpty ? model.config.brightnessControlMode.label : model.activeBrightnessDescription)
    }
}


struct BambuPrinterCard: View {
    let config: BambuPrinterConfig
    let snapshot: BambuPrinterSnapshot
    var onRefresh: (() -> Void)? = nil

    private var accentColor: Color {
        switch snapshot.connection {
        case .disconnected, .failed:
            return Color(nsColor: .systemGray)
        case .connecting:
            return .blue
        case .connected:
            switch snapshot.phase {
            case .running, .prepare: return .accentColor
            case .pause: return .orange
            case .finish: return .green
            case .failed: return .red
            case .idle, .unknown: return Color(nsColor: .systemGray)
            }
        }
    }

    private var progressFraction: Double {
        guard snapshot.connection.isConnected else { return 0 }
        switch snapshot.phase {
        case .finish: return 1.0
        case .running, .pause, .prepare, .failed:
            return Double(min(100, max(0, snapshot.percent))) / 100.0
        case .idle, .unknown:
            return 0
        }
    }

    private var showPercent: Bool {
        guard snapshot.connection.isConnected else { return false }
        switch snapshot.phase {
        case .running, .pause, .finish, .prepare: return true
        default: return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Header row: icon, printer name, status badge, percentage
            HStack(spacing: 6) {
                Image(systemName: "cube.transparent.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accentColor)
                Text(config.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(snapshot.statusBadgeText)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(accentColor.opacity(0.14)))
                if showPercent {
                    Text("\(snapshot.phase == .finish ? 100 : snapshot.percent)%")
                        .font(.system(size: 11.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }

            // Sleek animated progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.09))
                    if progressFraction > 0 {
                        Capsule()
                            .fill(barFillStyle)
                            .frame(width: max(6, geo.size.width * progressFraction))
                            .animation(.easeInOut(duration: 0.35), value: progressFraction)
                    }
                }
            }
            .frame(height: 6)

            // Compact sub-row
            subRow
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    private var barFillStyle: AnyShapeStyle {
        switch snapshot.phase {
        case .finish:
            return AnyShapeStyle(Color.green.gradient)
        case .pause:
            return AnyShapeStyle(Color.orange.gradient)
        case .failed:
            return AnyShapeStyle(Color.red.gradient)
        default:
            return AnyShapeStyle(LinearGradient(colors: [Color.accentColor, Color.cyan], startPoint: .leading, endPoint: .trailing))
        }
    }

    @ViewBuilder
    private var subRow: some View {
        switch snapshot.connection {
        case .connecting:
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini).scaleEffect(0.75)
                Text(config.isConfigured ? "Connecting to \(config.trimmedIP)…" : "Configure printer in Settings")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }

        case .disconnected, .failed:
            HStack(spacing: 6) {
                Text(config.isConfigured ? "Offline" : "Not configured")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if let onRefresh = onRefresh, config.isConfigured {
                    Button(action: onRefresh) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Retry")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Reconnect to printer")
                }
            }

        case .connected:
            if snapshot.isActivelyPrintingOrPaused {
                HStack(spacing: 6) {
                    if !snapshot.jobName.isEmpty {
                        Text(snapshot.jobName)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        if let layer = snapshot.formattedLayerText {
                            Text(layer)
                                .font(.system(size: 10))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if snapshot.formattedLayerText != nil && snapshot.formattedRemainingTime != nil {
                            Text("·").font(.system(size: 10)).foregroundStyle(.tertiary)
                        }
                        if let rem = snapshot.formattedRemainingTime {
                            Text(rem)
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else if snapshot.phase == .finish {
                HStack(spacing: 6) {
                    Text(snapshot.jobName.isEmpty ? "Print complete" : "\(snapshot.jobName) · Complete")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                }
            } else {
                HStack(spacing: 6) {
                    Text("Ready · Idle")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if let temps = snapshot.formattedTempsText {
                        Text(temps)
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

// MARK: - Main Popover View

struct PanelView: View {
    @ObservedObject var model: HubModel
    var runButton: (HubButton) -> Void
    var openSettings: () -> Void
    var quit: () -> Void
    var setBrightness: (Int) -> Void
    var refreshBambu: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(appDisplayName).font(.system(size: 17, weight: .bold))
                Spacer()
                TopIndicatorPill(snapshot: model.indicator)
            }

            if model.config.showButtons {
                let rows = packSnapButtonRows(model.config.buttons)
                if rows.isEmpty {
                    VStack(spacing: 8) {
                        Text("No buttons shown")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Button("Customize in Settings") { openSettings() }
                            .controlSize(.small)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
                } else {
                    VStack(spacing: 10) {
                        ForEach(rows) { row in
                            SnapRowView(row: row, totalWidth: 268, keepAwakeActive: model.keepAwakeActive, aiAutoApproveActive: model.config.aiAutoApprove.enabled) { btn in
                                runButton(btn)
                            }
                        }
                    }
                }
            }

            if !model.accessibilityOK && model.hasAnyWindowModeOrShuffle {
                Label("Window Modes need Accessibility permission", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            if model.config.showBrightness {
                BrightnessRow(model: model, setBrightness: setBrightness)
            }

            if model.bambuSnapshot.shouldShowInPanel(config: model.config.bambuPrinter) {
                BambuPrinterCard(
                    config: model.config.bambuPrinter,
                    snapshot: model.bambuSnapshot,
                    onRefresh: refreshBambu
                )
            }

            Divider()

            HStack {
                Button(action: openSettings) {
                    Label("Settings", systemImage: "gearshape.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Customize buttons, top indicator, brightness, and settings")
                Spacer()
                Button(action: quit) {
                    Image(systemName: "power").font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Quit \(appDisplayName)")
            }
        }
        .padding(16)
        .frame(width: 300)
        .background(VisualEffect(material: .popover).ignoresSafeArea())
    }
}

struct SnapRowView: View {
    let row: SnapButtonRow
    let totalWidth: CGFloat
    let keepAwakeActive: Bool
    var aiAutoApproveActive: Bool = false
    var onTap: (HubButton) -> Void

    private let spacing: CGFloat = 10

    var body: some View {
        let count = row.buttons.count
        let usable = max(60, totalWidth - CGFloat(max(0, count - 1)) * spacing)
        let spanSum = CGFloat(max(1, row.totalColumns))
        HStack(spacing: spacing) {
            ForEach(row.buttons) { btn in
                let w = usable * CGFloat(btn.width.columns) / spanSum
                let active: Bool = {
                    if case .quickAction(.toggleKeepAwake) = btn.action { return keepAwakeActive }
                    if case .quickAction(.aiAutoApprove) = btn.action { return aiAutoApproveActive }
                    return false
                }()
                ActionTile(
                    title: btn.title,
                    symbol: btn.symbol,
                    tint: btn.tintColor,
                    width: btn.width,
                    size: btn.size,
                    isActive: active
                ) {
                    onTap(btn)
                }
                .frame(width: w)
            }
        }
    }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
    }
}
