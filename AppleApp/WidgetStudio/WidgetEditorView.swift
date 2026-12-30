import SwiftUI
import Charts
import PhotosUI
import UIKit
import ImageIO
import WidgetCore

struct WidgetEditorView: View {
    @State private var document: WidgetDesignDocument
    @State private var selectedID: UUID?
    @State private var selectedLayerIDs: Set<UUID> = []
    @State private var multiSelectionEnabled = false
    @State private var copiedElements: [DesignElement] = []
    @State private var copiedAssets: [AssetReference] = []
    @State private var history = DesignHistory()
    @State private var showingLayers = true
    @State private var showingInspector = true
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var selectedBackgroundPhoto: PhotosPickerItem?
    @State private var isImportingPhoto = false
    @State private var photoImportError: String?
    @State private var showingSaveStylePrompt = false
    @State private var showingDevicePreview = false
    @State private var newStyleName = "My Style"
    @State private var hexColorDraft = ""
    @State private var hexDraftElementID: UUID?
    let onSave: (WidgetDesignDocument) -> Void

    init(initialDocument: WidgetDesignDocument, onSave: @escaping (WidgetDesignDocument) -> Void) {
        _document = State(initialValue: initialDocument)
        self.onSave = onSave
    }

    private var selectedIndex: Int? { document.elements.firstIndex { $0.id == selectedID } }

    private func elementIndex(for id: UUID) -> Int? {
        document.elements.firstIndex { $0.id == id }
    }

    private var activeSelectionIDs: Set<UUID> {
        if multiSelectionEnabled { return selectedLayerIDs }
        guard let selectedID,
              let selectedElement = document.elements.first(where: { $0.id == selectedID }) else {
            return []
        }
        guard let groupID = selectedElement.groupID else { return [selectedID] }
        return Set(document.elements.filter { $0.groupID == groupID }.map(\.id))
    }

    var body: some View {
        GeometryReader { viewport in
            VStack(spacing: 12) {
                // The horizontal tool strip has wider intrinsic content than the device.
                // Constrain both pinned rows to the viewport so neither can widen the
                // parent VStack and push the background controls beyond the app frame.
                editorToolbar
                    .frame(width: viewport.size.width)
                // Global canvas styling is pinned above the scrolling workspace.
                // Keep its available width independent of the toolbar's scroll content.
                backgroundInspector
                    .frame(width: viewport.size.width)
                ScrollView(.vertical) {
                    VStack(spacing: 12) {
                        WidgetCanvas(
                            document: $document,
                            selectedID: $selectedID,
                            selectedIDs: $selectedLayerIDs,
                            multiSelectionEnabled: multiSelectionEnabled,
                            cornerRadius: canvasCornerRadius,
                            onGestureBegin: checkpoint,
                            onAddText: addText,
                            onAddShape: addShape,
                            onAddSymbol: addSymbol
                        )
                            .aspectRatio(canvasAspect, contentMode: .fit)
                            .frame(maxWidth: 520)
                            .padding(.horizontal)
                        if showingLayers { layerPanel }
                        if showingInspector, let index = selectedIndex { inspector(for: index) }
                    }
                    .frame(width: viewport.size.width, alignment: .top)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .frame(width: viewport.size.width, alignment: .leading)
                .accessibilityIdentifier("editor-content-scroll")
            }
            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
        }
        .background(WidgetSyntaxTheme.canvas)
        .foregroundStyle(WidgetSyntaxTheme.primaryText)
        .tint(WidgetSyntaxTheme.primaryAccentText)
        .navigationTitle(document.name)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showingDevicePreview) {
            WidgetDevicePreviewStudio(document: document)
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showingDevicePreview = true; WidgetSyntaxFeedback.lightImpact() } label: {
                    Label("Preview", systemImage: "iphone.gen3")
                }
                .accessibilityIdentifier("editor-device-preview")
                .accessibilityHint("Preview this widget on iPhone and iPad mockups.")
                Button { undo(); WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "arrow.uturn.backward") }
                    .keyboardShortcut("z", modifiers: .command)
                    .accessibilityLabel("Undo")
                    .accessibilityHint("Reverts the most recent editing action. Shortcut: Command-Z")
                    .disabled(!history.canUndo)
                Button { redo(); WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "arrow.uturn.forward") }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .accessibilityLabel("Redo")
                    .accessibilityHint("Restores the action most recently undone. Shortcut: Shift-Command-Z")
                    .disabled(!history.canRedo)
                Button { commitAndSave(); WidgetSyntaxFeedback.success() } label: { Image(systemName: "square.and.arrow.down") }
                    .keyboardShortcut("s", modifiers: .command)
                    .accessibilityLabel("Save design")
                    .accessibilityHint("Saves the current widget design. Shortcut: Command-S")
            }
        }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task { await importPhoto(item, asBackground: false) }
        }
        .onChange(of: selectedBackgroundPhoto) { _, item in
            guard let item else { return }
            Task { await importPhoto(item, asBackground: true) }
        }
        .alert("Image import failed", isPresented: Binding(get: { photoImportError != nil }, set: { if !$0 { photoImportError = nil } })) {
            Button("OK", role: .cancel) { photoImportError = nil }
        } message: { Text(photoImportError ?? "Unknown error") }
        .alert("Save style preset", isPresented: $showingSaveStylePrompt) {
            TextField("Style name", text: $newStyleName)
            Button("Cancel", role: .cancel) { }
            Button("Save") { saveSelectedStyle() }
        } message: { Text("Save the selected layer's appearance for reuse in this design.") }
        .onChange(of: document) { _, changed in
            var snapshot = changed
            snapshot.updatedAt = .now
            onSave(snapshot)
        }
    }

    private var editorToolbar: some View {
        let importingPhoto = isImportingPhoto
        let photoButtonTitle = selectedIndex.map { document.elements[$0].kind == .image } == true ? "Replace Image" : "Image"
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { addText() } label: { Label("Text", systemImage: "textformat") }
                    .accessibilityIdentifier("editor-toolbar-add-text")
                Button { addShape() } label: { Label("Shape", systemImage: "square") }
                Button { addSymbol() } label: { Label("Symbol", systemImage: "star") }
                Button { addProgress(kind: .progress) } label: { Label("Progress", systemImage: "chart.bar") }
                Button { addProgress(kind: .gauge) } label: { Label("Gauge", systemImage: "gauge") }
                Button { addChart() } label: { Label("Chart", systemImage: "chart.xyaxis.line") }
                Button { addCountdown() } label: { Label("Countdown", systemImage: "timer") }
                Button { addSimpleElement(kind: .battery) } label: { Label("Battery", systemImage: "battery.75percent") }
                Button { addSimpleElement(kind: .clock) } label: { Label("Clock", systemImage: "clock") }
                Button { addSimpleElement(kind: .date) } label: { Label("Date", systemImage: "calendar") }
                Button { addSimpleElement(kind: .divider) } label: { Label("Divider", systemImage: "line.3.horizontal") }
                PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                    if importingPhoto { ProgressView() }
                    else { Label(photoButtonTitle, systemImage: "photo.badge.plus") }
                }.disabled(importingPhoto)
                Menu {
                    Button("Copy", systemImage: "doc.on.doc") { copySelectedLayers() }
                        .disabled(activeSelectionIDs.isEmpty)
                    Button("Paste", systemImage: "doc.on.clipboard") { pasteCopiedLayers() }
                        .disabled(copiedElements.isEmpty)
                    Button("Duplicate", systemImage: "plus.square.on.square") { duplicateSelectedLayers() }
                        .disabled(activeSelectionIDs.isEmpty)
                    Button("Delete", systemImage: "trash", role: .destructive) { deleteSelectedLayers() }
                        .disabled(activeSelectionIDs.isEmpty)
                } label: {
                    Label("Edit", systemImage: "square.and.pencil")
                }
                .accessibilityIdentifier("editor-edit-selection-menu")
                Divider().frame(height: 24)
                Menu {
                    Picker("Widget family", selection: Binding(
                        get: { document.family },
                        set: { family in
                            checkpoint()
                            document.family = family
                            commitAndSave()
                            WidgetSyntaxFeedback.selection()
                        }
                    )) {
                        ForEach(WidgetFamily.allCases, id: \.rawValue) { family in
                            Text(family.displayName).tag(family)
                        }
                    }
                } label: {
                    Label("Preview: \(document.family.displayName)", systemImage: "rectangle.on.rectangle")
                }
                .buttonStyle(.bordered)
                Button { showingLayers.toggle(); WidgetSyntaxFeedback.selection() } label: { Label("Layers", systemImage: "square.3.layers.3d") }
                    .accessibilityValue(showingLayers ? "Shown" : "Hidden")
                    .accessibilityHint("Shows or hides the layer list")
                Button { showingInspector.toggle(); WidgetSyntaxFeedback.selection() } label: { Label("Inspector", systemImage: "slider.horizontal.3") }
                    .accessibilityValue(showingInspector ? "Shown" : "Hidden")
                    .accessibilityHint("Shows or hides editing controls for the selected layer")
            }
            .buttonStyle(.bordered)
            .padding(.horizontal)
        }
    }

    private var layerPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            layerPanelHeader
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(document.elements.reversed()) { element in
                        layerRow(element)
                    }
                }
            }
        }
        .padding(.horizontal)
    }

    private var layerPanelHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LAYERS")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(document.elements.count) items")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button(multiSelectionEnabled ? "Done" : "Select Multiple") {
                        let currentSelection = activeSelectionIDs
                        multiSelectionEnabled.toggle()
                        selectedLayerIDs = currentSelection
                    }
                    .accessibilityIdentifier("editor-multi-select-toggle")
                    if multiSelectionEnabled {
                        Button("Group", systemImage: "square.3.layers.3d") { groupSelectedLayers() }
                            .disabled(selectedLayerIDs.count < 2)
                            .accessibilityIdentifier("editor-group-selection")
                        Button("Ungroup", systemImage: "square.3.layers.3d.down.right") { ungroupSelectedLayers() }
                            .disabled(!hasSelectedGroup)
                            .accessibilityIdentifier("editor-ungroup-selection")
                        Menu("Align") {
                            Button("Left") { alignSelectedLayers(.left) }
                            Button("Horizontal Center") { alignSelectedLayers(.horizontalCenter) }
                            Button("Right") { alignSelectedLayers(.right) }
                            Button("Top") { alignSelectedLayers(.top) }
                            Button("Vertical Center") { alignSelectedLayers(.verticalCenter) }
                            Button("Bottom") { alignSelectedLayers(.bottom) }
                        }
                        .disabled(selectedLayerIDs.count < 2)
                        .accessibilityIdentifier("editor-align-selection")
                        Menu("Distribute") {
                            Button("Horizontally") { distributeSelectedLayers(.horizontal) }
                            Button("Vertically") { distributeSelectedLayers(.vertical) }
                        }
                        .disabled(selectedLayerIDs.count < 3)
                        .accessibilityIdentifier("editor-distribute-selection")
                        Button("Send Backward", systemImage: "square.2.layers.3d.down.backward") {
                            moveSelectedLayers(direction: -1)
                        }
                        .disabled(selectedLayerIDs.isEmpty)
                        .accessibilityIdentifier("editor-send-backward")
                        .accessibilityLabel("Send selected layers backward")
                        Button("Bring Forward", systemImage: "square.2.layers.3d.up.forward") {
                            moveSelectedLayers(direction: 1)
                        }
                        .disabled(selectedLayerIDs.isEmpty)
                        .accessibilityIdentifier("editor-bring-forward")
                        .accessibilityLabel("Bring selected layers forward")
                        Button("Send to Back", systemImage: "square.3.layers.3d.down.left") {
                            reorderSelectedLayers(toFront: false)
                        }
                        .disabled(selectedLayerIDs.isEmpty)
                        .accessibilityIdentifier("editor-send-to-back")
                        Button("Bring to Front", systemImage: "square.3.layers.3d.up.right") {
                            reorderSelectedLayers(toFront: true)
                        }
                        .disabled(selectedLayerIDs.isEmpty)
                        .accessibilityIdentifier("editor-bring-to-front")
                        Button("Delete", systemImage: "trash", role: .destructive) { deleteSelectedLayers() }
                            .disabled(selectedLayerIDs.isEmpty)
                            .accessibilityIdentifier("editor-delete-selection")
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func layerRow(_ element: DesignElement) -> some View {
        let visual = WidgetLayerRowVisual(
            iconName: icon(for: element.kind),
            title: element.displayName,
            isVisible: element.isVisible,
            isLocked: element.isLocked,
            isSelected: selectedLayerIDs.contains(element.id) || selectedID == element.id,
            onToggleVisibility: { toggleVisibility(element.id) },
            onToggleLock: { toggleLock(element.id) }
        )
        .onTapGesture { selectLayer(element.id) }
        let accessible = layerRowAccessibility(visual, element: element)
        return layerRowContextMenu(accessible, element: element)
    }

    private func layerRowAccessibility<Content: View>(
        _ content: Content,
        element: DesignElement
    ) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Layer: \(element.displayName)")
            .accessibilityValue([
                selectedID == element.id ? "Selected" : "Not selected",
                element.isLocked ? "Locked" : "Unlocked",
                element.isVisible ? "Visible" : "Hidden"
            ].joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                selectLayer(element.id)
            }
            .accessibilityAction(named: Text("Move layer forward")) {
                moveLayer(element.id, direction: 1)
            }
            .accessibilityAction(named: Text("Move layer backward")) {
                moveLayer(element.id, direction: -1)
            }
            .accessibilityAction(named: Text(element.isLocked ? "Unlock layer" : "Lock layer")) {
                toggleLock(element.id)
            }
            .accessibilityAction(named: Text("Duplicate layer")) {
                duplicate(element.id)
            }
            .accessibilityAction(named: Text("Delete layer")) {
                delete(element.id)
            }
    }

    private func layerRowContextMenu<Content: View>(
        _ content: Content,
        element: DesignElement
    ) -> some View {
        content.contextMenu {
            Button(element.isLocked ? "Unlock" : "Lock", systemImage: element.isLocked ? "lock.open" : "lock") {
                toggleLock(element.id)
            }
            Button("Move Forward", systemImage: "square.stack.3d.up") {
                moveLayer(element.id, direction: 1)
            }
            Button("Move Backward", systemImage: "square.stack.3d.down") {
                moveLayer(element.id, direction: -1)
            }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                duplicate(element.id)
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                delete(element.id)
            }
        }
    }

    private func inspector(for index: Int) -> some View {
        let element = document.elements[index]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("INSPECTOR")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(element.kind.rawValue.uppercased())
                    .font(.caption2.monospaced())
                    .foregroundStyle(WidgetSyntaxTheme.secondaryAccentText)
                    .accessibilityLabel("Selected layer type \(element.kind.rawValue)")
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("editor-inspector-header")
            TextField("Layer name", text: layerNameBinding(for: index), onEditingChanged: { editing in
                if editing { history.beginGrouping("layer-name", current: document) }
                else { history.endGrouping("layer-name") }
            })
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("editor-layer-name")
            Toggle("Lock layer", isOn: layerLockBinding(for: index))
            Toggle("Lock aspect ratio", isOn: aspectLockBinding(for: index))
            HStack {
                Text("Rotation").font(.caption)
                Slider(value: binding(for: index, keyPath: \.rotationDegrees), in: -180...180, step: 1, onEditingChanged: { editing in
                    if editing { history.beginGrouping("rotation", current: document) }
                    else { history.endGrouping("rotation") }
                })
                Text("\(Int(element.rotationDegrees))°").font(.caption.monospacedDigit()).frame(width: 40)
            }
            Menu {
                Button("All families") {
                    setVisibleFamilies(nil, for: index)
                }
                ForEach(WidgetFamily.allCases, id: \.self) { family in
                    Button {
                        toggleVisibleFamily(family, for: index)
                    } label: {
                        HStack {
                            Text(family.displayName)
                            if element.visibleFamilies?.contains(family) == true {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label(
                    element.visibleFamilies == nil
                        ? "Visible in all families"
                        : "Visible in \(element.visibleFamilies?.count ?? 0) families",
                    systemImage: "rectangle.split.3x1"
                )
            }
            .accessibilityIdentifier("editor-family-visibility")
            HStack(spacing: 8) {
                Button("Save Style", systemImage: "plus") {
                    newStyleName = "My Style"
                    showingSaveStylePrompt = true
                    WidgetSyntaxFeedback.lightImpact()
                }
                .buttonStyle(.bordered)
                if !document.savedStyles.isEmpty {
                    Menu {
                        ForEach(document.savedStyles) { preset in
                            Button(preset.name) { applySavedStyle(preset, to: index) }
                            Button("Delete \(preset.name)", role: .destructive) {
                                deleteSavedStyle(preset.id)
                            }
                        }
                    } label: {
                        Label("Apply Style", systemImage: "paintpalette")
                    }
                    .buttonStyle(.bordered)
                }
            }
            if element.kind == .symbol {
                TextField("SF Symbol name", text: binding(for: index, keyPath: \.content), onEditingChanged: { editing in
                    if editing { history.beginGrouping("symbol-name", current: document) }
                    else { history.endGrouping("symbol-name") }
                })
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("editor-symbol-name")
            }
            if element.kind == .text {
                TextField("Content", text: binding(for: index, keyPath: \.content), onEditingChanged: { editing in
                    if editing { history.beginGrouping("element-content", current: document) }
                    else { history.endGrouping("element-content") }
                }).textFieldStyle(.roundedBorder)
                Picker("Alignment", selection: textAlignmentBinding(for: index)) {
                    Text("Left").tag("leading")
                    Text("Center").tag("center")
                    Text("Right").tag("trailing")
                }
                .pickerStyle(.segmented)
            }
            if element.kind == .shape {
                Picker("Fill", selection: shapeFillModeBinding(for: index)) {
                    Text("Solid").tag(FillMode.solid)
                    Text("Linear").tag(FillMode.linear)
                    Text("Radial").tag(FillMode.radial)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("editor-shape-fill-mode")
                switch element.style.fill {
                case .some(.linearGradient(_, _)), .some(.radialGradient(_, _, _, _, _)):
                    ColorPicker("Start", selection: shapeGradientStopBinding(for: index, stop: 0))
                    ColorPicker("End", selection: shapeGradientStopBinding(for: index, stop: 1))
                    if case .some(.linearGradient(_, _)) = element.style.fill {
                        HStack {
                            Text("Angle").font(.caption)
                            Slider(value: shapeGradientAngleBinding(for: index), in: 0...360, step: 15, onEditingChanged: { editing in
                                if editing { history.beginGrouping("shape-gradient-angle", current: document) }
                                else { history.endGrouping("shape-gradient-angle") }
                            })
                            Text("\(Int(shapeGradientAngleBinding(for: index).wrappedValue))°").font(.caption.monospacedDigit()).frame(width: 36)
                        }
                    }
                default:
                    ColorPicker("Shape fill", selection: elementColorBinding(for: index))
                }
            } else {
                ColorPicker("Foreground", selection: elementColorBinding(for: index))
            }
            if element.kind == .progress || element.kind == .gauge {
                TextField("Value (0–100)", text: binding(for: index, keyPath: \.content), onEditingChanged: { editing in
                    if editing { history.beginGrouping("element-value", current: document) }
                    else { history.endGrouping("element-value") }
                })
                    .keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                Text("Enter 0–1, 0–100, or a percentage.").font(.caption2).foregroundStyle(.secondary)
            }
            if element.kind == .chart {
                Picker("Chart type", selection: chartTypeBinding(for: index)) {
                    Text("Line").tag(WidgetChartType.line)
                    Text("Bar").tag(WidgetChartType.bar)
                }
                .pickerStyle(.segmented)
                TextField("Values (comma-separated)", text: chartValuesBinding(for: index), onEditingChanged: { editing in
                    if editing { history.beginGrouping("chart-values", current: document) }
                    else { history.endGrouping("chart-values") }
                })
                    .keyboardType(.numbersAndPunctuation).textFieldStyle(.roundedBorder)
                Text("Enter up to 24 non-negative values.").font(.caption2).foregroundStyle(.secondary)
            }
            if element.kind == .countdown {
                DatePicker("Target", selection: countdownDateBinding(for: index), displayedComponents: [.date, .hourAndMinute])
                Text("The widget timer updates automatically.").font(.caption2).foregroundStyle(.secondary)
            }
            if element.kind == .image {
                Picker("Image fit", selection: imageModeBinding(for: index)) {
                    Text("Fill / Crop").tag(ImageContentMode.fill)
                    Text("Fit / Contain").tag(ImageContentMode.fit)
                }
                .pickerStyle(.segmented)
                Picker("Crop position", selection: imageAlignmentBinding(for: index)) {
                    ForEach(ImageAlignment.allCases) { alignment in
                        Text(alignment.title).tag(alignment)
                    }
                }
                .pickerStyle(.menu)
            }
            if element.kind == .text {
                HStack {
                    Text("Font size").font(.caption)
                    Slider(value: binding(for: index, keyPath: \.style.fontSize), in: 8...48, step: 1, onEditingChanged: { editing in
                        if editing { history.beginGrouping("font-size", current: document) }
                        else { history.endGrouping("font-size") }
                    })
                    Text("\(Int(element.style.fontSize))").font(.caption.monospacedDigit()).frame(width: 28)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Font size")
                .accessibilityIdentifier("editor-font-size-control")
                Picker("Weight", selection: binding(for: index, keyPath: \.style.fontWeight)) {
                    ForEach(["ultralight", "light", "regular", "medium", "semibold", "bold", "heavy", "black"], id: \.self) { weight in
                        Text(weight.capitalized).tag(weight)
                    }
                }
                .pickerStyle(.menu)
                Picker("Typeface", selection: binding(for: index, keyPath: \.style.fontDesign)) {
                    Text("Default").tag("default")
                    Text("Rounded").tag("rounded")
                    Text("Serif").tag("serif")
                    Text("Monospaced").tag("monospaced")
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Line height").font(.caption)
                    Slider(value: binding(for: index, keyPath: \.style.lineHeightMultiple), in: 1.0...2.0, step: 0.05, onEditingChanged: { editing in
                        if editing { history.beginGrouping("line-height", current: document) }
                        else { history.endGrouping("line-height") }
                    })
                    Text(String(format: "%.2f", element.style.lineHeightMultiple)).font(.caption.monospacedDigit()).frame(width: 40)
                }
                HStack {
                    Text("Tracking").font(.caption)
                    Slider(value: binding(for: index, keyPath: \.style.letterSpacing), in: -2...8, step: 0.5, onEditingChanged: { editing in
                        if editing { history.beginGrouping("letter-spacing", current: document) }
                        else { history.endGrouping("letter-spacing") }
                    })
                    Text(String(format: "%.1f", element.style.letterSpacing)).font(.caption.monospacedDigit()).frame(width: 36)
                }
                Picker("Transform", selection: binding(for: index, keyPath: \.style.textTransform)) {
                    Text("None").tag(TextTransform.none)
                    Text("UPPER").tag(TextTransform.uppercase)
                    Text("lower").tag(TextTransform.lowercase)
                    Text("Title").tag(TextTransform.capitalized)
                }
                .pickerStyle(.segmented)
                Picker("Truncate", selection: binding(for: index, keyPath: \.style.truncationMode)) {
                    Text("Tail").tag(TextTruncationMode.tail)
                    Text("Middle").tag(TextTruncationMode.middle)
                    Text("Head").tag(TextTruncationMode.head)
                }
                .pickerStyle(.segmented)
                Picker("Vertical", selection: binding(for: index, keyPath: \.style.verticalAlignment)) {
                    Text("Top").tag(TextVerticalAlignment.top)
                    Text("Center").tag(TextVerticalAlignment.center)
                    Text("Bottom").tag(TextVerticalAlignment.bottom)
                }
                .pickerStyle(.segmented)
                Toggle("Dynamic Type sizing", isOn: binding(for: index, keyPath: \.style.usesDynamicType))
            }
            colorPaletteRow(for: index)
            if element.kind == .shape {
                HStack {
                    Text("Corner radius").font(.caption)
                    Slider(value: binding(for: index, keyPath: \.style.cornerRadius), in: 0...48, step: 1, onEditingChanged: { editing in
                        if editing { history.beginGrouping("corner-radius", current: document) }
                        else { history.endGrouping("corner-radius") }
                    })
                    Text("\(Int(element.style.cornerRadius))").font(.caption.monospacedDigit()).frame(width: 24)
                }
                HStack {
                    Text("Border").font(.caption)
                    Slider(value: binding(for: index, keyPath: \.style.borderWidth), in: 0...8, step: 0.5, onEditingChanged: { editing in
                        if editing { history.beginGrouping("border-width", current: document) }
                        else { history.endGrouping("border-width") }
                    })
                    Text("\(element.style.borderWidth, specifier: "%.1f")").font(.caption.monospacedDigit()).frame(width: 28)
                    ColorPicker("Border color", selection: elementBorderColorBinding(for: index)).labelsHidden()
                }
            }
            HStack {
                Text("Opacity").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.opacity), in: 0...1, step: 0.05, onEditingChanged: { editing in
                    if editing { history.beginGrouping("opacity", current: document) }
                    else { history.endGrouping("opacity") }
                })
                Text("\(Int(element.style.opacity * 100))%").font(.caption.monospacedDigit()).frame(width: 38)
            }
            HStack {
                Text("Shadow").font(.caption)
                ColorPicker("Shadow color", selection: elementShadowColorBinding(for: index)).labelsHidden()
                Spacer()
                Text(element.style.shadowHex == nil ? "Off" : "On").font(.caption2).foregroundStyle(.secondary)
            }
            HStack {
                Text("Blur").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.shadowRadius), in: 0...24, step: 1, onEditingChanged: { editing in
                    if editing { history.beginGrouping("shadow-radius", current: document) }
                    else { history.endGrouping("shadow-radius") }
                })
                Text("\(Int(element.style.shadowRadius))").font(.caption.monospacedDigit()).frame(width: 24)
            }
            HStack {
                Text("Shadow X").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.shadowX), in: -20...20, step: 1, onEditingChanged: { editing in
                    if editing { history.beginGrouping("shadow-x", current: document) }
                    else { history.endGrouping("shadow-x") }
                })
                Text("\(Int(element.style.shadowX))").font(.caption.monospacedDigit()).frame(width: 24)
            }
            HStack {
                Text("Shadow Y").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.shadowY), in: -20...20, step: 1, onEditingChanged: { editing in
                    if editing { history.beginGrouping("shadow-y", current: document) }
                    else { history.endGrouping("shadow-y") }
                })
                Text("\(Int(element.style.shadowY))").font(.caption.monospacedDigit()).frame(width: 24)
            }
            HStack(spacing: 10) {
                frameField("X", value: binding(for: index, keyPath: \.frame.x), disabled: element.isLocked)
                frameField("Y", value: binding(for: index, keyPath: \.frame.y), disabled: element.isLocked)
                frameField("W", value: binding(for: index, keyPath: \.frame.width), disabled: element.isLocked)
                frameField("H", value: binding(for: index, keyPath: \.frame.height), disabled: element.isLocked)
            }
            .disabled(element.isLocked)
            .opacity(element.isLocked ? 0.45 : 1)
            HStack {
                Button("Send Back", systemImage: "square.2.layers.3d.down.backward") { moveLayer(element.id, direction: -1) }.disabled(index == 0)
                Button("Bring Forward", systemImage: "square.2.layers.3d.up.forward") { moveLayer(element.id, direction: 1) }.disabled(index == document.elements.count - 1)
                Spacer()
                Button("Delete", systemImage: "trash", role: .destructive) { delete(element.id) }
            }.font(.caption)
        }
        .padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private enum FillMode: String, CaseIterable, Hashable {
        case solid
        case linear
        case radial
    }

    private var backgroundInspector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CANVAS BACKGROUND")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                backgroundModeButton("Solid", mode: .solid)
                backgroundModeButton("Gradient", mode: .linear)
                backgroundModeButton("Radial", mode: .radial)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("background-fill-picker")

            switch document.background {
            case .linearGradient, .radialGradient:
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Start").font(.caption)
                        ColorPicker("Start", selection: backgroundGradientStopBinding(stop: 0))
                            .labelsHidden()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("End").font(.caption)
                        ColorPicker("End", selection: backgroundGradientStopBinding(stop: 1))
                            .labelsHidden()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if case .linearGradient = document.background {
                    HStack {
                        Text("Angle").font(.caption)
                        Slider(value: backgroundGradientAngleBinding, in: 0...360, step: 15, onEditingChanged: { editing in
                            if editing { history.beginGrouping("background-gradient-angle", current: document) }
                            else { history.endGrouping("background-gradient-angle") }
                        })
                        Text("\(Int(backgroundGradientAngleBinding.wrappedValue))°")
                            .font(.caption.monospacedDigit())
                            .frame(width: 36)
                    }
                    .frame(maxWidth: .infinity)
                }
            case .solid:
                ColorPicker("Background", selection: backgroundColorBinding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            DisclosureGroup("Image & overlay") {
                let hasBackgroundImage: Bool = document.backgroundImageAssetID != nil
                HStack(spacing: 10) {
                    PhotosPicker(selection: $selectedBackgroundPhoto, matching: .images, photoLibrary: .shared()) {
                        Label(
                            hasBackgroundImage ? "Replace Background" : "Background Image",
                            systemImage: "photo.on.rectangle"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("background-image-picker")
                    if document.backgroundImageAssetID != nil {
                        Button("Clear", role: .destructive) {
                            clearBackgroundImage()
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("background-image-clear")
                    }
                }

                if document.backgroundImageAssetID != nil {
                    Picker("Image fit", selection: backgroundImageModeBinding) {
                        Text("Fill / Crop").tag(ImageContentMode.fill)
                        Text("Fit / Contain").tag(ImageContentMode.fit)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("background-image-mode")
                }

                HStack {
                    Text("Overlay").font(.caption)
                    ColorPicker("Overlay", selection: backgroundOverlayColorBinding).labelsHidden()
                    Slider(value: backgroundOverlayOpacityBinding, in: 0...1, step: 0.05, onEditingChanged: { editing in
                        if editing { history.beginGrouping("background-overlay-opacity", current: document) }
                        else { history.endGrouping("background-overlay-opacity") }
                    })
                    Text("\(Int(document.backgroundOverlayOpacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 40)
                }
                .accessibilityIdentifier("background-overlay-controls")
            }
            .font(.caption.weight(.semibold))
            .accessibilityIdentifier("background-image-overlay-group")
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func backgroundModeButton(_ title: String, mode: FillMode) -> some View {
        let isSelected = backgroundFillModeBinding.wrappedValue == mode
        let identifier: String = {
            switch mode {
            case .solid: return "background-fill-solid"
            case .linear: return "background-fill-gradient"
            case .radial: return "background-fill-radial"
            }
        }()
        return Button {
            backgroundFillModeBinding.wrappedValue = mode
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(
                            isSelected ? Color.accentColor : Color.secondary.opacity(0.25),
                            lineWidth: 1
                        )
                }
                .contentShape(Rectangle())
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var backgroundFillModeBinding: Binding<FillMode> {
        Binding(
            get: {
                switch document.background {
                case .solid: return .solid
                case .linearGradient: return .linear
                case .radialGradient: return .radial
                }
            },
            set: { mode in
                checkpoint()
                let start = backgroundGradientStopHex(document.background, stop: 0, fallback: "#111318")
                let end: String = {
                    switch document.background {
                    case .linearGradient(let stops, _), .radialGradient(let stops, _, _, _, _):
                        return stops.indices.contains(1) ? stops[1].hex : "#4C6FFF"
                    case .solid:
                        return "#4C6FFF"
                    }
                }()
                let stops = [
                    GradientStop(location: 0, hex: start),
                    GradientStop(location: 1, hex: end)
                ]
                switch mode {
                case .solid:
                    document.background = .solid(hex: start)
                case .linear:
                    document.background = .linearGradient(stops: stops, angleDegrees: 0)
                case .radial:
                    document.background = .radialGradient(
                        stops: stops,
                        centerX: 0.5,
                        centerY: 0.5,
                        startRadius: 0.05,
                        endRadius: 0.85
                    )
                }
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private var backgroundGradientAngleBinding: Binding<Double> {
        Binding(
            get: { if case .linearGradient(_, let angle) = document.background { return angle }; return 0 },
            set: { value in
                checkpoint()
                if case .linearGradient(let stops, _) = document.background {
                    document.background = .linearGradient(stops: stops, angleDegrees: value)
                    commitAndSave()
                }
            }
        )
    }

    private func backgroundGradientStopBinding(stop: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: backgroundGradientStopHex(document.background, stop: stop, fallback: stop == 0 ? "#111318" : "#4C6FFF")) },
            set: { color in
                checkpoint()
                let hex = Self.hexString(from: color)
                switch document.background {
                case .linearGradient(var stops, let angle):
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = hex
                    document.background = .linearGradient(stops: stops, angleDegrees: angle)
                    commitAndSave()
                case .radialGradient(var stops, let centerX, let centerY, let startRadius, let endRadius):
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = hex
                    document.background = .radialGradient(
                        stops: stops,
                        centerX: centerX,
                        centerY: centerY,
                        startRadius: startRadius,
                        endRadius: endRadius
                    )
                    commitAndSave()
                case .solid:
                    break
                }
            }
        )
    }

    private func backgroundGradientStopHex(_ fill: WidgetCore.FillStyle, stop: Int, fallback: String) -> String {
        if case .linearGradient(let stops, _) = fill, stops.indices.contains(stop) { return stops[stop].hex }
        if case .radialGradient(let stops, _, _, _, _) = fill, stops.indices.contains(stop) { return stops[stop].hex }
        if case .solid(let hex) = fill, stop == 0 { return hex }
        return fallback
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: {
                switch document.background {
                case .solid(let hex): Color(hex: hex)
                case .linearGradient(let stops, _), .radialGradient(let stops, _, _, _, _): Color(hex: stops.first?.hex ?? "#111318")
                }
            },
            set: { color in
                checkpoint()
                document.background = .solid(hex: Self.hexString(from: color))
                commitAndSave()
            }
        )
    }

    private func elementColorBinding(for index: Int) -> Binding<Color> {
        let id = document.elements[index].id
        let fallback: Color = {
            let element = document.elements[index]
            if element.kind == .shape {
                switch element.style.fill {
                case .solid(let hex): return Color(hex: hex)
                case .linearGradient(let stops, _), .radialGradient(let stops, _, _, _, _): return Color(hex: stops.first?.hex ?? "#4C6FFF")
                case nil: return Color(hex: element.style.foregroundHex ?? "#4C6FFF")
                }
            }
            return Color(hex: element.style.foregroundHex ?? "#FFFFFF")
        }()
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                let element = document.elements[idx]
                if element.kind == .shape {
                    switch element.style.fill {
                    case .solid(let hex): return Color(hex: hex)
                    case .linearGradient(let stops, _), .radialGradient(let stops, _, _, _, _): return Color(hex: stops.first?.hex ?? "#4C6FFF")
                    case nil: return Color(hex: element.style.foregroundHex ?? "#4C6FFF")
                    }
                }
                return Color(hex: element.style.foregroundHex ?? "#FFFFFF")
            },
            set: { color in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                let hex = Self.hexString(from: color)
                if document.elements[idx].kind == .shape {
                    document.elements[idx].style.fill = .solid(hex: hex)
                } else {
                    document.elements[idx].style.foregroundHex = hex
                }
                commitAndSave()
            }
        )
    }

    private func shapeFillModeBinding(for index: Int) -> Binding<FillMode> {
        let id = document.elements[index].id
        let fallback: FillMode = {
            switch document.elements[index].style.fill {
            case .some(.linearGradient): return .linear
            case .some(.radialGradient): return .radial
            default: return .solid
            }
        }()
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                switch document.elements[idx].style.fill {
                case .some(.linearGradient): return .linear
                case .some(.radialGradient): return .radial
                default: return .solid
                }
            },
            set: { mode in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                let start = shapeGradientStopHex(for: idx, stop: 0)
                let end: String = {
                    switch document.elements[idx].style.fill {
                    case .some(.linearGradient(let stops, _)), .some(.radialGradient(let stops, _, _, _, _)):
                        return stops.indices.contains(1) ? stops[1].hex : "#111318"
                    default:
                        return "#111318"
                    }
                }()
                let stops = [
                    GradientStop(location: 0, hex: start),
                    GradientStop(location: 1, hex: end)
                ]
                switch mode {
                case .solid:
                    document.elements[idx].style.fill = .solid(hex: start)
                case .linear:
                    document.elements[idx].style.fill = .linearGradient(stops: stops, angleDegrees: 0)
                case .radial:
                    document.elements[idx].style.fill = .radialGradient(
                        stops: stops,
                        centerX: 0.5,
                        centerY: 0.5,
                        startRadius: 0.05,
                        endRadius: 0.85
                    )
                }
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func shapeGradientStopHex(for index: Int, stop: Int) -> String {
        switch document.elements[index].style.fill {
        case .some(.linearGradient(let stops, _)):
            if stops.indices.contains(stop) { return stops[stop].hex }
        case .some(.radialGradient(let stops, _, _, _, _)):
            if stops.indices.contains(stop) { return stops[stop].hex }
        case .some(.solid(let hex)):
            return hex
        case .none:
            break
        }
        return document.elements[index].style.foregroundHex ?? (stop == 0 ? "#4C6FFF" : "#111318")
    }

    private func shapeGradientStopBinding(for index: Int, stop: Int) -> Binding<Color> {
        let id = document.elements[index].id
        let fallback: Color = Color(hex: shapeGradientStopHex(for: index, stop: stop))
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return Color(hex: shapeGradientStopHex(for: idx, stop: stop))
            },
            set: { color in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                let hex = Self.hexString(from: color)
                switch document.elements[idx].style.fill {
                case .some(.linearGradient(var stops, let angle)):
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = hex
                    document.elements[idx].style.fill = .linearGradient(stops: stops, angleDegrees: angle)
                    commitAndSave()
                case .some(.radialGradient(var stops, let centerX, let centerY, let startRadius, let endRadius)):
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = hex
                    document.elements[idx].style.fill = .radialGradient(
                        stops: stops,
                        centerX: centerX,
                        centerY: centerY,
                        startRadius: startRadius,
                        endRadius: endRadius
                    )
                    commitAndSave()
                default:
                    break
                }
            }
        )
    }

    private func shapeGradientAngleBinding(for index: Int) -> Binding<Double> {
        let id = document.elements[index].id
        let fallback: Double = {
            if case .some(.linearGradient(_, let angle)) = document.elements[index].style.fill { return angle }
            return 0
        }()
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                if case .some(.linearGradient(_, let angle)) = document.elements[idx].style.fill { return angle }
                return 0
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                if case .some(.linearGradient(let stops, _)) = document.elements[idx].style.fill {
                    document.elements[idx].style.fill = .linearGradient(stops: stops, angleDegrees: value)
                    commitAndSave()
                }
            }
        )
    }

    private func textAlignmentBinding(for index: Int) -> Binding<String> {
        let id = document.elements[index].id
        let fallback: String = document.elements[index].textAlignment ?? "leading"
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].textAlignment ?? "leading"
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].textAlignment = value
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func elementShadowColorBinding(for index: Int) -> Binding<Color> {
        let id = document.elements[index].id
        let fallback: Color = Color(hex: document.elements[index].style.shadowHex ?? "#000000")
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return Color(hex: document.elements[idx].style.shadowHex ?? "#000000")
            },
            set: { color in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].style.shadowHex = Self.hexString(from: color)
                if document.elements[idx].style.shadowRadius == 0 {
                    document.elements[idx].style.shadowRadius = 6
                }
                commitAndSave()
            }
        )
    }

    private func elementBorderColorBinding(for index: Int) -> Binding<Color> {
        let id = document.elements[index].id
        let fallback: Color = Color(hex: document.elements[index].style.borderHex ?? "#FFFFFF")
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return Color(hex: document.elements[idx].style.borderHex ?? "#FFFFFF")
            },
            set: { color in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].style.borderHex = Self.hexString(from: color)
                if document.elements[idx].style.borderWidth == 0 {
                    document.elements[idx].style.borderWidth = 1
                }
                commitAndSave()
            }
        )
    }

    private static func hexString(from color: Color) -> String {
        let uiColor = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return "#FFFFFF" }
        return String(format: "#%02X%02X%02X",
                      Int((red * 255).rounded()),
                      Int((green * 255).rounded()),
                      Int((blue * 255).rounded()))
    }

    private func imageModeBinding(for index: Int) -> Binding<ImageContentMode> {
        let id = document.elements[index].id
        let fallback: ImageContentMode = document.elements[index].imageContentMode ?? .fill
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].imageContentMode ?? .fill
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].imageContentMode = value
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func imageAlignmentBinding(for index: Int) -> Binding<ImageAlignment> {
        let id = document.elements[index].id
        let fallback: ImageAlignment = document.elements[index].imageAlignment ?? .center
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].imageAlignment ?? .center
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].imageAlignment = value
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func frameField(_ title: String, value: Binding<Double>, disabled: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number.precision(.fractionLength(2)))
                .keyboardType(.decimalPad).textFieldStyle(.roundedBorder).font(.caption.monospacedDigit())
                .disabled(disabled)
        }.frame(maxWidth: .infinity)
    }

    private func binding<Value>(for index: Int, keyPath: WritableKeyPath<DesignElement, Value>) -> Binding<Value> {
        let id = document.elements[index].id
        let fallback: Value = document.elements[index][keyPath: keyPath]
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx][keyPath: keyPath]
            },
            set: { newValue in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx][keyPath: keyPath] = newValue
                clampFrame(at: idx)
            }
        )
    }

    private var canvasAspect: CGFloat {
        CGFloat(document.family.previewAspectRatio)
    }

    private var canvasCornerRadius: CGFloat {
        CGFloat(document.family.previewCornerRadius)
    }

    private func checkpoint() {
        history.checkpoint(document)
    }

    private func undo() {
        guard let previous = history.undo(current: document) else { return }
        document = previous
        synchronizeSelection()
    }

    private func redo() {
        guard let next = history.redo(current: document) else { return }
        document = next
        synchronizeSelection()
    }

    private func synchronizeSelection() {
        let synced = EditorDocumentOperations.synchronizedSelection(
            selectedID: selectedID,
            selectedLayerIDs: selectedLayerIDs,
            multiSelectionEnabled: multiSelectionEnabled,
            in: document.elements
        )
        selectedID = synced.selectedID
        selectedLayerIDs = synced.selectedLayerIDs
        multiSelectionEnabled = synced.multiSelectionEnabled
    }

    private func selectCreatedElement(_ id: UUID) {
        selectedID = id
        selectedLayerIDs = [id]
    }

    private func saveSelectedStyle() {
        guard let index = selectedIndex,
              let updated = DocumentLibraryOperations.upsertSavedStyle(
                document,
                name: newStyleName,
                style: document.elements[index].style
              ) else { return }
        checkpoint()
        document = updated
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func applySavedStyle(_ preset: SavedStyle, to index: Int) {
        guard document.elements.indices.contains(index) else { return }
        checkpoint()
        document.elements[index].style = preset.style
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func deleteSavedStyle(_ styleID: UUID) {
        guard let updated = DocumentLibraryOperations.deleteSavedStyle(document, styleID: styleID) else { return }
        checkpoint()
        document = updated
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func layerNameBinding(for index: Int) -> Binding<String> {
        let id = document.elements[index].id
        let fallback: String = document.elements[index].name ?? ""
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].name ?? ""
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                if let renamed = EditorTransformOperations.renameElement(
                    document.elements,
                    id: document.elements[idx].id,
                    name: value
                ) {
                    document.elements = renamed
                }
                commitAndSave()
            }
        )
    }

    private func layerLockBinding(for index: Int) -> Binding<Bool> {
        let id = document.elements[index].id
        let fallback: Bool = document.elements[index].isLocked
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].isLocked
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                guard let updated = EditorTransformOperations.setLocked(
                    document.elements,
                    selectedIDs: [document.elements[idx].id],
                    isLocked: value
                ) else { return }
                checkpoint()
                document.elements = updated
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func aspectLockBinding(for index: Int) -> Binding<Bool> {
        let id = document.elements[index].id
        let fallback: Bool = document.elements[index].aspectRatioLocked
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return document.elements[idx].aspectRatioLocked
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                guard let updated = EditorTransformOperations.setAspectRatioLocked(
                    document.elements,
                    selectedIDs: [document.elements[idx].id],
                    locked: value
                ) else { return }
                checkpoint()
                document.elements = updated
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func setVisibleFamilies(_ families: [WidgetFamily]?, for index: Int) {
        guard let updated = EditorTransformOperations.setVisibleFamilies(
            document.elements,
            selectedIDs: [document.elements[index].id],
            families: families
        ) else { return }
        checkpoint()
        document.elements = updated
        commitAndSave()
        WidgetSyntaxFeedback.selection()
    }

    private func toggleVisibleFamily(_ family: WidgetFamily, for index: Int) {
        var families = Set(document.elements[index].visibleFamilies ?? WidgetFamily.allCases)
        if families.contains(family) {
            families.remove(family)
        } else {
            families.insert(family)
        }
        let next: [WidgetFamily]? = families.count == WidgetFamily.allCases.count
            ? nil
            : WidgetFamily.allCases.filter { families.contains($0) }
        setVisibleFamilies(next, for: index)
    }

    @ViewBuilder
    private func colorPaletteRow(for index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("COLOR PRESETS").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ColorUtilities.brandPalette, id: \.self) { hex in
                        Button {
                            checkpoint()
                            if document.elements[index].kind == .shape {
                                document.elements[index].style.fill = .solid(hex: hex)
                            } else {
                                document.elements[index].style.foregroundHex = hex
                            }
                            commitAndSave()
                            WidgetSyntaxFeedback.selection()
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 22, height: 22)
                                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Color \(hex)")
                    }
                }
            }
            TextField("Hex", text: hexColorDraftBinding(for: index), onEditingChanged: { editing in
                if editing {
                    hexDraftElementID = document.elements[index].id
                    hexColorDraft = currentHexString(for: index)
                    history.beginGrouping("hex-color", current: document)
                } else {
                    commitHexDraft(for: index)
                    history.endGrouping("hex-color")
                }
            })
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.caption.monospaced())
                .accessibilityIdentifier("editor-hex-color")
                .onSubmit { commitHexDraft(for: index) }
        }
    }

    private func currentHexString(for index: Int) -> String {
        if document.elements[index].kind == .shape {
            return FillStyleRendering.representativeHex(
                document.elements[index].style.fill ?? .solid(hex: "#FFFFFF"),
                fallback: "#FFFFFF"
            )
        }
        return document.elements[index].style.foregroundHex ?? "#FFFFFF"
    }

    private func hexColorDraftBinding(for index: Int) -> Binding<String> {
        let id = document.elements[index].id
        let fallback: String = currentHexString(for: index)
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                if hexDraftElementID == document.elements[idx].id {
                    return hexColorDraft
                }
                return currentHexString(for: idx)
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                hexDraftElementID = document.elements[idx].id
                hexColorDraft = value
            }
        )
    }

    private func commitHexDraft(for index: Int) {
        guard document.elements.indices.contains(index),
              let hex = ColorUtilities.normalizeHex(hexColorDraft) else {
            hexColorDraft = currentHexString(for: index)
            return
        }
        checkpoint()
        if document.elements[index].kind == .shape {
            document.elements[index].style.fill = .solid(hex: hex)
        } else {
            document.elements[index].style.foregroundHex = hex
        }
        hexColorDraft = hex
        commitAndSave()
    }

    private func commitAndSave() { document.updatedAt = .now; onSave(document) }

    private func addText() {
        checkpoint()
        let item = DesignElement(kind: .text, frame: .init(x: 0.12, y: 0.14, width: 0.72, height: 0.22), content: "Your text", style: ElementStyle(foregroundHex: "#FFFFFF", fontSize: 20, fontWeight: "bold"))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func addShape() {
        checkpoint()
        let item = DesignElement(kind: .shape, frame: .init(x: 0.18, y: 0.38, width: 0.64, height: 0.3), style: ElementStyle(fill: .linearGradient(stops: [.init(location: 0, hex: "#6C63FF"), .init(location: 1, hex: "#39D6C5")], angleDegrees: 35), foregroundHex: "#6C63FF", cornerRadius: 20))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    @MainActor private func importPhoto(_ item: PhotosPickerItem, asBackground: Bool) async {
        isImportingPhoto = true
        defer {
            isImportingPhoto = false
            selectedPhoto = nil
            selectedBackgroundPhoto = nil
        }
        do {
            guard let source = try await item.loadTransferable(type: Data.self),
                  let imageSource = CGImageSourceCreateWithData(source as CFData, nil) else {
                throw PhotoImportError.invalidImage
            }
            // Decode a transformed thumbnail instead of drawing the full-resolution
            // camera image into a bitmap. This bounds decoded memory on high-megapixel
            // photos while preserving EXIF orientation before JPEG encoding.
            let thumbnailOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                imageSource,
                0,
                thumbnailOptions as CFDictionary
            ) else {
                throw PhotoImportError.invalidImage
            }
            let image = UIImage(cgImage: thumbnail, scale: 1, orientation: .up)
            let outputSize = CGSize(width: CGFloat(thumbnail.width), height: CGFloat(thumbnail.height))
            let rendererFormat = UIGraphicsImageRendererFormat()
            rendererFormat.scale = 1
            rendererFormat.opaque = true
            let normalizedImage = UIGraphicsImageRenderer(size: outputSize, format: rendererFormat).image { _ in
                image.draw(in: CGRect(origin: .zero, size: outputSize))
            }
            let qualities: [CGFloat] = [0.88, 0.76, 0.62, 0.48, 0.32]
            var encoded: Data?
            for quality in qualities {
                if let candidate = normalizedImage.jpegData(compressionQuality: quality),
                   candidate.count <= AssetFileStore.maximumAssetBytes {
                    encoded = candidate
                    break
                }
            }
            guard let encoded else { throw PhotoImportError.imageTooLarge }
            guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier) else {
                throw PhotoImportError.sharedContainerUnavailable
            }
            let store = AssetFileStore(rootURL: container.appendingPathComponent("WidgetAssets", isDirectory: true))
            let asset = try store.importData(encoded, mimeType: "image/jpeg")
            checkpoint()
            document.assets.removeAll { $0.id == asset.id }
            document.assets.append(asset)
            if asBackground {
                let previousAssetID = document.backgroundImageAssetID
                document.backgroundImageAssetID = asset.id
                document.backgroundImageContentMode = document.backgroundImageContentMode ?? .fill
                if let previousAssetID,
                   previousAssetID != asset.id,
                   !document.elements.contains(where: { $0.assetID == previousAssetID }) {
                    document.assets.removeAll { $0.id == previousAssetID }
                }
            } else if let index = document.elements.firstIndex(where: { $0.id == selectedID && $0.kind == .image }) {
                let previousAssetID = document.elements[index].assetID
                document.elements[index].assetID = asset.id
                if let previousAssetID,
                   previousAssetID != document.backgroundImageAssetID,
                   !document.elements.contains(where: { $0.id != document.elements[index].id && $0.assetID == previousAssetID }) {
                    document.assets.removeAll { $0.id == previousAssetID }
                }
            } else {
                let element = DesignElement(kind: .image,
                    frame: .init(x: 0.12, y: 0.16, width: 0.76, height: 0.68),
                    content: "", assetID: asset.id, imageContentMode: .fill, imageAlignment: .center)
                document.elements.append(element)
                selectCreatedElement(element.id)
            }
            commitAndSave()
            WidgetSyntaxFeedback.success()
        } catch {
            photoImportError = error.localizedDescription
            WidgetSyntaxFeedback.warning()
        }
    }

    private func clearBackgroundImage() {
        guard let assetID = document.backgroundImageAssetID else { return }
        checkpoint()
        document.backgroundImageAssetID = nil
        if !document.elements.contains(where: { $0.assetID == assetID }) {
            document.assets.removeAll { $0.id == assetID }
        }
        commitAndSave()
        WidgetSyntaxFeedback.destructive()
    }

    private var backgroundImageModeBinding: Binding<ImageContentMode> {
        Binding(
            get: { document.backgroundImageContentMode ?? .fill },
            set: { mode in
                checkpoint()
                document.backgroundImageContentMode = mode
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private var backgroundOverlayColorBinding: Binding<Color> {
        Binding(
            get: { Color(hex: document.backgroundOverlayHex ?? "#000000") },
            set: { color in
                checkpoint()
                document.backgroundOverlayHex = Self.hexString(from: color)
                if document.backgroundOverlayOpacity <= 0 {
                    document.backgroundOverlayOpacity = 0.25
                }
                commitAndSave()
            }
        )
    }

    private var backgroundOverlayOpacityBinding: Binding<Double> {
        Binding(
            get: { document.backgroundOverlayOpacity },
            set: { value in
                let opacity = min(max(value, 0), 1)
                if opacity > 0, document.backgroundOverlayHex == nil {
                    document.backgroundOverlayHex = "#000000"
                }
                document.backgroundOverlayOpacity = opacity
                commitAndSave()
            }
        )
    }

    private enum PhotoImportError: LocalizedError {
        case invalidImage, imageTooLarge, sharedContainerUnavailable
        var errorDescription: String? {
            switch self {
            case .invalidImage: "The selected photo could not be decoded."
            case .imageTooLarge: "The photo is larger than the 10 MB widget asset limit after compression."
            case .sharedContainerUnavailable: "The Widget Syntax shared container is unavailable. Check the App Group entitlements."
            }
        }
    }

    private func addSymbol() {
        checkpoint()
        let item = DesignElement(kind: .symbol, frame: .init(x: 0.38, y: 0.38, width: 0.24, height: 0.24), content: "star.fill", style: ElementStyle(foregroundHex: "#FF6B5E"))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func addProgress(kind: ElementKind) {
        checkpoint()
        let item = DesignElement(kind: kind, frame: .init(x: 0.2, y: 0.42, width: 0.6, height: 0.16),
                                 content: "0.65", style: ElementStyle(foregroundHex: "#39D6C5"))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func addCountdown() {
        checkpoint()
        let target = Date.now.addingTimeInterval(86_400)
        let item = DesignElement(kind: .countdown, frame: .init(x: 0.12, y: 0.38, width: 0.76, height: 0.22),
                                 content: WidgetElementValue.countdownContent(for: target),
                                 style: ElementStyle(foregroundHex: "#FFFFFF", fontSize: 20, fontWeight: "semibold"))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func addSimpleElement(kind: ElementKind) {
        let frame: NormalizedRect
        let content: String
        switch kind {
        case .battery:
            frame = .init(x: 0.12, y: 0.12, width: 0.76, height: 0.2)
            content = ""
        case .clock:
            frame = .init(x: 0.12, y: 0.34, width: 0.76, height: 0.24)
            content = ""
        case .date:
            frame = .init(x: 0.12, y: 0.62, width: 0.76, height: 0.16)
            content = ""
        case .divider:
            frame = .init(x: 0.12, y: 0.82, width: 0.76, height: 0.04)
            content = ""
        default:
            return
        }
        checkpoint()
        let item = DesignElement(
            kind: kind,
            frame: frame,
            content: content,
            style: ElementStyle(
                foregroundHex: "#8F88FF",
                borderWidth: kind == .divider ? 2 : 0,
                fontSize: kind == .clock ? 26 : 16,
                fontWeight: kind == .clock ? "bold" : "medium"
            )
        )
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func chartTypeBinding(for index: Int) -> Binding<WidgetChartType> {
        let id = document.elements[index].id
        let fallback: WidgetChartType = WidgetChartData.type(from: document.elements[index].content)
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return WidgetChartData.type(from: document.elements[idx].content)
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].content = WidgetChartData.encode(type: value, valuesText: WidgetChartData.valuesText(from: document.elements[idx].content))
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func chartValuesBinding(for index: Int) -> Binding<String> {
        let id = document.elements[index].id
        let fallback: String = WidgetChartData.valuesText(from: document.elements[index].content)
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return WidgetChartData.valuesText(from: document.elements[idx].content)
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].content = WidgetChartData.encode(type: WidgetChartData.type(from: document.elements[idx].content), valuesText: value)
                commitAndSave()
            }
        )
    }

    private func addChart() {
        checkpoint()
        let item = DesignElement(kind: .chart,
            frame: .init(x: 0.12, y: 0.3, width: 0.76, height: 0.4),
            content: WidgetChartData.encode(type: .line, valuesText: "12, 18, 15, 24, 21, 32"),
            style: ElementStyle(foregroundHex: "#38D9FF"))
        document.elements.append(item)
        selectCreatedElement(item.id)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }
    private func countdownDateBinding(for index: Int) -> Binding<Date> {
        let id = document.elements[index].id
        let fallback: Date = WidgetElementValue.countdownDate(document.elements[index].content) ?? Date.now.addingTimeInterval(86_400)
        return Binding(
            get: {
                guard let idx = elementIndex(for: id),
                      document.elements.indices.contains(idx) else { return fallback }
                return WidgetElementValue.countdownDate(document.elements[idx].content) ?? Date.now.addingTimeInterval(86_400)
            },
            set: { value in
                guard let idx = elementIndex(for: id) else { return }
                checkpoint()
                document.elements[idx].content = WidgetElementValue.countdownContent(for: value)
                commitAndSave()
            }
        )
    }

    private var hasSelectedGroup: Bool {
        document.elements.contains { selectedLayerIDs.contains($0.id) && $0.groupID != nil }
    }

    private func selectLayer(_ id: UUID) {
        WidgetSyntaxFeedback.selection()
        if multiSelectionEnabled {
            if selectedLayerIDs.contains(id) { selectedLayerIDs.remove(id) }
            else { selectedLayerIDs.insert(id) }
            selectedID = selectedLayerIDs.first
        } else {
            selectedID = id
            if let groupID = document.elements.first(where: { $0.id == id })?.groupID {
                selectedLayerIDs = Set(document.elements.filter { $0.groupID == groupID }.map(\.id))
            } else {
                selectedLayerIDs = [id]
            }
        }
    }

    private func groupSelectedLayers() {
        guard let grouped = EditorDocumentOperations.groupElements(
            document,
            selectedIDs: selectedLayerIDs
        ) else { return }
        checkpoint()
        document = grouped
        selectedLayerIDs = Set(
            document.elements.filter { $0.groupID == document.groups.last?.id }.map(\.id)
        )
        selectedID = selectedLayerIDs.first
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func ungroupSelectedLayers() {
        guard let ungrouped = EditorDocumentOperations.ungroupElements(
            document,
            selectedIDs: selectedLayerIDs
        ) else { return }
        checkpoint()
        document = ungrouped
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func alignSelectedLayers(_ alignment: EditorAlignment) {
        guard selectedLayerIDs.count >= 2 else { return }
        checkpoint()
        document.elements = EditorLayoutOperations.align(document.elements, ids: selectedLayerIDs, to: alignment)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func distributeSelectedLayers(_ axis: EditorDistributionAxis) {
        guard selectedLayerIDs.count >= 3 else { return }
        checkpoint()
        document.elements = EditorLayoutOperations.distribute(document.elements, ids: selectedLayerIDs, along: axis)
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func reorderSelectedLayers(toFront: Bool) {
        guard let reordered = EditorDocumentOperations.reorderElements(
            document.elements,
            selectedIDs: selectedLayerIDs,
            toFront: toFront
        ) else { return }
        checkpoint()
        document.elements = reordered
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func moveSelectedLayers(direction: Int) {
        guard let reordered = EditorDocumentOperations.moveElementsInStack(
            document.elements,
            selectedIDs: selectedLayerIDs,
            direction: direction
        ) else { return }
        checkpoint()
        document.elements = reordered
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func deleteSelectedLayers() {
        let ids = activeSelectionIDs
        guard let deleted = EditorDocumentOperations.deleteElements(document, selectedIDs: ids) else {
            return
        }
        checkpoint()
        document = deleted
        selectedLayerIDs.removeAll()
        selectedID = nil
        commitAndSave()
        WidgetSyntaxFeedback.destructive()
    }

    private func copySelectedLayers() {
        let ids = EditorDocumentOperations.sanitizeSelection(activeSelectionIDs, in: document.elements)
        copiedElements = document.elements.filter { ids.contains($0.id) }
        let assetIDs = Set(copiedElements.compactMap(\.assetID))
        copiedAssets = document.assets.filter { assetIDs.contains($0.id) }
        WidgetSyntaxFeedback.selection()
    }

    private func pasteCopiedLayers() {
        guard let pasted = EditorDocumentOperations.pasteElements(
            document,
            clipboard: copiedElements,
            clipboardAssets: copiedAssets
        ) else { return }
        checkpoint()
        document = pasted.document
        selectedLayerIDs = Set(pasted.pastedIDs)
        multiSelectionEnabled = pasted.pastedIDs.count > 1
        selectedID = pasted.pastedIDs.last
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func duplicateSelectedLayers() {
        guard let duplicated = EditorDocumentOperations.duplicateElements(
            document,
            selectedIDs: activeSelectionIDs
        ) else { return }
        checkpoint()
        document = duplicated.document
        selectedLayerIDs = Set(duplicated.pastedIDs)
        multiSelectionEnabled = duplicated.pastedIDs.count > 1
        selectedID = duplicated.pastedIDs.last
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func toggleVisibility(_ id: UUID) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return }
        checkpoint(); document.elements[index].isVisible.toggle(); commitAndSave(); WidgetSyntaxFeedback.selection()
    }

    private func toggleLock(_ id: UUID) {
        guard let updated = EditorTransformOperations.setLocked(
            document.elements,
            selectedIDs: [id],
            isLocked: !(document.elements.first(where: { $0.id == id })?.isLocked ?? false)
        ) else { return }
        checkpoint()
        document.elements = updated
        commitAndSave()
        WidgetSyntaxFeedback.selection()
    }

    private func moveLayer(_ id: UUID, direction: Int) {
        guard let reordered = EditorDocumentOperations.moveElementsInStack(
            document.elements,
            selectedIDs: [id],
            direction: direction
        ) else { return }
        checkpoint()
        document.elements = reordered
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func duplicate(_ id: UUID) {
        let ids = EditorDocumentOperations.selectionIDs(
            for: id,
            in: document.elements,
            multiSelectionEnabled: false
        )
        guard let duplicated = EditorDocumentOperations.duplicateElements(
            document,
            selectedIDs: ids
        ) else { return }
        checkpoint()
        document = duplicated.document
        selectedLayerIDs = Set(duplicated.pastedIDs)
        multiSelectionEnabled = duplicated.pastedIDs.count > 1
        selectedID = duplicated.pastedIDs.last
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func delete(_ id: UUID) {
        guard let deleted = EditorDocumentOperations.deleteElements(document, selectedIDs: [id]) else {
            return
        }
        checkpoint()
        document = deleted
        selectedID = nil
        selectedLayerIDs.remove(id)
        synchronizeSelection()
        commitAndSave()
        WidgetSyntaxFeedback.destructive()
    }

    private func clampFrame(at index: Int) {
        var frame = document.elements[index].frame
        frame.width = min(max(frame.width, 0.03), 1); frame.height = min(max(frame.height, 0.03), 1)
        frame.x = min(max(frame.x, 0), 1 - frame.width); frame.y = min(max(frame.y, 0), 1 - frame.height)
        document.elements[index].frame = frame
    }

    private func icon(for kind: ElementKind) -> String {
        switch kind {
        case .text: "textformat"
        case .image: "photo"
        case .shape: "square"
        case .symbol: "star"
        case .progress, .gauge: "chart.bar"
        case .battery: "battery.75percent"
        case .countdown, .clock: "timer"
        case .date: "calendar"
        case .divider: "line.3.horizontal"
        case .chart: "chart.xyaxis.line"
        }
    }
}


private struct WidgetLayerRowVisual: View {
    let iconName: String
    let title: String
    let isVisible: Bool
    let isLocked: Bool
    let isSelected: Bool
    let onToggleVisibility: () -> Void
    let onToggleLock: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            layerIcon
            layerTitle
            lockButton
            visibilityButton
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isSelected ? WidgetSyntaxTheme.aqua.opacity(0.16) : Color.white.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 10))
        .overlay(selectionOutline)
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }

    private var layerIcon: some View {
        Image(systemName: iconName)
            .foregroundStyle(isSelected ? WidgetSyntaxTheme.silver : Color.secondary)
    }

    private var layerTitle: some View {
        Text(title)
            .lineLimit(1)
            .frame(maxWidth: 100)
    }

    private var lockButton: some View {
        Button(action: onToggleLock) {
            Image(systemName: isLocked ? "lock.fill" : "lock.open")
        }
        .accessibilityLabel(isLocked ? "Unlock layer" : "Lock layer")
        .accessibilityHint("Prevents moving or resizing this layer while locked")
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private var visibilityButton: some View {
        Button(action: onToggleVisibility) {
            Image(systemName: isVisible ? "eye" : "eye.slash")
        }
        .accessibilityLabel(isVisible ? "Hide layer" : "Show layer")
        .accessibilityHint("Changes whether this layer appears in the widget")
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    private var selectionOutline: some View {
        RoundedRectangle(cornerRadius: 10)
            .stroke(isSelected ? WidgetSyntaxTheme.silver.opacity(0.7) : Color.clear, lineWidth: 1)
    }
}

struct WidgetCanvas: View {
    @Binding var document: WidgetDesignDocument
    @Binding var selectedID: UUID?
    @Binding var selectedIDs: Set<UUID>
    let multiSelectionEnabled: Bool
    let cornerRadius: CGFloat
    let onGestureBegin: () -> Void
    // Empty-canvas quick-start actions. Optional so non-editing surfaces
    // (device preview) can omit them and show no quick-start card.
    var onAddText: (() -> Void)?
    var onAddShape: (() -> Void)?
    var onAddSymbol: (() -> Void)?
    @State private var activeGestureID: UUID?
    @State private var gestureStartFrames: [UUID: NormalizedRect] = [:]
    @State private var gestureStartRotations: [UUID: Double] = [:]
    @State private var canvasZoom: CGFloat = 1
    @State private var canvasPan: CGSize = .zero
    @GestureState private var magnifyBy: CGFloat = 1
    @GestureState private var panBy: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                background
                if document.canvasSettings.showGrid {
                    canvasGrid(size: geometry.size)
                }
                ForEach(EditorTransformOperations.elementsVisible(in: document, family: document.family)) { element in
                    layer(element, canvasSize: geometry.size)
                }
            }
            .scaleEffect(canvasZoom * magnifyBy)
            .offset(
                x: canvasPan.width + panBy.width,
                y: canvasPan.height + panBy.height
            )
            .gesture(
                SimultaneousGesture(
                    MagnificationGesture()
                        .updating($magnifyBy) { value, state, _ in state = value }
                        .onEnded { value in
                            canvasZoom = min(max(canvasZoom * value, 0.75), 2.5)
                        },
                    DragGesture()
                        .updating($panBy) { value, state, _ in
                            guard canvasZoom * magnifyBy > 1.01 else { return }
                            state = value.translation
                        }
                        .onEnded { value in
                            guard canvasZoom > 1.01 else {
                                canvasPan = .zero
                                return
                            }
                            canvasPan.width += value.translation.width
                            canvasPan.height += value.translation.height
                            let maxOffset = geometry.size.width * (canvasZoom - 1) * 0.5
                            let maxOffsetY = geometry.size.height * (canvasZoom - 1) * 0.5
                            canvasPan.width = min(max(canvasPan.width, -maxOffset), maxOffset)
                            canvasPan.height = min(max(canvasPan.height, -maxOffsetY), maxOffsetY)
                        }
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
            .overlay(alignment: .topTrailing) {
                canvasChrome
                    .padding(8)
            }
            .overlay {
                if document.elements.isEmpty,
                   let onAddText, let onAddShape, let onAddSymbol {
                    emptyCanvasQuickStart(
                        onAddText: onAddText,
                        onAddShape: onAddShape,
                        onAddSymbol: onAddSymbol
                    )
                }
            }
        }
    }

    private func emptyCanvasQuickStart(
        onAddText: @escaping () -> Void,
        onAddShape: @escaping () -> Void,
        onAddSymbol: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
            VStack(spacing: 4) {
                Text("Start building your widget")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Add your first element to the canvas.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))
            }
            HStack(spacing: 8) {
                quickStartButton("Text", systemImage: "textformat", identifier: "empty-canvas-add-text", action: onAddText)
                quickStartButton("Shape", systemImage: "square", identifier: "empty-canvas-add-shape", action: onAddShape)
                quickStartButton("Symbol", systemImage: "star", identifier: "empty-canvas-add-symbol", action: onAddSymbol)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        }
        .padding(20)
        .accessibilityElement(children: .contain)
    }

    private func quickStartButton(
        _ title: String,
        systemImage: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(WidgetSyntaxTheme.primaryAccentText, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var canvasChrome: some View {
        HStack(spacing: 6) {
            Button {
                onGestureBegin()
                document.canvasSettings.showGrid.toggle()
            } label: {
                Image(systemName: document.canvasSettings.showGrid ? "grid" : "grid")
                    .opacity(document.canvasSettings.showGrid ? 1 : 0.45)
            }
            .accessibilityLabel(document.canvasSettings.showGrid ? "Hide grid" : "Show grid")
            .accessibilityIdentifier("editor-toggle-grid")
            Button {
                canvasZoom = 1
                canvasPan = .zero
            } label: {
                Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
            }
            .accessibilityLabel("Reset canvas zoom")
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .tint(.white)
    }

    private func canvasGrid(size: CGSize) -> some View {
        let step = max(document.canvasSettings.snapIncrement, 0.025)
        return Canvas { context, canvasSize in
            var path = Path()
            var x = step
            while x < 1 {
                let px = canvasSize.width * x
                path.move(to: CGPoint(x: px, y: 0))
                path.addLine(to: CGPoint(x: px, y: canvasSize.height))
                x += step
            }
            var y = step
            while y < 1 {
                let py = canvasSize.height * y
                path.move(to: CGPoint(x: 0, y: py))
                path.addLine(to: CGPoint(x: canvasSize.width, y: py))
                y += step
            }
            context.stroke(path, with: .color(.white.opacity(0.08)), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder private var background: some View {
        FillStyleRendering.documentBackground(
            document,
            image: FillStyleRendering.loadBackgroundImage(for: document)
        )
    }

    @ViewBuilder
    private func layerBase(_ element: DesignElement, canvasSize: CGSize) -> some View {
        elementView(element)
            .frame(width: canvasSize.width * element.frame.width,
                   height: canvasSize.height * element.frame.height)
            .clipped()
            .shadow(color: Color(hex: element.style.shadowHex ?? "#000000")
                        .opacity(element.style.shadowHex == nil ? 0 : 0.7),
                    radius: element.style.shadowRadius,
                    x: element.style.shadowX, y: element.style.shadowY)
            .contentShape(Rectangle())
            .rotationEffect(.degrees(element.rotationDegrees))
    }

    @ViewBuilder
    private func layerWithGestures(_ base: some View, element: DesignElement, canvasSize: CGSize) -> some View {
        base
            .onTapGesture {
                WidgetSyntaxFeedback.selection()
                if multiSelectionEnabled {
                    if selectedIDs.contains(element.id) { selectedIDs.remove(element.id) }
                    else { selectedIDs.insert(element.id) }
                    selectedID = selectedIDs.first
                } else {
                    selectedID = element.id
                    selectedIDs = selectionIDs(for: element.id)
                }
            }
            .gesture(element.isLocked ? nil : moveGesture(for: element, canvasSize: canvasSize))
    }

    @ViewBuilder
    private func layerWithOverlays(_ base: some View, element: DesignElement, canvasSize: CGSize, isSelected: Bool, resizeHandleOffset: CGSize) -> some View {
        base
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 5).stroke(WidgetSyntaxTheme.aqua, lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected && !element.isLocked {
                    // Compact visible handle; VoiceOver uses layer resize actions instead.
                    Circle().fill(.white).frame(width: 18, height: 18)
                        .overlay(Circle().stroke(WidgetSyntaxTheme.aqua, lineWidth: 2))
                        .frame(width: 36, height: 36, alignment: .bottomTrailing)
                        .contentShape(Rectangle())
                        .offset(x: resizeHandleOffset.width, y: resizeHandleOffset.height)
                        .accessibilityHidden(true)
                        .highPriorityGesture(resizeGesture(for: element, canvasSize: canvasSize))
                }
            }
            .overlay(alignment: .top) {
                if isSelected && !element.isLocked {
                    Capsule()
                        .fill(.white)
                        .frame(width: 28, height: 8)
                        .overlay(Capsule().stroke(WidgetSyntaxTheme.aqua, lineWidth: 1.5))
                        .offset(y: -18)
                        .accessibilityHidden(true)
                        .highPriorityGesture(rotateGesture(for: element))
                }
            }
    }

    @ViewBuilder
    private func layerWithAccessibility(_ base: some View, element: DesignElement, isSelected: Bool) -> some View {
        base
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(element.content.isEmpty ? element.kind.rawValue.capitalized : element.content)")
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .accessibilityHint("Select this layer. Use custom actions to move or resize it without dragging.")
            .accessibilityAction {
                selectedID = element.id
                selectedIDs = selectionIDs(for: element.id)
            }
            .accessibilityAction(named: Text("Move left")) { if !element.isLocked { adjustFrame(element.id, dx: -0.025) } }
            .accessibilityAction(named: Text("Move right")) { if !element.isLocked { adjustFrame(element.id, dx: 0.025) } }
            .accessibilityAction(named: Text("Move up")) { if !element.isLocked { adjustFrame(element.id, dy: -0.025) } }
            .accessibilityAction(named: Text("Move down")) { if !element.isLocked { adjustFrame(element.id, dy: 0.025) } }
            .accessibilityAction(named: Text("Increase width")) { if !element.isLocked { adjustFrame(element.id, dw: 0.025) } }
            .accessibilityAction(named: Text("Decrease width")) { if !element.isLocked { adjustFrame(element.id, dw: -0.025) } }
            .accessibilityAction(named: Text("Increase height")) { if !element.isLocked { adjustFrame(element.id, dh: 0.025) } }
            .accessibilityAction(named: Text("Decrease height")) { if !element.isLocked { adjustFrame(element.id, dh: -0.025) } }
    }

    private func layer(_ element: DesignElement, canvasSize: CGSize) -> some View {
        let isSelected = selectedIDs.contains(element.id) || selectedID == element.id
        // Prefer an outside resize handle so body move drags stay reachable; flip
        // inward when flush with the clipped canvas edge so the affordance stays visible.
        let resizeHandleOutset: CGFloat = 14
        let resizeHandleOffset = CGSize(
            width: element.frame.x + element.frame.width >= 0.999 ? -resizeHandleOutset : resizeHandleOutset,
            height: element.frame.y + element.frame.height >= 0.999 ? -resizeHandleOutset : resizeHandleOutset
        )
        let base = layerBase(element, canvasSize: canvasSize)
        let withGestures = layerWithGestures(base, element: element, canvasSize: canvasSize)
        let withOverlays = layerWithOverlays(withGestures, element: element, canvasSize: canvasSize, isSelected: isSelected, resizeHandleOffset: resizeHandleOffset)
        let withAccessibility = layerWithAccessibility(withOverlays, element: element, isSelected: isSelected)
        return withAccessibility
            .position(x: canvasSize.width * (element.frame.x + element.frame.width / 2),
                      y: canvasSize.height * (element.frame.y + element.frame.height / 2))
    }

    private func selectionIDs(for id: UUID) -> Set<UUID> {
        EditorDocumentOperations.selectionIDs(
            for: id,
            in: document.elements,
            multiSelectionEnabled: multiSelectionEnabled
        )
    }

    private func adjustFrame(_ id: UUID, dx: Double = 0, dy: Double = 0, dw: Double = 0, dh: Double = 0) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }),
              !document.elements[index].isLocked else { return }
        onGestureBegin()
        selectedID = id
        var frame = document.elements[index].frame
        frame.width = min(max(snapped(frame.width + dw), 0.05), 1 - frame.x)
        frame.height = min(max(snapped(frame.height + dh), 0.05), 1 - frame.y)
        frame.x = min(max(snapped(frame.x + dx), 0), 1 - frame.width)
        frame.y = min(max(snapped(frame.y + dy), 0), 1 - frame.height)
        document.elements[index].frame = frame
    }

    private func moveGesture(for element: DesignElement, canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if activeGestureID != element.id {
                    activeGestureID = element.id
                    let movingIDs: Set<UUID>
                    if selectedIDs.contains(element.id) {
                        movingIDs = selectedIDs
                    } else if multiSelectionEnabled {
                        movingIDs = [element.id]
                    } else {
                        movingIDs = selectionIDs(for: element.id)
                    }
                    selectedIDs = movingIDs
                    selectedID = element.id
                    for movingID in movingIDs {
                        if let selectedElement = document.elements.first(where: { $0.id == movingID }) {
                            gestureStartFrames[movingID] = selectedElement.frame
                        }
                    }
                    onGestureBegin()
                    WidgetSyntaxFeedback.lightImpact()
                }
                let movingIDs = selectedIDs.contains(element.id) ? selectedIDs : Set([element.id])
                // Rebuild from gesture-start frames so shared clamp/snap logic stays
                // continuous across drag updates instead of compounding on live frames.
                var bases = document.elements
                for movingID in movingIDs {
                    guard let index = bases.firstIndex(where: { $0.id == movingID }),
                          let start = gestureStartFrames[movingID] else { continue }
                    bases[index].frame = start
                }
                let rawDX = Double(value.translation.width / canvasSize.width)
                let rawDY = Double(value.translation.height / canvasSize.height)
                // Zero deltas return nil from moveElements; restore gesture-start frames
                // so dragging back to the origin does not leave a previous update stuck.
                document.elements = EditorDocumentOperations.moveElements(
                    bases,
                    selectedIDs: movingIDs,
                    deltaX: rawDX,
                    deltaY: rawDY,
                    snapIncrement: document.canvasSettings.snapIncrement
                ) ?? bases
            }
            .onEnded { _ in
                activeGestureID = nil
                for id in Array(gestureStartFrames.keys) { gestureStartFrames.removeValue(forKey: id) }
            }
    }

    private func resizeGesture(for element: DesignElement, canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if activeGestureID != element.id {
                    activeGestureID = element.id
                    gestureStartFrames[element.id] = element.frame
                    onGestureBegin()
                }
                guard let start = gestureStartFrames[element.id] else { return }
                var bases = document.elements
                if let index = bases.firstIndex(where: { $0.id == element.id }) {
                    bases[index].frame = start
                }
                let rawDX = Double(value.translation.width / canvasSize.width)
                let rawDY = Double(value.translation.height / canvasSize.height)
                document.elements = EditorTransformOperations.resizeElements(
                    bases,
                    selectedIDs: [element.id],
                    handle: .bottomTrailing,
                    deltaX: rawDX,
                    deltaY: rawDY,
                    snapIncrement: document.canvasSettings.snapIncrement
                ) ?? bases
            }
            .onEnded { _ in activeGestureID = nil; gestureStartFrames.removeValue(forKey: element.id) }
    }

    private func rotateGesture(for element: DesignElement) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                if activeGestureID != element.id {
                    activeGestureID = element.id
                    gestureStartRotations[element.id] = element.rotationDegrees
                    onGestureBegin()
                }
                guard let start = gestureStartRotations[element.id] else { return }
                var bases = document.elements
                if let index = bases.firstIndex(where: { $0.id == element.id }) {
                    bases[index].rotationDegrees = start
                }
                let delta = Double(value.translation.width) * 0.4
                document.elements = EditorTransformOperations.rotateElements(
                    bases,
                    selectedIDs: [element.id],
                    deltaDegrees: delta,
                    snapDegrees: 15
                ) ?? bases
            }
            .onEnded { _ in
                activeGestureID = nil
                gestureStartRotations.removeValue(forKey: element.id)
            }
    }

    private func snapped(_ value: Double) -> Double {
        let grid = document.canvasSettings.snapIncrement
        return min(max((value / grid).rounded() * grid, 0), 1)
    }

    @ViewBuilder private func elementView(_ element: DesignElement) -> some View {
        let foreground = Color(hex: element.style.foregroundHex ?? "#FFFFFF").opacity(element.style.opacity)
        switch element.kind {
        case .text:
            TypographyElementView.make(element, foreground: foreground)
        case .shape:
            RoundedRectangle(cornerRadius: element.style.cornerRadius).fill(shapeFill(element.style))
                .overlay(RoundedRectangle(cornerRadius: element.style.cornerRadius).stroke(Color(hex: element.style.borderHex ?? "#FFFFFF").opacity(element.style.borderWidth > 0 ? 1 : 0), lineWidth: element.style.borderWidth))
        case .symbol:
            Image(systemName: element.content.isEmpty ? "star.fill" : element.content).resizable().scaledToFit().foregroundStyle(foreground)
        case .progress:
            ProgressView(value: WidgetElementValue.progress(element.content))
                .tint(foreground).progressViewStyle(.linear)
        case .gauge:
            ProgressView(value: WidgetElementValue.progress(element.content))
                .tint(foreground).progressViewStyle(.circular)
        case .battery:
            let level = UserDefaults(suiteName: WidgetPublication.appGroupIdentifier)?
                .object(forKey: WidgetPublication.batteryLevelKey) as? Double
            if let level, level >= 0, level <= 1 {
                Label("\(Int((level * 100).rounded()))%", systemImage: batterySymbol(for: level))
                    .foregroundStyle(foreground).font(.caption.monospacedDigit())
            } else {
                Label("Open app to update", systemImage: "battery.0percent")
                    .foregroundStyle(foreground).font(.caption2)
            }
        case .countdown:
            if let target = WidgetElementValue.countdownDate(element.content) {
                Text(target, style: .timer).foregroundStyle(foreground).font(.caption.monospacedDigit())
            } else {
                Text("Set countdown date").foregroundStyle(foreground).font(.caption)
            }
        case .clock:
            Text(Date.now, style: .time)
                .font(.system(size: min(max(element.style.fontSize, 12), 40), weight: .bold, design: .rounded))
                .foregroundStyle(foreground)
        case .date: Text(Date.now, style: .date).font(.caption).foregroundStyle(foreground)
        case .divider: Rectangle().fill(foreground).frame(height: max(1, element.style.borderWidth))
        case .image:
            if let asset = document.assets.first(where: { $0.id == element.assetID }),
               let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier),
               AssetFileStore.isValidAssetReference(asset),
               let image = UIImage(contentsOfFile: container.appendingPathComponent("WidgetAssets", isDirectory: true).appendingPathComponent(asset.fileName).path) {
                Image(uiImage: image).resizable()
                    .aspectRatio(contentMode: element.imageContentMode == .fit ? .fit : .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: imageAlignment(element.imageAlignment ?? .center))
                    .clipped().opacity(element.style.opacity)
                    .clipShape(RoundedRectangle(cornerRadius: element.style.cornerRadius))
            } else {
                Image(systemName: "photo").resizable().scaledToFit().foregroundStyle(foreground.opacity(0.7)).padding(8)
                    .clipShape(RoundedRectangle(cornerRadius: element.style.cornerRadius))
            }
        case .chart:
            let values = WidgetChartData.values(from: element.content)
            if values.isEmpty {
                Text("No chart data").font(.caption2).foregroundStyle(foreground)
            } else {
                Chart {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                        if WidgetChartData.type(from: element.content) == .line {
                            LineMark(x: .value("Point", index + 1), y: .value("Value", value))
                                .interpolationMethod(.catmullRom).foregroundStyle(foreground)
                        } else {
                            BarMark(x: .value("Point", index + 1), y: .value("Value", value)).foregroundStyle(foreground)
                        }
                    }
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: true))
                .padding(4)
            }
        }
    }

    private func batterySymbol(for level: Double) -> String {
        switch level {
        case ..<0.125: "battery.0percent"
        case ..<0.375: "battery.25percent"
        case ..<0.625: "battery.50percent"
        case ..<0.875: "battery.75percent"
        default: "battery.100percent"
        }
    }

    private func imageAlignment(_ value: ImageAlignment) -> Alignment {
        switch value {
        case .topLeading: .topLeading
        case .top: .top
        case .topTrailing: .topTrailing
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        case .bottomLeading: .bottomLeading
        case .bottom: .bottom
        case .bottomTrailing: .bottomTrailing
        }
    }

    private func shapeFill(_ style: ElementStyle) -> AnyShapeStyle {
        if let fill = style.fill {
            switch fill {
            case .solid, .linearGradient, .radialGradient:
                return FillStyleRendering.shapeStyle(fill)
            }
        }
        return AnyShapeStyle(Color(hex: style.foregroundHex ?? "#FFFFFF").opacity(style.opacity))
    }

    private func gradientPoint(_ degrees: Double, start: Bool) -> UnitPoint {
        let radians = degrees * .pi / 180, dx = cos(radians) / 2, dy = sin(radians) / 2
        return start ? UnitPoint(x: 0.5 - dx, y: 0.5 - dy) : UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
    }

    private func textAlignment(_ value: String?) -> TextAlignment {
        switch value {
        case "center": .center
        case "trailing": .trailing
        default: .leading
        }
    }

    private func fontWeight(_ value: String) -> Font.Weight {
        switch value.lowercased() {
        case "ultralight": .ultraLight
        case "thin": .thin
        case "light": .light
        case "medium": .medium
        case "semibold": .semibold
        case "bold": .bold
        case "heavy": .heavy
        case "black": .black
        default: .regular
        }
    }

    private func fontDesign(_ value: String) -> Font.Design {
        switch value.lowercased() {
        case "rounded": .rounded
        case "serif": .serif
        case "monospaced": .monospaced
        default: .default
        }
    }
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x111318
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255, opacity: 1)
    }
}
