import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - First-Party macOS Settings Studio UI

enum SettingsSection: String, CaseIterable, Identifiable {
    case customize = "Customize"
    case indicator = "Top Indicator"
    case brightness = "Brightness"
    case printer = "3D Printer"
    case aiAutoApprove = "AI Auto-Allow"
    case general = "General"
    case updates = "Updates"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .customize: return "square.grid.2x2.fill"
        case .indicator: return "dot.radiowaves.left.and.right"
        case .brightness: return "sun.max.fill"
        case .printer: return "cube.transparent.fill"
        case .aiAutoApprove: return "checkmark.shield.fill"
        case .general: return "gearshape.fill"
        case .updates: return "arrow.triangle.2.circlepath"
        }
    }

    var badgeColor: Color {
        switch self {
        case .customize: return .indigo
        case .indicator: return .green
        case .brightness: return .orange
        case .printer: return .teal
        case .aiAutoApprove: return .green
        case .general: return .gray
        case .updates: return .blue
        }
    }
}

struct SettingsActions {
    var saveConfig: (HubConfig) -> Void
    var runButton: (HubButton) -> Void
    var refreshIndicator: () -> Void
    var refreshBrightness: () -> Void
    var setLaunchAtLogin: (Bool) -> Void
    var checkForUpdates: () -> Void
    var setAutoCheckUpdates: (Bool) -> Void
    var exportConfig: () -> Void
    var importConfig: () -> Void
    var pickApps: (@escaping ([String]) -> Void) -> Void
    var pickFolder: (@escaping (String) -> Void) -> Void
    var testBambuConnection: (BambuPrinterConfig, @escaping (Bool, String) -> Void) -> Void
    var reconnectBambu: () -> Void
}

// Reusable elevated card matching native macOS Settings aesthetics
struct SettingsCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = title {
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .tracking(0.5)
                    .padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }
}

struct SettingsWindowView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions
    @State private var section: SettingsSection = .customize

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar (macOS System Settings style)
            VStack(alignment: .leading, spacing: 6) {
                // Brand header (clear of traffic lights)
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(LinearGradient(colors: [Color.accentColor, Color.indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 32, height: 32)
                            .shadow(color: Color.accentColor.opacity(0.3), radius: 5, y: 2)
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(appDisplayName)
                            .font(.system(size: 15, weight: .bold))
                        Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1.0")")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 36)
                .padding(.bottom, 14)

                ForEach(SettingsSection.allCases) { item in
                    let isSelected = section == item
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) { section = item }
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(item.badgeColor.gradient)
                                    .frame(width: 24, height: 24)
                                Image(systemName: item.symbol)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            Text(item.rawValue)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(isSelected ? Color.primary.opacity(0.09) : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // Subtle quick tip at bottom of sidebar
                Text("Changes save automatically")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
            .padding(.horizontal, 10)
            .frame(width: 210)
            .frame(maxHeight: .infinity)
            .background(VisualEffect(material: .sidebar).ignoresSafeArea())

            Divider()

            // Main Content Canvas
            Group {
                switch section {
                case .customize:
                    CustomizeStudioView(model: model, actions: actions)
                case .indicator:
                    TopIndicatorSettingsView(model: model, actions: actions)
                case .brightness:
                    BrightnessSettingsView(model: model, actions: actions)
                case .printer:
                    BambuPrinterSettingsView(model: model, actions: actions)
                case .aiAutoApprove:
                    AIAutoApproveSettingsView(model: model, actions: actions)
                case .general:
                    GeneralSettingsView(model: model, actions: actions)
                case .updates:
                    UpdatesSettingsView(model: model, actions: actions)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
        }
        .frame(minWidth: 1040, minHeight: 640)
    }
}

// MARK: - Interactive Live Preview + Drag-and-Drop Snap-to-Fit Customize Studio

// MARK: - Home-screen style drag reordering (DragGesture, live spring reflow)

struct CustomizeStudioView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    @State private var selectedID: UUID? = nil
    @State private var showPlugAndPlay = false
    // Drag-to-reorder state (Apple home-screen style). Order changes stay in memory
    // during the drag; config.json is written once when the drag ends.
    @State private var pressedID: UUID? = nil
    @State private var draggedID: UUID? = nil
    @State private var dragStartFrame: CGRect = .zero
    @State private var dragTranslation: CGSize = .zero
    @State private var lastSwapTarget: UUID? = nil
    @State private var lastSwapTime: Date = .distantPast

    var selectedButtonIndex: Int? {
        guard let id = selectedID else { return nil }
        return model.config.buttons.firstIndex(where: { $0.id == id })
    }

    var body: some View {
        HStack(spacing: 0) {
            // LEFT COLUMN: Live Interactive Hub Preview
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Live Preview")
                            .font(.system(size: 16, weight: .bold))
                        Text("Drag buttons to reorder • Click to edit")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        // Authentic Hub Popover Preview Card
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .center) {
                                Image(systemName: "square.grid.2x2.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text(appDisplayName).font(.system(size: 17, weight: .bold))
                                Spacer()
                                TopIndicatorPill(snapshot: model.indicator)
                            }

                            let rows = packSnapButtonRows(model.config.buttons)
                            if rows.isEmpty {
                                VStack(spacing: 6) {
                                    Image(systemName: "plus.square.dashed")
                                        .font(.system(size: 24))
                                        .foregroundStyle(.secondary)
                                    Text("Add a button below")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.05)))
                            } else {
                                previewGrid
                            }

                            if model.config.showBrightness {
                                HStack(spacing: 8) {
                                    Image(systemName: "sun.min.fill").font(.system(size: 11)).foregroundStyle(.secondary)
                                    Capsule().fill(Color.primary.opacity(0.16)).frame(height: 4)
                                        .overlay(alignment: .leading) {
                                            Capsule().fill(Color.accentColor).frame(width: 140, height: 4)
                                        }
                                    Image(systemName: "sun.max.fill").font(.system(size: 14)).foregroundStyle(.secondary)
                                    Text("\(Int(model.brightness.rounded()))%")
                                        .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.secondary)
                                        .frame(width: 34, alignment: .trailing)
                                }
                                .opacity(0.8)
                            }

                            if model.config.bambuPrinter.enabled {
                                BambuPrinterCard(
                                    config: model.config.bambuPrinter,
                                    snapshot: model.bambuSnapshot
                                )
                            }

                            Divider()

                            HStack {
                                Label("Settings", systemImage: "gearshape.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Image(systemName: "power")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(16)
                        .frame(width: 300)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.88))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.16), radius: 18, y: 8)

                        // Hidden buttons strip (so users can unhide or edit them easily)
                        let hiddenButtons = model.config.buttons.filter { !$0.visible }
                        if !hiddenButtons.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("HIDDEN BUTTONS")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 2)
                                ForEach(hiddenButtons) { hb in
                                    Button {
                                        selectedID = hb.id
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: hb.symbol)
                                                .foregroundStyle(hb.tintColor)
                                                .frame(width: 18)
                                            Text(hb.title)
                                                .font(.system(size: 12, weight: .medium))
                                            Spacer()
                                            Text("Hidden")
                                                .font(.system(size: 10))
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 8)
                                                .fill(selectedID == hb.id ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(selectedID == hb.id ? Color.accentColor : Color.clear, lineWidth: 1.5)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(width: 300)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Add Button (Plug & Play Gallery)
                Button {
                    showPlugAndPlay = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("Add Button (Plug & Play)")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(width: 300)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .frame(width: 360)
            .background(Color.primary.opacity(0.02))

            Divider()

            // RIGHT COLUMN: Button Inspector
            if let idx = selectedButtonIndex {
                let targetID = model.config.buttons[idx].id
                ButtonInspectorPane(
                    button: Binding(
                        get: {
                            model.config.buttons.first(where: { $0.id == targetID })
                                ?? model.config.buttons[min(idx, max(0, model.config.buttons.count - 1))]
                        },
                        set: { updated in
                            // Always write back to the button this editor was created for,
                            // never to "whatever is selected now".
                            guard let i = model.config.buttons.firstIndex(where: { $0.id == targetID }) else { return }
                            var cfg = model.config
                            var u = updated
                            u.id = targetID
                            cfg.buttons[i] = u
                            actions.saveConfig(cfg)
                        }
                    ),
                    actions: actions,
                    canMoveUp: idx > 0,
                    canMoveDown: idx < model.config.buttons.count - 1,
                    onMove: { delta in
                        var cfg = model.config
                        let target = idx + delta
                        guard cfg.buttons.indices.contains(target) else { return }
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                            cfg.buttons.swapAt(idx, target)
                            actions.saveConfig(cfg)
                        }
                    },
                    onDuplicate: {
                        var cfg = model.config
                        var copy = cfg.buttons[idx]
                        copy.id = UUID()
                        copy.title += " Copy"
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                            cfg.buttons.insert(copy, at: idx + 1)
                            actions.saveConfig(cfg)
                            selectedID = copy.id
                        }
                    },
                    onDelete: {
                        var cfg = model.config
                        cfg.buttons.remove(at: idx)
                        actions.saveConfig(cfg)
                        selectedID = cfg.buttons.first?.id
                    }
                )
                .id(targetID)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary.opacity(0.7))
                    Text("Select a button in the preview")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Click any tile on the left to customize its name, icon, color, row size (1, 2, or 3 per row), and action — or drag tiles to reorder them.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            if selectedID == nil {
                selectedID = model.config.buttons.first?.id
            }
        }
        .sheet(isPresented: $showPlugAndPlay) {
            PlugAndPlayGallerySheet(
                onAdd: { newBtn in
                    var cfg = model.config
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.84)) {
                        cfg.buttons.append(newBtn)
                        actions.saveConfig(cfg)
                        selectedID = newBtn.id
                    }
                    showPlugAndPlay = false
                },
                onCancel: { showPlugAndPlay = false }
            )
        }
    }

    private var previewGrid: some View {
        let buttons = model.config.buttons
        let layout = computePreviewLayout(buttons: buttons)
        let orderKey = buttons.filter { $0.visible }.map { $0.id.uuidString }.joined()
        return ZStack(alignment: .topLeading) {
            ForEach(buttons.filter { $0.visible }) { btn in
                if let rect = layout.frames[btn.id] {
                    let isDragging = draggedID == btn.id
                    ActionTile(
                        title: btn.title,
                        symbol: btn.symbol,
                        tint: btn.tintColor,
                        width: btn.width,
                        size: btn.size,
                        isSelected: selectedID == btn.id
                    ) {}
                    .allowsHitTesting(false)
                    .frame(width: rect.width, height: rect.height)
                    .scaleEffect(isDragging ? 1.04 : 1.0)
                    .shadow(color: .black.opacity(isDragging ? 0.28 : 0), radius: isDragging ? 12 : 0, y: isDragging ? 6 : 0)
                    .offset(
                        x: isDragging ? dragStartFrame.minX + dragTranslation.width : rect.minX,
                        y: isDragging ? dragStartFrame.minY + dragTranslation.height : rect.minY
                    )
                    .zIndex(isDragging ? 100 : 0)
                    .animation(isDragging ? nil : .spring(response: 0.25, dampingFraction: 0.84), value: orderKey)
                    .animation(.spring(response: 0.25, dampingFraction: 0.84), value: isDragging)
                }
            }
        }
        .frame(width: 268, height: max(layout.totalHeight, 1), alignment: .topLeading)
        .contentShape(Rectangle())
        // One gesture on the static container, whose bounds never move during a drag.
        .gesture(containerDrag(layout: layout))
    }

    private func containerDrag(layout: PreviewLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if pressedID == nil {
                    guard let hit = layout.frames.first(where: { $0.value.contains(value.startLocation) })?.key else { return }
                    pressedID = hit
                    dragStartFrame = layout.frames[hit] ?? .zero
                }
                guard let pressed = pressedID else { return }
                if draggedID == nil {
                    let dist = hypot(value.translation.width, value.translation.height)
                    guard dist >= 6 else { return }
                    draggedID = pressed
                    selectedID = pressed
                    lastSwapTarget = nil
                }
                guard let dragged = draggedID else { return }
                dragTranslation = value.translation

                let center = CGPoint(
                    x: dragStartFrame.midX + value.translation.width,
                    y: dragStartFrame.midY + value.translation.height
                )
                let current = computePreviewLayout(buttons: model.config.buttons)
                guard let target = previewHitTest(current, point: center, excluding: dragged) else {
                    // Pointer left every other tile: allow re-entering the last swap target later.
                    lastSwapTarget = nil
                    return
                }
                // Never swap straight back with the tile we just swapped with, and wait a
                // moment between swaps so different-sized tiles can't ping-pong.
                guard target != lastSwapTarget,
                      Date().timeIntervalSince(lastSwapTime) >= 0.16 else { return }
                let newList = reorderButtons(model.config.buttons, moving: dragged, to: target)
                guard newList != model.config.buttons else { return }
                lastSwapTarget = target
                lastSwapTime = Date()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.84)) {
                    var cfg = model.config
                    cfg.buttons = newList
                    model.config = cfg   // in memory only; saved on drag end
                }
            }
            .onEnded { _ in
                defer {
                    pressedID = nil
                    lastSwapTarget = nil
                }
                if draggedID != nil {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        draggedID = nil
                        dragTranslation = .zero
                    }
                    actions.saveConfig(model.config)
                } else if let pressed = pressedID {
                    selectedID = pressed
                }
            }
    }
}


// Custom color well for the inspector. Bound straight to the button being edited (no shared
// @State copy), and it only writes a color the user actually picked: a write is accepted only
// while the system color panel is visible and its color matches. That stops AppKit from pushing
// the previously edited button's panel color into a newly selected button.
struct InspectorColorPicker: View {
    @Binding var button: HubButton

    var body: some View {
        let targetID = button.id
        ColorPicker("", selection: Binding(
            get: { button.tintColor },
            set: { newColor in
                guard button.id == targetID else { return }
                let hex = HubColors.hexString(from: newColor)
                let panel = NSColorPanel.sharedColorPanelExists ? NSColorPanel.shared : nil
                let userPicked = panel.map { p in
                    p.isVisible && HubColors.hexString(from: Color(nsColor: p.color)) == hex
                } ?? false
                guard userPicked else { return }
                if button.colorHex.caseInsensitiveCompare(hex) != .orderedSame {
                    button.colorHex = hex
                }
            }
        ), supportsOpacity: false)
        .labelsHidden()
        .help("Custom color")
    }
}

// MARK: - Button Inspector Pane (Right Side of Customize Studio)

struct ButtonInspectorPane: View {
    @Binding var button: HubButton
    let actions: SettingsActions
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMove: (Int) -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var selectedSymbolCategory = "layout"
    @State private var showRecorder = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header bar with quick actions
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(button.tintColor.opacity(0.16))
                            .frame(width: 36, height: 36)
                        Image(systemName: button.symbol.isEmpty ? "star.fill" : button.symbol)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(button.tintColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(button.title.isEmpty ? "Untitled Button" : button.title)
                            .font(.system(size: 16, weight: .bold))
                        Text(button.action.kind.label)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    HStack(spacing: 4) {
                        Button { onMove(-1) } label: { Image(systemName: "chevron.up") }
                            .controlSize(.small).disabled(!canMoveUp).help("Move earlier")
                        Button { onMove(1) } label: { Image(systemName: "chevron.down") }
                            .controlSize(.small).disabled(!canMoveDown).help("Move later")
                        Button { actions.runButton(button) } label: { Label("Test", systemImage: "play.fill") }
                            .controlSize(.small).help("Run this button now")
                        Button(action: onDuplicate) { Image(systemName: "plus.square.on.square") }
                            .controlSize(.small).help("Duplicate button")
                        Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }
                            .controlSize(.small).help("Delete button")
                    }
                }

                // Card 1: Name, Row Size (1/2/3), Height & Visibility
                SettingsCard(title: "Layout & Appearance") {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Button Name").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                            TextField("Name", text: $button.title)
                                .textFieldStyle(.roundedBorder)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Visible").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                            Toggle("", isOn: $button.visible)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                    }

                    // Visual 1 / 2 / 3 per row snap-to-fit selector
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Row Size (Snap to Fit)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(ButtonWidth.allCases) { w in
                                let selected = button.width == w
                                Button {
                                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                                        button.width = w
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        // Mini visual diagram of 1, 2, or 3 tiles in a row
                                        HStack(spacing: 3) {
                                            let slots = w == .full ? 1 : (w == .half ? 2 : 3)
                                            ForEach(0..<slots, id: \.self) { i in
                                                RoundedRectangle(cornerRadius: 3)
                                                    .fill(i == 0 ? (selected ? Color.accentColor : Color.secondary.opacity(0.6)) : Color.primary.opacity(0.14))
                                                    .frame(height: 12)
                                            }
                                        }
                                        .frame(width: 56)
                                        Text(w.label)
                                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                            .foregroundStyle(selected ? Color.accentColor : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(selected ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.06), lineWidth: 1.2)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Height selector
                    HStack {
                        Text("Tile Height").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        Spacer()
                        Picker("Height", selection: $button.size) {
                            ForEach(ButtonSize.allCases) { s in Text(s.label).tag(s) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)
                    }

                    Divider()

                    // Color swatches + native ColorPicker
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Color").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(HubColors.presets) { swatch in
                                let isSel = button.colorHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                                Button {
                                    button.colorHex = swatch.hex
                                } label: {
                                    Circle()
                                        .fill(HubColors.color(from: swatch.hex))
                                        .frame(width: 21, height: 21)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(Color.primary, lineWidth: isSel ? 2 : 0)
                                                .padding(-2.5)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(swatch.name)
                            }
                            Spacer()
                            InspectorColorPicker(button: $button)
                                .id(button.id)
                        }
                    }

                    Divider()

                    // Icon Picker
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Icon").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                            Spacer()
                            TextField("SF Symbol name", text: $button.symbol)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11))
                                .frame(width: 170)
                        }
                        HStack(spacing: 6) {
                            ForEach(HubSymbols.categories) { cat in
                                Button(cat.title) { selectedSymbolCategory = cat.id }
                                    .controlSize(.small)
                                    .buttonStyle(.bordered)
                                    .tint(selectedSymbolCategory == cat.id ? .accentColor : .secondary)
                            }
                        }
                        if let cat = HubSymbols.categories.first(where: { $0.id == selectedSymbolCategory }) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 10), spacing: 6) {
                                ForEach(cat.symbols, id: \.self) { sym in
                                    let sel = button.symbol == sym
                                    Button { button.symbol = sym } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 14))
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 28)
                                            .background(
                                                RoundedRectangle(cornerRadius: 7)
                                                    .fill(sel ? button.tintColor.opacity(0.22) : Color.primary.opacity(0.05))
                                            )
                                            .foregroundStyle(sel ? button.tintColor : .primary)
                                    }
                                    .buttonStyle(.plain)
                                    .help(sym)
                                }
                            }
                        }
                    }
                }

                // Card 2: Action Configuration
                SettingsCard(title: "Action") {
                    HStack {
                        Text("Action Type").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        Spacer()
                        Picker("Action Type", selection: Binding(
                            get: { button.action.kind },
                            set: { newKind in
                                guard newKind != button.action.kind else { return }
                                switch newKind {
                                case .appGroup: button.action = .appGroup(appPaths: [])
                                case .windowMode: button.action = .windowMode(entries: [], targetDisplay: .exact)
                                case .quickAction: button.action = .quickAction(kind: .toggleDarkMode)
                                case .openFolder: button.action = .openFolder(path: NSHomeDirectory() + "/Downloads")
                                case .runShortcut: button.action = .runShortcut(name: "")
                                case .openURL: button.action = .openURL(urlString: "https://")
                                case .windowShuffle: button.action = .windowShuffle
                                }
                            }
                        )) {
                            ForEach(ButtonActionKind.allCases) { k in Text(k.label).tag(k) }
                        }
                        .labelsHidden()
                        .frame(width: 210)
                    }

                    Divider()

                    actionDetailView
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
        }
        .sheet(isPresented: $showRecorder) {
            if case .windowMode(let existing, let target) = button.action {
                WindowRecorderSheet(
                    targetDisplay: target,
                    onApply: { recorded, replaceAll in
                        var next = replaceAll ? [] : existing
                        for rec in recorded {
                            if let i = next.firstIndex(where: { $0.bundleID == rec.bundleID }) {
                                next[i] = rec
                            } else {
                                next.append(rec)
                            }
                        }
                        button.action = .windowMode(entries: next, targetDisplay: target)
                        showRecorder = false
                    },
                    onCancel: { showRecorder = false }
                )
            }
        }
    }

    @ViewBuilder
    private var actionDetailView: some View {
        switch button.action {
        case .appGroup(let paths):
            VStack(alignment: .leading, spacing: 10) {
                if paths.isEmpty {
                    Text("No apps added yet. Add one app or a whole group (like School, Fun, or Open All).")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(paths.enumerated()), id: \.offset) { idx, path in
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                    .resizable().frame(width: 20, height: 20)
                                Text(FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""))
                                    .font(.system(size: 12.5, weight: .medium))
                                Spacer()
                                Button {
                                    var updated = paths; updated.remove(at: idx)
                                    button.action = .appGroup(appPaths: updated)
                                } label: {
                                    Image(systemName: "minus.circle.fill").foregroundStyle(.red.opacity(0.8))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            if idx < paths.count - 1 { Divider().padding(.leading, 36) }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.045)))
                }

                HStack(spacing: 8) {
                    Button {
                        actions.pickApps { picked in
                            var updated = paths
                            for p in picked where !updated.contains(p) { updated.append(p) }
                            button.action = .appGroup(appPaths: updated)
                        }
                    } label: {
                        Label("Add App…", systemImage: "plus")
                    }
                    .controlSize(.small)

                    Menu {
                        let running = NSWorkspace.shared.runningApplications
                            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.codie.quicklaunch" }
                            .compactMap { app -> (String, String)? in
                                guard let url = app.bundleURL else { return nil }
                                return (app.localizedName ?? url.deletingPathExtension().lastPathComponent, url.path)
                            }
                            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
                        ForEach(running, id: \.1) { item in
                            Button(item.0) {
                                var updated = paths
                                if !updated.contains(item.1) { updated.append(item.1) }
                                button.action = .appGroup(appPaths: updated)
                            }
                        }
                    } label: {
                        Label("Add Running App", systemImage: "macwindow")
                    }
                    .menuStyle(.borderedButton)
                    .controlSize(.small)
                }
            }

        case .windowMode(let entries, let targetDisplay):
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Target Display").font(.system(size: 12, weight: .medium))
                        Text(targetDisplay.hint).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Target Display", selection: Binding(
                        get: { targetDisplay },
                        set: { button.action = .windowMode(entries: entries, targetDisplay: $0) }
                    )) {
                        ForEach(TargetDisplay.allCases) { d in Text(d.label).tag(d) }
                    }
                    .labelsHidden()
                    .frame(width: 185)
                }

                Button {
                    showRecorder = true
                } label: {
                    Label("Record Current Windows…", systemImage: "record.circle")
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)

                if entries.isEmpty {
                    Text("Arrange your apps on screen, then click \"Record Current Windows…\" to save their positions and sizes.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    if !entry.appPath.isEmpty {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: entry.appPath))
                                            .resizable().frame(width: 18, height: 18)
                                    }
                                    Text(entry.appName).font(.system(size: 12, weight: .semibold))
                                    Spacer()
                                    Toggle("Front", isOn: Binding(
                                        get: { entry.bringToFront },
                                        set: { val in
                                            var next = entries; next[idx].bringToFront = val
                                            button.action = .windowMode(entries: next, targetDisplay: targetDisplay)
                                        }
                                    ))
                                    .toggleStyle(.checkbox).font(.system(size: 11))
                                    Button {
                                        var next = entries; next.remove(at: idx)
                                        button.action = .windowMode(entries: next, targetDisplay: targetDisplay)
                                    } label: {
                                        Image(systemName: "minus.circle.fill").foregroundStyle(.red.opacity(0.8))
                                    }
                                    .buttonStyle(.plain)
                                }
                                HStack(spacing: 8) {
                                    coordField("X", value: entry.x) { v in var n = entries; n[idx].x = v; button.action = .windowMode(entries: n, targetDisplay: targetDisplay) }
                                    coordField("Y", value: entry.y) { v in var n = entries; n[idx].y = v; button.action = .windowMode(entries: n, targetDisplay: targetDisplay) }
                                    coordField("W", value: entry.width) { v in var n = entries; n[idx].width = max(100, v); button.action = .windowMode(entries: n, targetDisplay: targetDisplay) }
                                    coordField("H", value: entry.height) { v in var n = entries; n[idx].height = max(80, v); button.action = .windowMode(entries: n, targetDisplay: targetDisplay) }
                                }
                            }
                            .padding(9)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.045)))
                        }
                    }
                }
            }

        case .quickAction(let kind):
            VStack(alignment: .leading, spacing: 8) {
                Picker("Quick Action", selection: Binding(
                    get: { kind },
                    set: { newKind in
                        button.action = .quickAction(kind: newKind)
                    }
                )) {
                    ForEach(QuickActionKind.allCases) { k in Text(k.label).tag(k) }
                }
                .labelsHidden()
                Text(kind.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

        case .openFolder(let path):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Folder path", text: Binding(
                        get: { path },
                        set: { button.action = .openFolder(path: $0) }
                    ))
                    .textFieldStyle(.roundedBorder)
                    Button("Choose…") {
                        actions.pickFolder { chosen in
                            button.action = .openFolder(path: chosen)
                        }
                    }
                    .controlSize(.small)
                }
                HStack(spacing: 6) {
                    let home = NSHomeDirectory()
                    Button("Downloads") { button.action = .openFolder(path: home + "/Downloads") }.controlSize(.mini)
                    Button("Desktop") { button.action = .openFolder(path: home + "/Desktop") }.controlSize(.mini)
                    Button("Documents") { button.action = .openFolder(path: home + "/Documents") }.controlSize(.mini)
                }
            }

        case .runShortcut(let name):
            VStack(alignment: .leading, spacing: 6) {
                Text("Exact name of a shortcut from Apple's Shortcuts app:")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                TextField("e.g. Morning Routine", text: Binding(
                    get: { name },
                    set: { button.action = .runShortcut(name: $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

        case .openURL(let urlString):
            VStack(alignment: .leading, spacing: 6) {
                Text("Website URL to open in your default browser:")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                TextField("https://example.com", text: Binding(
                    get: { urlString },
                    set: { button.action = .openURL(urlString: $0) }
                ))
                .textFieldStyle(.roundedBorder)
            }

        case .windowShuffle:
            Text("Playfully tosses your visible windows around the screen and snaps every window right back where it started.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
    }

    private func coordField(_ label: String, value: Double, onChange: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 3) {
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            TextField("", value: Binding(get: { Int(value.rounded()) }, set: { onChange(Double($0)) }), format: .number)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11).monospacedDigit())
                .frame(width: 56)
        }
    }
}

// MARK: - Plug & Play Add Button Gallery Sheet

struct PlugAndPlayGallerySheet: View {
    let onAdd: (HubButton) -> Void
    let onCancel: () -> Void
    @State private var category: PlugAndPlayCategory = .all

    var filtered: [PlugAndPlayTemplate] {
        if category == .all { return PlugAndPlayCatalog.all }
        return PlugAndPlayCatalog.all.filter { $0.category == category }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Plug & Play Buttons")
                        .font(.system(size: 17, weight: .bold))
                    Text("Click any ready-to-use button to add it straight to Hub.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close", action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(18)

            HStack(spacing: 6) {
                ForEach(PlugAndPlayCategory.allCases) { cat in
                    Button(cat.rawValue) { category = cat }
                        .buttonStyle(.bordered)
                        .tint(category == cat ? .accentColor : .secondary)
                        .controlSize(.small)
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(filtered) { tpl in
                        let tint = HubColors.color(from: tpl.colorHex)
                        Button {
                            onAdd(tpl.makeButton())
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(tint.opacity(0.16))
                                        .frame(width: 42, height: 42)
                                    Image(systemName: tpl.symbol)
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundStyle(tint)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(tpl.title)
                                            .font(.system(size: 13.5, weight: .semibold))
                                        Spacer()
                                        Text(tpl.defaultWidth.label)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(tpl.subtitle)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
            }
        }
        .frame(width: 660, height: 530)
    }
}

// MARK: - Live Window Recorder Sheet

struct WindowRecorderSheet: View {
    let targetDisplay: TargetDisplay
    let onApply: ([WindowEntry], Bool) -> Void
    let onCancel: () -> Void

    @State private var captured: [CapturedWindow] = []
    @State private var selectedIDs: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Record Current Windows")
                        .font(.system(size: 16, weight: .bold))
                    Text("Check the open apps to save into this Window Mode (\(targetDisplay.label)).")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { refreshCapture() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .controlSize(.small)
            }

            if !AXIsProcessTrusted() {
                Label("Accessibility permission is needed for exact window recording and arranging.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11)).foregroundStyle(.orange)
            }

            ScrollView {
                VStack(spacing: 6) {
                    if captured.isEmpty {
                        Text("No open app windows detected. Open and arrange the apps you want, then click Refresh.")
                            .font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 30)
            .padding(.vertical, 26)
                    }
                    ForEach(captured) { win in
                        let checked = selectedIDs.contains(win.id)
                        Button {
                            if checked { selectedIDs.remove(win.id) } else { selectedIDs.insert(win.id) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                                if !win.appPath.isEmpty {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: win.appPath))
                                        .resizable().frame(width: 24, height: 24)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(win.appName).font(.system(size: 13, weight: .semibold))
                                        if !win.windowTitle.isEmpty {
                                            Text("— \(win.windowTitle)").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    Text("(\(Int(win.rect.minX)), \(Int(win.rect.minY))) • \(Int(win.rect.width))×\(Int(win.rect.height)) • \(win.displayName)")
                                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(checked ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.04)))
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            HStack {
                Button("Select All") { selectedIDs = Set(captured.map(\.id)) }.controlSize(.small)
                Button("Clear") { selectedIDs.removeAll() }.controlSize(.small)
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Add Selected") { onApply(selectedEntries(), false) }.disabled(selectedIDs.isEmpty)
                Button("Replace All") { onApply(selectedEntries(), true) }
                    .buttonStyle(.borderedProminent).disabled(selectedIDs.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 540, height: 440)
        .onAppear { refreshCapture() }
    }

    private func refreshCapture() {
        captured = WindowManager.shared.captureCurrentWindows(targetDisplay: targetDisplay)
        selectedIDs = Set(captured.map(\.id))
    }

    private func selectedEntries() -> [WindowEntry] {
        captured.filter { selectedIDs.contains($0.id) }.map { w in
            WindowEntry(
                appName: w.appName, bundleID: w.bundleID, appPath: w.appPath,
                x: Double(w.rect.minX), y: Double(w.rect.minY),
                width: Double(w.rect.width), height: Double(w.rect.height),
                bringToFront: w.isFrontmost
            )
        }
    }
}

// MARK: - Top Status Indicator Settings View

struct TopIndicatorSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    @State private var customLabel = ""
    @State private var networkHost = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Top Indicator")
                            .font(.system(size: 20, weight: .bold))
                        Text("Choose any live status badge to show in the top-right corner of Hub.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    TopIndicatorPill(snapshot: model.indicator)
                        .scaleEffect(1.1)
                }

                SettingsCard(title: "Choose Indicator") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(TopIndicatorKind.allCases) { kind in
                            let selected = model.config.topIndicator.kind == kind
                            Button {
                                var cfg = model.config
                                cfg.topIndicator.kind = kind
                                actions.saveConfig(cfg)
                                actions.refreshIndicator()
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                            .frame(width: 32, height: 32)
                                        Image(systemName: kind.symbol)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(kind.label)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(kind.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(selected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(selected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.06), lineWidth: 1.2)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if model.config.topIndicator.kind != .none {
                    SettingsCard(title: "Indicator Options") {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Custom Label (optional)")
                                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                                TextField(model.config.topIndicator.kind == .networkDevice ? "e.g. Office PC" : "Leave blank for automatic", text: $customLabel)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit { saveOptions() }
                            }
                            if model.config.topIndicator.kind == .networkDevice {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Computer Name or IP")
                                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                                    TextField("e.g. 192.168.1.50 or DESKTOP-PC", text: $networkHost)
                                        .textFieldStyle(.roundedBorder)
                                        .onSubmit { saveOptions() }
                                }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(" ").font(.system(size: 11.5))
                                Button("Save & Refresh") { saveOptions() }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                            }
                        }
                        if !model.indicator.detail.isEmpty {
                            Text(model.indicator.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
        .onAppear {
            customLabel = model.config.topIndicator.customLabel
            networkHost = model.config.topIndicator.networkHost
        }
    }

    private func saveOptions() {
        var cfg = model.config
        cfg.topIndicator.customLabel = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        cfg.topIndicator.networkHost = networkHost.trimmingCharacters(in: .whitespacesAndNewlines)
        actions.saveConfig(cfg)
        actions.refreshIndicator()
    }
}

// MARK: - Brightness Settings View

struct BrightnessSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Brightness")
                        .font(.system(size: 20, weight: .bold))
                    Text("Choose how Hub's brightness slider controls your screen.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard {
                    Toggle("Show Brightness Slider in Hub", isOn: Binding(
                        get: { model.config.showBrightness },
                        set: { val in var cfg = model.config; cfg.showBrightness = val; actions.saveConfig(cfg) }
                    ))
                }

                SettingsCard(title: "Dimming Method") {
                    VStack(spacing: 10) {
                        ForEach(BrightnessControlMode.allCases) { mode in
                            let selected = model.config.brightnessControlMode == mode
                            Button {
                                var cfg = model.config
                                cfg.brightnessControlMode = mode
                                actions.saveConfig(cfg)
                                actions.refreshBrightness()
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 16))
                                        .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                        .padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(mode.label).font(.system(size: 13.5, weight: .semibold))
                                            if mode == .darkOverlay {
                                                Text("Works on any monitor")
                                                    .font(.system(size: 10, weight: .medium))
                                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        Text(mode.description)
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(selected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.03))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(selected ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.06), lineWidth: 1.2)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                SettingsCard(title: "Current Display Status") {
                    HStack(spacing: 10) {
                        Image(systemName: model.brightnessAvailable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(model.brightnessAvailable ? .green : .orange)
                        Text(model.activeBrightnessDescription.isEmpty ? "Ready" : model.activeBrightnessDescription)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Refresh") { actions.refreshBrightness() }.controlSize(.small)
                    }
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
    }
}

// MARK: - General Settings View

struct GeneralSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    @State private var confirmStarter = false
    @State private var confirmReset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("General")
                        .font(.system(size: 20, weight: .bold))
                    Text("Control startup, visible sections, backups, and starter presets.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard(title: "Visible Sections") {
                    Toggle("Show Buttons Grid", isOn: Binding(
                        get: { model.config.showButtons },
                        set: { v in var c = model.config; c.showButtons = v; actions.saveConfig(c) }
                    ))
                    Divider()
                    Toggle("Show Brightness Slider", isOn: Binding(
                        get: { model.config.showBrightness },
                        set: { v in var c = model.config; c.showBrightness = v; actions.saveConfig(c) }
                    ))
                }

                SettingsCard(title: "Startup") {
                    Toggle("Launch Hub automatically when you log in", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { actions.setLaunchAtLogin($0) }
                    ))
                }

                SettingsCard(title: "Backup, Share & Presets") {
                    HStack(spacing: 10) {
                        Button { actions.exportConfig() } label: {
                            Label("Export Setup…", systemImage: "square.and.arrow.up")
                        }
                        Button { actions.importConfig() } label: {
                            Label("Import Setup…", systemImage: "square.and.arrow.down")
                        }
                    }
                    Divider()
                    HStack(spacing: 10) {
                        Button("Clean Starter Setup") { confirmStarter = true }
                        Button("Reset to Defaults") { confirmReset = true }
                    }
                    Text("Use \"Clean Starter Setup\" when sharing Hub with someone else to go back to the sleek starter layout (with the Battery indicator and plug-and-play buttons).")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
        .alert("Switch to Clean Starter Setup?", isPresented: $confirmStarter) {
            Button("Cancel", role: .cancel) {}
            Button("Switch", role: .destructive) {
                actions.saveConfig(ConfigStore.cleanStarterConfig())
                actions.refreshBrightness()
                actions.refreshIndicator()
            }
        } message: {
            Text("This replaces your buttons with a clean starter layout and switches the top indicator to Battery. Export your setup first if you want a backup.")
        }
        .alert("Reset to Default Setup?", isPresented: $confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive) {
                actions.saveConfig(ConfigStore.defaultConfig())
                actions.refreshBrightness()
                actions.refreshIndicator()
            }
        } message: {
            Text("This restores the starter Hub buttons and settings.")
        }
    }
}

// MARK: - Updates Settings View

struct UpdatesSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    var versionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "4"
        return "Version \(short) (Build \(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Software Updates")
                        .font(.system(size: 20, weight: .bold))
                    Text("Hub updates itself automatically using Sparkle 2.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [Color.accentColor, Color.indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 48, height: 48)
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(appDisplayName).font(.system(size: 16, weight: .bold))
                            Text(versionString).font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Check for Updates…") { actions.checkForUpdates() }
                            .buttonStyle(.borderedProminent)
                    }
                }

                SettingsCard(title: "Automatic Checks") {
                    Toggle("Automatically check for updates in the background", isOn: Binding(
                        get: { model.autoCheckUpdates },
                        set: { actions.setAutoCheckUpdates($0) }
                    ))
                    if let last = model.lastUpdateCheck {
                        Text("Last checked: \(last.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Updates are cryptographically signed with EdDSA and keep your custom layout and macOS Privacy/Accessibility permissions intact.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
    }
}


// MARK: - Bambu Lab 3D Printer Settings

struct BambuPrinterSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    @State private var showAccessCode = false
    @State private var testing = false
    @State private var testOK: Bool? = nil
    @State private var testMessage: String = ""

    private func update(_ mutate: (inout BambuPrinterConfig) -> Void) {
        var cfg = model.config
        mutate(&cfg.bambuPrinter)
        actions.saveConfig(cfg)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("3D Printer")
                        .font(.system(size: 20, weight: .bold))
                    Text("Show a sleek live progress bar for a Bambu Lab printer over LAN.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard(title: "Display") {
                    Toggle("Show Bambu Lab printer progress bar", isOn: Binding(
                        get: { model.config.bambuPrinter.enabled },
                        set: { enabled in update { $0.enabled = enabled } }
                    ))
                    .toggleStyle(.switch)

                    Divider()

                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Only show while printing", isOn: Binding(
                            get: { model.config.bambuPrinter.onlyShowWhenPrinting },
                            set: { only in update { $0.onlyShowWhenPrinting = only } }
                        ))
                        .toggleStyle(.switch)
                        .disabled(!model.config.bambuPrinter.enabled)

                        Text("Hides the card when your printer is idle or offline, and shows it while printing, paused, or just finished.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .opacity(model.config.bambuPrinter.enabled ? 1 : 0.55)
                }

                SettingsCard(title: "Printer Connection (LAN Only Mode)") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Printer Name")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField("Bambu Printer", text: Binding(
                                    get: { model.config.bambuPrinter.name },
                                    set: { val in update { $0.name = val } }
                                ))
                                .textFieldStyle(.roundedBorder)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Printer IP Address")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField("192.168.1.50", text: Binding(
                                    get: { model.config.bambuPrinter.ip },
                                    set: { val in update { $0.ip = val } }
                                ))
                                .textFieldStyle(.roundedBorder)
                            }
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Serial Number")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                TextField("01P00A...", text: Binding(
                                    get: { model.config.bambuPrinter.serial },
                                    set: { val in update { $0.serial = val } }
                                ))
                                .textFieldStyle(.roundedBorder)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("LAN Access Code")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    Group {
                                        if showAccessCode {
                                            TextField("8-character code", text: Binding(
                                                get: { model.config.bambuPrinter.accessCode },
                                                set: { val in update { $0.accessCode = val } }
                                            ))
                                        } else {
                                            SecureField("8-character code", text: Binding(
                                                get: { model.config.bambuPrinter.accessCode },
                                                set: { val in update { $0.accessCode = val } }
                                            ))
                                        }
                                    }
                                    .textFieldStyle(.roundedBorder)

                                    Button {
                                        showAccessCode.toggle()
                                    } label: {
                                        Image(systemName: showAccessCode ? "eye.slash" : "eye")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help(showAccessCode ? "Hide access code" : "Show access code")
                                }
                            }
                        }

                        Text("Find IP, Serial Number, and Access Code on your printer's screen under Settings → Network → LAN Only Mode.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        Divider()

                        HStack(spacing: 10) {
                            Button {
                                testing = true
                                testOK = nil
                                testMessage = "Testing connection…"
                                actions.testBambuConnection(model.config.bambuPrinter) { ok, msg in
                                    testing = false
                                    testOK = ok
                                    testMessage = msg
                                    if ok && model.config.bambuPrinter.enabled {
                                        actions.reconnectBambu()
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if testing {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "bolt.horizontal.circle.fill")
                                    }
                                    Text("Test Connection")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(testing || !model.config.bambuPrinter.isConfigured)

                            if !testMessage.isEmpty {
                                HStack(spacing: 5) {
                                    if let ok = testOK {
                                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                            .foregroundStyle(ok ? .green : .orange)
                                    }
                                    Text(testMessage)
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }

                            Spacer()
                        }
                    }
                }

                if model.config.bambuPrinter.enabled {
                    SettingsCard(title: "Live Card Preview") {
                        BambuPrinterCard(
                            config: model.config.bambuPrinter,
                            snapshot: model.bambuSnapshot,
                            onRefresh: actions.reconnectBambu
                        )
                        .frame(maxWidth: 280)
                    }
                }

                Text("Your LAN access code stays strictly local in Hub's config on this Mac and is automatically stripped if you export your Hub setup.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
    }
}
