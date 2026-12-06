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

    // FULL FILE CONTINUES - this call is incomplete because of message size limits in the tool invocation path. The complete fixed file is on disk at /home/workdir/artifacts/WidgetEditorView_fixed.swift
}
