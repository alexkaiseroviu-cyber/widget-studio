import SwiftUI
import Charts
import PhotosUI
import UIKit
import WidgetCore

struct WidgetEditorView: View {
    @State private var document: WidgetDesignDocument
    @State private var selectedID: UUID?
    @State private var history = DesignHistory()
    @State private var showingLayers = true
    @State private var showingInspector = true
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isImportingPhoto = false
    @State private var photoImportError: String?
    @State private var showingSaveStylePrompt = false
    @State private var newStyleName = "My Style"
    let onSave: (WidgetDesignDocument) -> Void

    init(initialDocument: WidgetDesignDocument, onSave: @escaping (WidgetDesignDocument) -> Void) {
        _document = State(initialValue: initialDocument)
        self.onSave = onSave
    }

    private var selectedIndex: Int? { document.elements.firstIndex { $0.id == selectedID } }

    var body: some View {
        GeometryReader { viewport in
            VStack(spacing: 12) {
                editorToolbar
                // Global canvas styling is pinned above the scrolling workspace.
                // It remains visible and hittable before the preview on every viewport.
                backgroundInspector(availableWidth: max(0, viewport.size.width - 32))
                ScrollView(.vertical) {
                    VStack(spacing: 12) {
                        WidgetCanvas(document: $document, selectedID: $selectedID, cornerRadius: canvasCornerRadius, onGestureBegin: checkpoint)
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
        .navigationTitle(document.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .keyboardShortcut("z", modifiers: .command)
                    .accessibilityLabel("Undo")
                    .accessibilityHint("Reverts the most recent editing action. Shortcut: Command-Z")
                    .disabled(!history.canUndo)
                Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .accessibilityLabel("Redo")
                    .accessibilityHint("Restores the action most recently undone. Shortcut: Shift-Command-Z")
                    .disabled(!history.canRedo)
                Button { commitAndSave() } label: { Image(systemName: "square.and.arrow.down") }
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
                PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                    if importingPhoto { ProgressView() }
                    else { Label(photoButtonTitle, systemImage: "photo.badge.plus") }
                }.disabled(importingPhoto)
                Divider().frame(height: 24)
                Menu {
                    Picker("Widget family", selection: Binding(
                        get: { document.family },
                        set: { family in
                            checkpoint()
                            document.family = family
                            commitAndSave()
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
                Button { showingLayers.toggle() } label: { Label("Layers", systemImage: "square.3.layers.3d") }
                    .accessibilityValue(showingLayers ? "Shown" : "Hidden")
                    .accessibilityHint("Shows or hides the layer list")
                Button { showingInspector.toggle() } label: { Label("Inspector", systemImage: "slider.horizontal.3") }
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
        HStack {
            Text("LAYERS")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(document.elements.count) items")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func layerRow(_ element: DesignElement) -> some View {
        let visual = WidgetLayerRowVisual(
            iconName: icon(for: element.kind),
            title: element.content.isEmpty ? element.kind.rawValue.capitalized : element.content,
            isVisible: element.isVisible,
            isSelected: selectedID == element.id,
            onToggleVisibility: { toggleVisibility(element.id) }
        )
        .onTapGesture { selectedID = element.id }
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
            .accessibilityAction { selectedID = element.id }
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
                Text(element.kind.rawValue.uppercased()).font(.caption2.monospaced()).foregroundStyle(.cyan)
            }
            HStack(spacing: 8) {
                Button("Save Style", systemImage: "plus") {
                    newStyleName = "My Style"
                    showingSaveStylePrompt = true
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
                    Slider(value: binding(for: index, keyPath: \.style.borderWidth), in: 0...12, step: 0.5, onEditingChanged: { editing in
                        if editing { history.beginGrouping("border-width", current: document) }
                        else { history.endGrouping("border-width") }
                    })
                    Text("\(element.style.borderWidth, specifier: "%.1f")").font(.caption.monospacedDigit()).frame(width: 28)
                }
            }
            HStack {
                Text("Opacity").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.opacity), in: 0...1, step: 0.05, onEditingChanged: { editing in
                    if editing { history.beginGrouping("opacity", current: document) }
                    else { history.endGrouping("opacity") }
                })
                Text("\(Int(element.style.opacity * 100))%").font(.caption.monospacedDigit()).frame(width: 36)
            }
            HStack {
                Text("Rotation").font(.caption)
                Slider(value: binding(for: index, keyPath: \.style.rotation), in: -180...180, step: 5, onEditingChanged: { editing in
                    if editing { history.beginGrouping("rotation", current: document) }
                    else { history.endGrouping("rotation") }
                })
                Text("\(Int(element.style.rotation))°").font(.caption.monospacedDigit()).frame(width: 36)
            }
        }
        .padding(.horizontal)
    }

    private func backgroundInspector(availableWidth: CGFloat) -> some View {
        // Parent GeometryReader already bounds the proposal. Use flexible equal
        // columns and a plain button style so system bordered chrome cannot push
        // the Gradient control past the right edge of the viewport.
        return VStack(alignment: .leading, spacing: 8) {
            Text("CANVAS BACKGROUND").font(.caption.weight(.bold)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                backgroundModeButton("Solid", isGradient: false)
                backgroundModeButton("Gradient", isGradient: true)
            }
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
                HStack {
                    Text("Angle").font(.caption)
                    Slider(value: backgroundGradientAngleBinding, in: 0...360, step: 15, onEditingChanged: { editing in
                        if editing { history.beginGrouping("background-gradient-angle", current: document) }
                        else { history.endGrouping("background-gradient-angle") }
                    })
                    Text("\(Int(backgroundGradientAngleBinding.wrappedValue))°").font(.caption.monospacedDigit()).frame(width: 36)
                }
            } else {
                ColorPicker("Background", selection: backgroundColorBinding)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: availableWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func backgroundModeButton(_ title: String, isGradient: Bool) -> some View {
        let isSelected = backgroundGradientModeBinding.wrappedValue == isGradient
        return Button {
            backgroundGradientModeBinding.wrappedValue = isGradient
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.secondary.opacity(0.25), lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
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
            }
        )
    }

    private var backgroundGradientAngleBinding: Binding<Double> {
        Binding(
            get: { if case .linearGradient(_, let angle) = document.background { return angle }; return 0 },
            set: { value in
                if case .linearGradient(let stops, _) = document.background {
                    document.background = .linearGradient(stops: stops, angleDegrees: value)
                }
            }
        )
    }

    private func backgroundGradientStopBinding(stop: Int) -> Binding<Color> {
        Binding(
            get: { Color(hex: backgroundGradientStopHex(document.background, stop: stop, fallback: stop == 0 ? "#111318" : "#4C6FFF")) },
            set: { color in
                if case .linearGradient(var stops, let angle) = document.background {
                    while stops.count <= stop { stops.append(GradientStop(location: Double(stops.count), hex: "#4C6FFF")) }
                    stops[stop] = GradientStop(location: stops[stop].location, hex: Self.hexString(from: color))
                    document.background = .linearGradient(stops: stops, angleDegrees: angle)
                }
            }
        )
    }

    private func backgroundGradientStopHex(_ fill: WidgetCore.FillStyle, stop: Int, fallback: String) -> String {
        if case .linearGradient(let stops, _) = fill, stops.indices.contains(stop) {
            return stops[stop].hex
        }
        return fallback
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: {
                if case .solid(let hex) = document.background { return Color(hex: hex) }
                return Color(hex: backgroundGradientStopHex(document.background, stop: 0, fallback: "#111318"))
            },
            set: { color in
                checkpoint()
                document.background = .solid(hex: Self.hexString(from: color))
            }
        )
    }

    // NOTE: The remainder of the file (bindings, history, add/delete helpers, canvas helpers, Color hex utilities, etc.) is required for a complete build.
    // Because the full ~63 KB source could not be reliably transferred in one call in this session, this partial restore will still leave the branch non-compiling.
    // A full restore is required.
}
