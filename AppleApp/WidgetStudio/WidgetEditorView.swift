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
    @State private var history = DesignHistory()
    @State private var showingLayers = true
    @State private var showingInspector = true
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isImportingPhoto = false
    @State private var photoImportError: String?
    @State private var showingSaveStylePrompt = false
    @State private var showingDevicePreview = false
    @State private var newStyleName = "My Style"
    let onSave: (WidgetDesignDocument) -> Void

    init(initialDocument: WidgetDesignDocument, onSave: @escaping (WidgetDesignDocument) -> Void) {
        _document = State(initialValue: initialDocument)
        self.onSave = onSave
    }

    private var selectedIndex: Int? { document.elements.firstIndex { $0.id == selectedID } }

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
                        WidgetCanvas(document: $document, selectedID: $selectedID, selectedIDs: $selectedLayerIDs, multiSelectionEnabled: multiSelectionEnabled, cornerRadius: canvasCornerRadius, onGestureBegin: checkpoint)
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
            Task { await importPhoto(item) }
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
                        .disabled(selectedLayerIDs.isEmpty)
                    Button("Delete", systemImage: "trash", role: .destructive) { deleteSelectedLayers() }
                        .disabled(selectedLayerIDs.isEmpty)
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
            title: element.content.isEmpty ? element.kind.rawValue.capitalized : element.content,
            isVisible: element.isVisible,
            isSelected: selectedLayerIDs.contains(element.id) || selectedID == element.id,
            onToggleVisibility: { toggleVisibility(element.id) }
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
            .accessibilityLabel("Layer: \(element.content.isEmpty ? element.kind.rawValue.capitalized : element.content)")
            .accessibilityValue(selectedID == element.id ? "Selected" : "Not selected")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { WidgetSyntaxFeedback.selection(); selectedID = element.id }
            .accessibilityAction(named: Text("Move layer forward")) {
                moveLayer(element.id, direction: 1)
            }
            .accessibilityAction(named: Text("Move layer backward")) {
                moveLayer(element.id, direction: -1)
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
                Text("INSPECTOR").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                Text(element.kind.rawValue.uppercased()).font(.caption2.monospaced()).foregroundStyle(WidgetSyntaxTheme.secondaryAccentText)
            }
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
                        }
                    } label: {
                        Label("Apply Style", systemImage: "paintpalette")
                    }
                    .buttonStyle(.bordered)
                }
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
                Picker("Fill", selection: shapeGradientModeBinding(for: index)) {
                    Text("Solid").tag(false)
                    Text("Gradient").tag(true)
                }
                .pickerStyle(.segmented)
                if case .some(.linearGradient(_, _)) = element.style.fill {
                    ColorPicker("Start", selection: shapeGradientStopBinding(for: index, stop: 0))
                    ColorPicker("End", selection: shapeGradientStopBinding(for: index, stop: 1))
                    HStack {
                        Text("Angle").font(.caption)
                        Slider(value: shapeGradientAngleBinding(for: index), in: 0...360, step: 15, onEditingChanged: { editing in
                            if editing { history.beginGrouping("shape-gradient-angle", current: document) }
                            else { history.endGrouping("shape-gradient-angle") }
                        })
                        Text("\(Int(shapeGradientAngleBinding(for: index).wrappedValue))°").font(.caption.monospacedDigit()).frame(width: 36)
                    }
                } else {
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
            }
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
                frameField("X", value: binding(for: index, keyPath: \.frame.x))
                frameField("Y", value: binding(for: index, keyPath: \.frame.y))
                frameField("W", value: binding(for: index, keyPath: \.frame.width))
                frameField("H", value: binding(for: index, keyPath: \.frame.height))
            }
            HStack {
                Button("Send Back", systemImage: "square.2.layers.3d.down.backward") { moveLayer(element.id, direction: -1) }.disabled(index == 0)
                Button("Bring Forward", systemImage: "square.2.layers.3d.up.forward") { moveLayer(element.id, direction: 1) }.disabled(index == document.elements.count - 1)
                Spacer()
                Button("Delete", systemImage: "trash", role: .destructive) { delete(element.id) }
            }.font(.caption)
        }
        .padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16)).padding(.horizontal)
    }

    private var backgroundInspector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CANVAS BACKGROUND")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                backgroundModeButton("Solid", isGradient: false)
                backgroundModeButton("Gradient", isGradient: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("background-fill-picker")

            if case .linearGradient = document.background {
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
            } else {
                ColorPicker("Background", selection: backgroundColorBinding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func backgroundModeButton(_ title: String, isGradient: Bool) -> some View {
        let isSelected = backgroundGradientModeBinding.wrappedValue == isGradient
        return Button {
            backgroundGradientModeBinding.wrappedValue = isGradient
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
        .accessibilityIdentifier(isGradient ? "background-fill-gradient" : "background-fill-solid")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var backgroundGradientModeBinding: Binding<Bool> {
        Binding(
            get: { if case .linearGradient = document.background { return true }; return false },
            set: { enabled in
                checkpoint()
                if enabled {
                    let base = backgroundColorBinding.wrappedValue
                    let hex = Self.hexString(from: base)
                    document.background = .linearGradient(stops: [
                        GradientStop(location: 0, hex: hex),
                        GradientStop(location: 1, hex: "#4C6FFF")
                    ], angleDegrees: 0)
                } else {
                    document.background = .solid(hex: backgroundGradientStopHex(document.background, stop: 0, fallback: "#111318"))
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
                if case .linearGradient(var stops, let angle) = document.background {
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = Self.hexString(from: color)
                    document.background = .linearGradient(stops: stops, angleDegrees: angle)
                    commitAndSave()
                }
            }
        )
    }

    private func backgroundGradientStopHex(_ fill: WidgetCore.FillStyle, stop: Int, fallback: String) -> String {
        if case .linearGradient(let stops, _) = fill, stops.indices.contains(stop) { return stops[stop].hex }
        if case .solid(let hex) = fill { return hex }
        return fallback
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: {
                switch document.background {
                case .solid(let hex): Color(hex: hex)
                case .linearGradient(let stops, _): Color(hex: stops.first?.hex ?? "#111318")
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
        Binding(
            get: {
                let element = document.elements[index]
                if element.kind == .shape {
                    switch element.style.fill {
                    case .solid(let hex): return Color(hex: hex)
                    case .linearGradient(let stops, _): return Color(hex: stops.first?.hex ?? "#4C6FFF")
                    case nil: return Color(hex: element.style.foregroundHex ?? "#4C6FFF")
                    }
                }
                return Color(hex: element.style.foregroundHex ?? "#FFFFFF")
            },
            set: { color in
                checkpoint()
                let hex = Self.hexString(from: color)
                if document.elements[index].kind == .shape {
                    document.elements[index].style.fill = .solid(hex: hex)
                } else {
                    document.elements[index].style.foregroundHex = hex
                }
                commitAndSave()
            }
        )
    }

    private func shapeGradientModeBinding(for index: Int) -> Binding<Bool> {
        Binding(
            get: { if case .some(.linearGradient(_, _)) = document.elements[index].style.fill { return true }; return false },
            set: { enabled in
                checkpoint()
                if enabled {
                    let base = elementColorBinding(for: index).wrappedValue
                    document.elements[index].style.fill = .linearGradient(stops: [
                        GradientStop(location: 0, hex: Self.hexString(from: base)),
                        GradientStop(location: 1, hex: "#4C6FFF")
                    ], angleDegrees: 0)
                } else {
                    document.elements[index].style.fill = .solid(hex: shapeGradientStopHex(for: index, stop: 0))
                }
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func shapeGradientStopHex(for index: Int, stop: Int) -> String {
        if case .some(.linearGradient(let stops, _)) = document.elements[index].style.fill,
           stops.indices.contains(stop) { return stops[stop].hex }
        return document.elements[index].style.foregroundHex ?? "#4C6FFF"
    }

    private func shapeGradientStopBinding(for index: Int, stop: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: shapeGradientStopHex(for: index, stop: stop)) },
            set: { color in
                checkpoint()
                if case .some(.linearGradient(var stops, let angle)) = document.elements[index].style.fill {
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop].hex = Self.hexString(from: color)
                    document.elements[index].style.fill = .linearGradient(stops: stops, angleDegrees: angle)
                    commitAndSave()
                }
            }
        )
    }

    private func shapeGradientAngleBinding(for index: Int) -> Binding<Double> {
        Binding(
            get: { if case .some(.linearGradient(_, let angle)) = document.elements[index].style.fill { return angle }; return 0 },
            set: { value in
                checkpoint()
                if case .some(.linearGradient(let stops, _)) = document.elements[index].style.fill {
                    document.elements[index].style.fill = .linearGradient(stops: stops, angleDegrees: value)
                    commitAndSave()
                }
            }
        )
    }

    private func textAlignmentBinding(for index: Int) -> Binding<String> {
        Binding(
            get: { document.elements[index].textAlignment ?? "leading" },
            set: { value in
                checkpoint()
                document.elements[index].textAlignment = value
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func elementShadowColorBinding(for index: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: document.elements[index].style.shadowHex ?? "#000000") },
            set: { color in
                checkpoint()
                document.elements[index].style.shadowHex = Self.hexString(from: color)
                if document.elements[index].style.shadowRadius == 0 {
                    document.elements[index].style.shadowRadius = 6
                }
                commitAndSave()
            }
        )
    }

    private func elementBorderColorBinding(for index: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: document.elements[index].style.borderHex ?? "#FFFFFF") },
            set: { color in
                checkpoint()
                document.elements[index].style.borderHex = Self.hexString(from: color)
                if document.elements[index].style.borderWidth == 0 {
                    document.elements[index].style.borderWidth = 1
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
        Binding(get: { document.elements[index].imageContentMode ?? .fill }, set: { value in
            checkpoint(); document.elements[index].imageContentMode = value; commitAndSave(); WidgetSyntaxFeedback.selection()
        })
    }

    private func imageAlignmentBinding(for index: Int) -> Binding<ImageAlignment> {
        Binding(get: { document.elements[index].imageAlignment ?? .center }, set: { value in
            checkpoint(); document.elements[index].imageAlignment = value; commitAndSave(); WidgetSyntaxFeedback.selection()
        })
    }

    private func frameField(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number.precision(.fractionLength(2)))
                .keyboardType(.decimalPad).textFieldStyle(.roundedBorder).font(.caption.monospacedDigit())
        }.frame(maxWidth: .infinity)
    }

    private func binding<Value>(for index: Int, keyPath: WritableKeyPath<DesignElement, Value>) -> Binding<Value> {
        Binding(get: { document.elements[index][keyPath: keyPath] }, set: { newValue in
            checkpoint(); document.elements[index][keyPath: keyPath] = newValue
            clampFrame(at: index)
        })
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
        let validIDs = Set(document.elements.map(\.id))
        selectedLayerIDs.formIntersection(validIDs)
        if let selectedID, !validIDs.contains(selectedID) {
            self.selectedID = selectedLayerIDs.first
        }
        if selectedID == nil, let firstSelected = selectedLayerIDs.first {
            selectedID = firstSelected
        }
        if selectedLayerIDs.isEmpty, let selectedID {
            selectedLayerIDs = [selectedID]
        }
        if multiSelectionEnabled && selectedLayerIDs.isEmpty {
            multiSelectionEnabled = false
        }
    }

    private func saveSelectedStyle() {
        guard let index = selectedIndex else { return }
        let name = newStyleName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        checkpoint()
        let preset = SavedStyle(name: name, style: document.elements[index].style)
        document.savedStyles.removeAll { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        document.savedStyles.append(preset)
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

    private func commitAndSave() { document.updatedAt = .now; onSave(document) }

    private func addText() {
        checkpoint()
        let item = DesignElement(kind: .text, frame: .init(x: 0.12, y: 0.14, width: 0.72, height: 0.22), content: "Your text", style: ElementStyle(foregroundHex: "#FFFFFF", fontSize: 20, fontWeight: "bold"))
        document.elements.append(item); selectedID = item.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    private func addShape() {
        checkpoint()
        let item = DesignElement(kind: .shape, frame: .init(x: 0.18, y: 0.38, width: 0.64, height: 0.3), style: ElementStyle(fill: .linearGradient(stops: [.init(location: 0, hex: "#6C63FF"), .init(location: 1, hex: "#39D6C5")], angleDegrees: 35), foregroundHex: "#6C63FF", cornerRadius: 20))
        document.elements.append(item); selectedID = item.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    @MainActor private func importPhoto(_ item: PhotosPickerItem) async {
        isImportingPhoto = true
        defer { isImportingPhoto = false; selectedPhoto = nil }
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
            if let index = document.elements.firstIndex(where: { $0.id == selectedID && $0.kind == .image }) {
                let previousAssetID = document.elements[index].assetID
                document.elements[index].assetID = asset.id
                if let previousAssetID,
                   !document.elements.contains(where: { $0.id != document.elements[index].id && $0.assetID == previousAssetID }) {
                    document.assets.removeAll { $0.id == previousAssetID }
                }
            } else {
                let element = DesignElement(kind: .image,
                    frame: .init(x: 0.12, y: 0.16, width: 0.76, height: 0.68),
                    content: "", assetID: asset.id, imageContentMode: .fill, imageAlignment: .center)
                document.elements.append(element)
                selectedID = element.id
            }
            commitAndSave()
            WidgetSyntaxFeedback.success()
        } catch {
            photoImportError = error.localizedDescription
            WidgetSyntaxFeedback.warning()
        }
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
        document.elements.append(item); selectedID = item.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    private func addProgress(kind: ElementKind) {
        checkpoint()
        let item = DesignElement(kind: kind, frame: .init(x: 0.2, y: 0.42, width: 0.6, height: 0.16),
                                 content: "0.65", style: ElementStyle(foregroundHex: "#39D6C5"))
        document.elements.append(item); selectedID = item.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    private func addCountdown() {
        checkpoint()
        let target = Date.now.addingTimeInterval(86_400)
        let item = DesignElement(kind: .countdown, frame: .init(x: 0.12, y: 0.38, width: 0.76, height: 0.22),
                                 content: WidgetElementValue.countdownContent(for: target),
                                 style: ElementStyle(foregroundHex: "#FFFFFF", fontSize: 20, fontWeight: "semibold"))
        document.elements.append(item); selectedID = item.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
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
        selectedID = item.id
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func chartTypeBinding(for index: Int) -> Binding<WidgetChartType> {
        Binding(
            get: { WidgetChartData.type(from: document.elements[index].content) },
            set: { value in
                checkpoint()
                document.elements[index].content = WidgetChartData.encode(type: value, valuesText: WidgetChartData.valuesText(from: document.elements[index].content))
                commitAndSave()
                WidgetSyntaxFeedback.selection()
            }
        )
    }

    private func chartValuesBinding(for index: Int) -> Binding<String> {
        Binding(
            get: { WidgetChartData.valuesText(from: document.elements[index].content) },
            set: { value in
                checkpoint()
                document.elements[index].content = WidgetChartData.encode(type: WidgetChartData.type(from: document.elements[index].content), valuesText: value)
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
        selectedID = item.id
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }
    private func countdownDateBinding(for index: Int) -> Binding<Date> {
        Binding(
            get: { WidgetElementValue.countdownDate(document.elements[index].content) ?? Date.now.addingTimeInterval(86_400) },
            set: { value in
                checkpoint()
                document.elements[index].content = WidgetElementValue.countdownContent(for: value)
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
        var ids = Set(document.elements.filter { selectedLayerIDs.contains($0.id) }.map(\.id))
        guard ids.count >= 2 else { return }
        let previousGroupIDs = Set(document.elements.filter { ids.contains($0.id) }.compactMap(\.groupID))
        ids.formUnion(document.elements.filter { element in
            guard let groupID = element.groupID else { return false }
            return previousGroupIDs.contains(groupID)
        }.map(\.id))
        checkpoint()
        for index in document.elements.indices {
            if let previousGroupID = document.elements[index].groupID,
               previousGroupIDs.contains(previousGroupID) {
                document.elements[index].groupID = nil
            }
        }
        document.groups.removeAll { previousGroupIDs.contains($0.id) }
        let groupID = UUID()
        for index in document.elements.indices where ids.contains(document.elements[index].id) {
            document.elements[index].groupID = groupID
        }
        let orderedIDs = document.elements.filter { ids.contains($0.id) }.map(\.id)
        document.groups.append(DesignGroup(id: groupID, name: "Group", elementIDs: orderedIDs))
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func ungroupSelectedLayers() {
        let groupIDs = Set(document.elements.filter { selectedLayerIDs.contains($0.id) }.compactMap(\.groupID))
        guard !groupIDs.isEmpty else { return }
        checkpoint()
        for index in document.elements.indices {
            if let groupID = document.elements[index].groupID, groupIDs.contains(groupID) {
                document.elements[index].groupID = nil
            }
        }
        document.groups.removeAll { groupIDs.contains($0.id) }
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
        let ids = selectedLayerIDs
        guard !ids.isEmpty else { return }
        let selected = document.elements.filter { ids.contains($0.id) }
        let unselected = document.elements.filter { !ids.contains($0.id) }
        let reordered = toFront ? unselected + selected : selected + unselected
        guard reordered != document.elements else { return }
        checkpoint()
        document.elements = reordered
        commitAndSave()
        WidgetSyntaxFeedback.lightImpact()
    }

    private func deleteSelectedLayers() {
        let ids = activeSelectionIDs
        guard !ids.isEmpty else { return }
        checkpoint()
        let removedAssetIDs = Set(document.elements.filter { ids.contains($0.id) }.compactMap(\.assetID))
        document.elements.removeAll { ids.contains($0.id) }
        let referencedAssetIDs = Set(document.elements.compactMap(\.assetID))
        document.assets.removeAll { removedAssetIDs.contains($0.id) && !referencedAssetIDs.contains($0.id) }
        for index in document.groups.indices { document.groups[index].elementIDs.removeAll { ids.contains($0) } }
        document.groups.removeAll { $0.elementIDs.isEmpty }
        selectedLayerIDs.removeAll()
        selectedID = nil
        commitAndSave()
        WidgetSyntaxFeedback.destructive()
    }

    private func copySelectedLayers() {
        copiedElements = document.elements.filter { activeSelectionIDs.contains($0.id) }
        WidgetSyntaxFeedback.selection()
    }

    private func pasteCopiedLayers() {
        guard !copiedElements.isEmpty else { return }
        checkpoint()
        let validGroupIDs = Set(document.groups.map(\.id))
        let selectedGroupIDs = Set(copiedElements.compactMap(\.groupID)).intersection(validGroupIDs)
        var groupIDMap: [UUID: UUID] = [:]
        for groupID in selectedGroupIDs { groupIDMap[groupID] = UUID() }
        let copies = copiedElements.map { source -> DesignElement in
            var copy = source
            copy.id = UUID()
            copy.groupID = source.groupID.flatMap { groupIDMap[$0] }
            copy.frame.x = min(1 - copy.frame.width, max(0, copy.frame.x + 0.04))
            copy.frame.y = min(1 - copy.frame.height, max(0, copy.frame.y + 0.04))
            return copy
        }
        document.elements.append(contentsOf: copies)
        for group in document.groups where selectedGroupIDs.contains(group.id) {
            guard let newGroupID = groupIDMap[group.id] else { continue }
            let memberIDs = copies.filter { $0.groupID == newGroupID }.map(\.id)
            if !memberIDs.isEmpty {
                document.groups.append(DesignGroup(id: newGroupID, name: group.name, elementIDs: memberIDs))
            }
        }
        selectedLayerIDs = Set(copies.map(\.id))
        multiSelectionEnabled = copies.count > 1
        selectedID = copies.last?.id
        commitAndSave()
        WidgetSyntaxFeedback.success()
    }

    private func duplicateSelectedLayers() {
        guard !activeSelectionIDs.isEmpty else { return }
        copiedElements = document.elements.filter { activeSelectionIDs.contains($0.id) }
        pasteCopiedLayers()
    }

    private func toggleVisibility(_ id: UUID) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return }
        checkpoint(); document.elements[index].isVisible.toggle(); commitAndSave(); WidgetSyntaxFeedback.selection()
    }

    private func moveLayer(_ id: UUID, direction: Int) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return }
        let destination = index + direction
        guard document.elements.indices.contains(destination) else { return }
        checkpoint(); document.elements.swapAt(index, destination); commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    private func duplicate(_ id: UUID) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return }
        checkpoint()
        var copy = document.elements[index]; copy.id = UUID(); copy.groupID = nil
        copy.frame.x = min(1 - copy.frame.width, copy.frame.x + 0.04)
        copy.frame.y = min(1 - copy.frame.height, copy.frame.y + 0.04)
        document.elements.insert(copy, at: index + 1); selectedID = copy.id; commitAndSave(); WidgetSyntaxFeedback.lightImpact()
    }

    private func delete(_ id: UUID) {
        checkpoint()
        let removedAssetIDs = Set(document.elements.filter { $0.id == id }.compactMap(\.assetID))
        document.elements.removeAll { $0.id == id }
        let stillReferenced = Set(document.elements.compactMap(\.assetID))
        document.assets.removeAll { removedAssetIDs.contains($0.id) && !stillReferenced.contains($0.id) }
        for index in document.groups.indices { document.groups[index].elementIDs.removeAll { $0 == id } }
        document.groups.removeAll { $0.elementIDs.isEmpty }
        selectedID = nil; commitAndSave()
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
    let isSelected: Bool
    let onToggleVisibility: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            layerIcon
            layerTitle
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
    @State private var activeGestureID: UUID?
    @State private var gestureStartFrames: [UUID: NormalizedRect] = [:]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                background
                ForEach(document.elements) { element in
                    if element.isVisible { layer(element, canvasSize: geometry.size) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.3), radius: 18, y: 10)
        }
    }

    @ViewBuilder private var background: some View {
        switch document.background {
        case .solid(let hex): Color(hex: hex)
        case .linearGradient(let stops, let angle):
            LinearGradient(stops: stops.map { .init(color: Color(hex: $0.hex), location: $0.location) }, startPoint: gradientPoint(angle, start: true), endPoint: gradientPoint(angle, start: false))
        }
    }

    private func layer(_ element: DesignElement, canvasSize: CGSize) -> some View {
        let isSelected = selectedIDs.contains(element.id) || selectedID == element.id
        return elementView(element)
            .frame(width: canvasSize.width * element.frame.width,
                   height: canvasSize.height * element.frame.height)
            .clipped()
            .shadow(color: Color(hex: element.style.shadowHex ?? "#000000")
                        .opacity(element.style.shadowHex == nil ? 0 : 0.7),
                    radius: element.style.shadowRadius,
                    x: element.style.shadowX, y: element.style.shadowY)
            .contentShape(Rectangle())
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
            .gesture(moveGesture(for: element, canvasSize: canvasSize))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 5).stroke(WidgetSyntaxTheme.aqua, lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    Circle().fill(.white).frame(width: 18, height: 18)
                        .overlay(Circle().stroke(WidgetSyntaxTheme.aqua, lineWidth: 2))
                        .offset(x: 7, y: 7)
                        .highPriorityGesture(resizeGesture(for: element, canvasSize: canvasSize))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(element.content.isEmpty ? element.kind.rawValue.capitalized : element.content)")
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .accessibilityHint("Select this layer. Use custom actions to move or resize it without dragging.")
            .accessibilityAction {
                selectedID = element.id
                selectedIDs = selectionIDs(for: element.id)
            }
            .accessibilityAction(named: Text("Move left")) { adjustFrame(element.id, dx: -0.025) }
            .accessibilityAction(named: Text("Move right")) { adjustFrame(element.id, dx: 0.025) }
            .accessibilityAction(named: Text("Move up")) { adjustFrame(element.id, dy: -0.025) }
            .accessibilityAction(named: Text("Move down")) { adjustFrame(element.id, dy: 0.025) }
            .accessibilityAction(named: Text("Increase width")) { adjustFrame(element.id, dw: 0.025) }
            .accessibilityAction(named: Text("Decrease width")) { adjustFrame(element.id, dw: -0.025) }
            .accessibilityAction(named: Text("Increase height")) { adjustFrame(element.id, dh: 0.025) }
            .accessibilityAction(named: Text("Decrease height")) { adjustFrame(element.id, dh: -0.025) }
            .position(x: canvasSize.width * (element.frame.x + element.frame.width / 2),
                      y: canvasSize.height * (element.frame.y + element.frame.height / 2))
    }

    private func selectionIDs(for id: UUID) -> Set<UUID> {
        guard let element = document.elements.first(where: { $0.id == id }),
              let groupID = element.groupID else {
            return [id]
        }
        return Set(document.elements.filter { $0.groupID == groupID }.map(\.id))
    }

    private func adjustFrame(_ id: UUID, dx: Double = 0, dy: Double = 0, dw: Double = 0, dh: Double = 0) {
        guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return }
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
                let starts = movingIDs.compactMap { id -> NormalizedRect? in
                    guard let index = document.elements.firstIndex(where: { $0.id == id }) else { return nil }
                    return gestureStartFrames[id] ?? document.elements[index].frame
                }
                guard !starts.isEmpty else { return }
                let rawDX = value.translation.width / canvasSize.width
                let rawDY = value.translation.height / canvasSize.height
                let minimumDX = -(starts.map(\.x).min() ?? 0)
                let maximumDX = 1 - (starts.map { $0.x + $0.width }.max() ?? 1)
                let minimumDY = -(starts.map(\.y).min() ?? 0)
                let maximumDY = 1 - (starts.map { $0.y + $0.height }.max() ?? 1)
                let deltaX = min(max(rawDX, minimumDX), maximumDX)
                let deltaY = min(max(rawDY, minimumDY), maximumDY)
                for movingID in movingIDs {
                    guard let index = document.elements.firstIndex(where: { $0.id == movingID }),
                          let start = gestureStartFrames[movingID] else { continue }
                    document.elements[index].frame.x = min(max(snapped(start.x + deltaX), 0), 1 - start.width)
                    document.elements[index].frame.y = min(max(snapped(start.y + deltaY), 0), 1 - start.height)
                }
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
                guard let index = document.elements.firstIndex(where: { $0.id == element.id }),
                      let start = gestureStartFrames[element.id] else { return }
                let width = min(max(start.width + value.translation.width / canvasSize.width, 0.05), 1 - start.x)
                let height = min(max(start.height + value.translation.height / canvasSize.height, 0.05), 1 - start.y)
                document.elements[index].frame.width = min(snapped(width), 1 - start.x)
                document.elements[index].frame.height = min(snapped(height), 1 - start.y)
            }
            .onEnded { _ in activeGestureID = nil; gestureStartFrames.removeValue(forKey: element.id) }
    }

    private func snapped(_ value: Double) -> Double {
        let grid = 0.025
        return min(max((value / grid).rounded() * grid, 0), 1)
    }

    @ViewBuilder private func elementView(_ element: DesignElement) -> some View {
        let foreground = Color(hex: element.style.foregroundHex ?? "#FFFFFF").opacity(element.style.opacity)
        switch element.kind {
        case .text:
            Text(element.content).font(.system(size: element.style.resolvedFontSize, weight: fontWeight(element.style.fontWeight), design: fontDesign(element.style.fontDesign))).foregroundStyle(foreground).multilineTextAlignment(textAlignment(element.textAlignment)).frame(maxWidth: .infinity).minimumScaleFactor(0.45).lineLimit(4)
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
            case .solid(let hex): return AnyShapeStyle(Color(hex: hex))
            case .linearGradient(let stops, let angle):
                return AnyShapeStyle(LinearGradient(stops: stops.map { .init(color: Color(hex: $0.hex), location: $0.location) }, startPoint: gradientPoint(angle, start: true), endPoint: gradientPoint(angle, start: false)))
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
