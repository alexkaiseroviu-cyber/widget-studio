import XCTest
@testable import WidgetCore

final class EditorDocumentOperationsTests: XCTestCase {
    // MARK: - Selection

    func testSanitizeSelectionDropsStaleAndEmptyIDs() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.4, y: 0.1)
        XCTAssertEqual(
            EditorDocumentOperations.sanitizeSelection([a.id, UUID()], in: [a, b]),
            [a.id]
        )
        XCTAssertTrue(
            EditorDocumentOperations.sanitizeSelection([], in: [a, b]).isEmpty
        )
        XCTAssertTrue(
            EditorDocumentOperations.sanitizeSelection([UUID()], in: [a, b]).isEmpty
        )
    }

    func testSelectionIDsExpandGroupedMembersOutsideMultiSelect() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.4, y: 0.1, groupID: groupID)
        let c = element(x: 0.7, y: 0.1)

        XCTAssertEqual(
            EditorDocumentOperations.selectionIDs(for: a.id, in: [a, b, c], multiSelectionEnabled: false),
            [a.id, b.id]
        )
        XCTAssertEqual(
            EditorDocumentOperations.selectionIDs(for: a.id, in: [a, b, c], multiSelectionEnabled: true),
            [a.id]
        )
        XCTAssertEqual(
            EditorDocumentOperations.selectionIDs(for: c.id, in: [a, b, c], multiSelectionEnabled: false),
            [c.id]
        )
        XCTAssertTrue(
            EditorDocumentOperations.selectionIDs(for: UUID(), in: [a, b, c], multiSelectionEnabled: false).isEmpty
        )
    }

    func testSynchronizedSelectionClearsStaleIDsAfterHistoryRestore() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.4, y: 0.1)
        let result = EditorDocumentOperations.synchronizedSelection(
            selectedID: UUID(),
            selectedLayerIDs: [a.id, UUID()],
            multiSelectionEnabled: true,
            in: [a, b]
        )
        XCTAssertEqual(result.selectedID, a.id)
        XCTAssertEqual(result.selectedLayerIDs, [a.id])
        XCTAssertTrue(result.multiSelectionEnabled)
    }

    // MARK: - Grouping

    func testGroupSelectedElementsCreatesSharedGroupMetadata() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.4, y: 0.1)
        let untouched = element(x: 0.7, y: 0.1)
        let groupID = UUID()
        let document = WidgetDesignDocument(name: "Doc", elements: [a, b, untouched])

        let grouped = EditorDocumentOperations.groupElements(
            document,
            selectedIDs: [a.id, b.id],
            groupID: groupID
        )

        XCTAssertEqual(grouped?.elements[0].groupID, groupID)
        XCTAssertEqual(grouped?.elements[1].groupID, groupID)
        XCTAssertNil(grouped?.elements[2].groupID)
        XCTAssertEqual(grouped?.groups.count, 1)
        XCTAssertEqual(grouped?.groups.first?.elementIDs, [a.id, b.id])
    }

    func testGroupMergePreservesAllExistingGroupMembers() {
        let existingGroup = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: existingGroup)
        let b = element(x: 0.3, y: 0.1, groupID: existingGroup)
        let c = element(x: 0.6, y: 0.1)
        var document = WidgetDesignDocument(name: "Doc", elements: [a, b, c])
        document.groups = [DesignGroup(id: existingGroup, name: "Hero", elementIDs: [a.id, b.id])]
        let mergedID = UUID()

        // Selecting only one member of the existing group plus an outsider still merges the whole group.
        let merged = EditorDocumentOperations.groupElements(
            document,
            selectedIDs: [a.id, c.id],
            groupID: mergedID,
            name: "Merged"
        )

        XCTAssertEqual(Set(merged?.elements.compactMap(\.groupID) ?? []), [mergedID])
        XCTAssertEqual(Set(merged?.groups.first?.elementIDs ?? []), [a.id, b.id, c.id])
        XCTAssertEqual(merged?.groups.count, 1)
        XCTAssertFalse(merged?.groups.contains(where: { $0.id == existingGroup }) ?? true)
    }

    func testGroupRequiresAtLeastTwoValidElements() {
        let a = element(x: 0.1, y: 0.1)
        let document = WidgetDesignDocument(name: "Doc", elements: [a])
        XCTAssertNil(EditorDocumentOperations.groupElements(document, selectedIDs: [a.id]))
        XCTAssertNil(EditorDocumentOperations.groupElements(document, selectedIDs: [UUID(), UUID()]))
    }

    func testUngroupClearsMetadataFromEveryAffectedElement() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.4, y: 0.1, groupID: groupID)
        let c = element(x: 0.7, y: 0.1)
        var document = WidgetDesignDocument(name: "Doc", elements: [a, b, c])
        document.groups = [DesignGroup(id: groupID, name: "Hero", elementIDs: [a.id, b.id])]

        let ungrouped = EditorDocumentOperations.ungroupElements(document, selectedIDs: [a.id])

        XCTAssertNil(ungrouped?.elements[0].groupID)
        XCTAssertNil(ungrouped?.elements[1].groupID)
        XCTAssertNil(ungrouped?.elements[2].groupID)
        XCTAssertTrue(ungrouped?.groups.isEmpty ?? false)
    }

    func testUngroupIgnoresSelectionWithoutGroups() {
        let a = element(x: 0.1, y: 0.1)
        let document = WidgetDesignDocument(name: "Doc", elements: [a])
        XCTAssertNil(EditorDocumentOperations.ungroupElements(document, selectedIDs: [a.id]))
    }

    // MARK: - Clipboard / duplication

    func testPasteCreatesFreshIDsOffsetFramesAndPreservesAssets() throws {
        let assetID = UUID()
        let asset = AssetReference(
            id: assetID,
            fileName: "\(assetID.uuidString.lowercased()).jpg",
            mimeType: "image/jpeg",
            byteCount: 128
        )
        let source = DesignElement(
            kind: .image,
            frame: .init(x: 0.1, y: 0.2, width: 0.3, height: 0.3),
            content: "Photo",
            style: ElementStyle(cornerRadius: 12, opacity: 0.8),
            assetID: assetID,
            imageContentMode: .fill,
            imageAlignment: .center
        )
        let document = WidgetDesignDocument(name: "Doc", elements: [source], assets: [asset])
        let newID = UUID()

        let pasted = EditorDocumentOperations.pasteElements(
            document,
            clipboard: [source],
            newElementIDs: [newID]
        )

        XCTAssertEqual(pasted?.pastedIDs, [newID])
        XCTAssertEqual(pasted?.document.elements.count, 2)
        let copy = try XCTUnwrap(pasted?.document.elements.last)
        XCTAssertEqual(copy.id, newID)
        XCTAssertNotEqual(copy.id, source.id)
        XCTAssertEqual(copy.assetID, assetID)
        XCTAssertEqual(copy.content, "Photo")
        XCTAssertEqual(copy.style.opacity, 0.8, accuracy: 0.0001)
        XCTAssertEqual(copy.imageContentMode, .fill)
        XCTAssertEqual(copy.frame.x, 0.14, accuracy: 0.0001)
        XCTAssertEqual(copy.frame.y, 0.24, accuracy: 0.0001)
        XCTAssertEqual(pasted?.document.assets, [asset])
    }

    func testPasteClampsDuplicatedFramesInsideCanvas() throws {
        let source = element(x: 0.97, y: 0.96, width: 0.05, height: 0.05)
        let document = WidgetDesignDocument(name: "Doc", elements: [source])

        let pasted = EditorDocumentOperations.pasteElements(document, clipboard: [source])
        let copy = try XCTUnwrap(pasted?.document.elements.last)

        XCTAssertEqual(copy.frame.x, 0.95, accuracy: 0.0001)
        XCTAssertEqual(copy.frame.y, 0.95, accuracy: 0.0001)
    }

    func testPasteRematerializesGroupsWithFreshIdentifiers() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.4, y: 0.1, groupID: groupID)
        var document = WidgetDesignDocument(name: "Doc", elements: [a, b])
        document.groups = [DesignGroup(id: groupID, name: "Pair", elementIDs: [a.id, b.id])]
        let newGroupID = UUID()
        let newA = UUID()
        let newB = UUID()

        let pasted = EditorDocumentOperations.pasteElements(
            document,
            clipboard: [a, b],
            newElementIDs: [newA, newB],
            newGroupIDs: [groupID: newGroupID]
        )

        XCTAssertEqual(pasted?.document.groups.count, 2)
        let created = pasted?.document.groups.first { $0.id == newGroupID }
        XCTAssertEqual(created?.name, "Pair")
        XCTAssertEqual(Set(created?.elementIDs ?? []), [newA, newB])
        XCTAssertEqual(pasted?.document.elements[2].groupID, newGroupID)
        XCTAssertEqual(pasted?.document.elements[3].groupID, newGroupID)
        // Original members keep their group; pasted copies must use the fresh ID.
        XCTAssertEqual(pasted?.document.elements[0].groupID, groupID)
        XCTAssertEqual(pasted?.document.elements[1].groupID, groupID)
        XCTAssertNotEqual(newGroupID, groupID)
    }

    func testPasteAfterUngroupStillRecreatesClipboardGroup() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.4, y: 0.1, groupID: groupID)
        // Document no longer contains the original group metadata.
        let document = WidgetDesignDocument(name: "Doc", elements: [
            DesignElement(id: a.id, kind: .shape, frame: a.frame),
            DesignElement(id: b.id, kind: .shape, frame: b.frame)
        ])
        let newGroupID = UUID()

        let pasted = EditorDocumentOperations.pasteElements(
            document,
            clipboard: [a, b],
            newGroupIDs: [groupID: newGroupID]
        )

        XCTAssertEqual(pasted?.document.groups.count, 1)
        XCTAssertEqual(pasted?.document.groups.first?.id, newGroupID)
        XCTAssertEqual(Set(pasted?.document.elements.suffix(2).compactMap(\.groupID) ?? []), [newGroupID])
    }

    func testDuplicateWholeGroupProducesIntactIndependentGroup() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.4, y: 0.1, groupID: groupID)
        var document = WidgetDesignDocument(name: "Doc", elements: [a, b])
        document.groups = [DesignGroup(id: groupID, name: "Pair", elementIDs: [a.id, b.id])]

        let duplicated = EditorDocumentOperations.duplicateElements(
            document,
            selectedIDs: [a.id, b.id]
        )

        XCTAssertEqual(duplicated?.document.elements.count, 4)
        XCTAssertEqual(duplicated?.document.groups.count, 2)
        let newGroup = duplicated?.document.groups.first { $0.id != groupID }
        XCTAssertEqual(newGroup?.elementIDs.count, 2)
        XCTAssertEqual(
            Set(duplicated?.document.elements.filter { $0.groupID == newGroup?.id }.map(\.id) ?? []),
            Set(newGroup?.elementIDs ?? [])
        )
    }

    func testPasteRejectsEmptyClipboard() {
        let document = WidgetDesignDocument(name: "Doc")
        XCTAssertNil(EditorDocumentOperations.pasteElements(document, clipboard: []))
    }

    func testPasteRestoresClipboardAssetsAfterSourceDeletion() throws {
        let assetID = UUID()
        let asset = AssetReference(
            id: assetID,
            fileName: "\(assetID.uuidString.lowercased()).jpg",
            mimeType: "image/jpeg",
            byteCount: 64
        )
        let image = DesignElement(
            kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.4),
            assetID: assetID
        )
        let document = WidgetDesignDocument(name: "Doc", elements: [image], assets: [asset])
        let clipboard = [image]
        let clipboardAssets = [asset]
        let emptied = try XCTUnwrap(
            EditorDocumentOperations.deleteElements(document, selectedIDs: [image.id])
        )
        XCTAssertTrue(emptied.assets.isEmpty)

        let pasted = try XCTUnwrap(
            EditorDocumentOperations.pasteElements(
                emptied,
                clipboard: clipboard,
                clipboardAssets: clipboardAssets
            )
        )

        XCTAssertEqual(pasted.document.assets, [asset])
        XCTAssertEqual(pasted.document.elements.first?.assetID, assetID)
        XCTAssertTrue(DesignValidator.validate(pasted.document).isEmpty)
    }

    func testPasteToleratesDuplicateClipboardAssetIDs() throws {
        let assetID = UUID()
        let asset = AssetReference(
            id: assetID,
            fileName: "\(assetID.uuidString.lowercased()).jpg",
            mimeType: "image/jpeg",
            byteCount: 64
        )
        let duplicate = AssetReference(
            id: assetID,
            fileName: "duplicate-\(asset.fileName)",
            mimeType: "image/jpeg",
            byteCount: 128
        )
        let image = DesignElement(
            kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.4),
            assetID: assetID
        )
        let emptied = WidgetDesignDocument(name: "Doc")

        let pasted = try XCTUnwrap(
            EditorDocumentOperations.pasteElements(
                emptied,
                clipboard: [image],
                clipboardAssets: [asset, duplicate]
            )
        )

        XCTAssertEqual(pasted.document.assets.count, 1)
        XCTAssertEqual(pasted.document.assets.first?.id, assetID)
        XCTAssertEqual(pasted.document.assets.first?.fileName, asset.fileName)
        XCTAssertTrue(DesignValidator.validate(pasted.document).isEmpty)
    }

    // MARK: - Layer order

    func testReorderToFrontAndBackPreservesRelativeOrder() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.2, y: 0.1)
        let c = element(x: 0.3, y: 0.1)
        let d = element(x: 0.4, y: 0.1)
        let elements = [a, b, c, d]

        let front = EditorDocumentOperations.reorderElements(elements, selectedIDs: [b.id, d.id], toFront: true)
        XCTAssertEqual(front?.map(\.id), [a.id, c.id, b.id, d.id])

        let back = EditorDocumentOperations.reorderElements(elements, selectedIDs: [b.id, d.id], toFront: false)
        XCTAssertEqual(back?.map(\.id), [b.id, d.id, a.id, c.id])
    }

    func testMoveSelectionForwardAndBackwardPreservesRelativeOrder() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.2, y: 0.1)
        let c = element(x: 0.3, y: 0.1)
        let d = element(x: 0.4, y: 0.1)
        let elements = [a, b, c, d]

        let forward = EditorDocumentOperations.moveElementsInStack(
            elements,
            selectedIDs: [a.id, c.id],
            direction: 1
        )
        XCTAssertEqual(forward?.map(\.id), [b.id, a.id, d.id, c.id])

        let backward = EditorDocumentOperations.moveElementsInStack(
            elements,
            selectedIDs: [b.id, d.id],
            direction: -1
        )
        XCTAssertEqual(backward?.map(\.id), [b.id, a.id, d.id, c.id])
    }

    func testLayerReorderNoOpDoesNotMutate() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.2, y: 0.1)
        XCTAssertNil(
            EditorDocumentOperations.reorderElements([a, b], selectedIDs: [a.id, b.id], toFront: true)
        )
        XCTAssertNil(
            EditorDocumentOperations.moveElementsInStack([a, b], selectedIDs: [b.id], direction: 1)
        )
        XCTAssertNil(
            EditorDocumentOperations.moveElementsInStack([a, b], selectedIDs: [a.id], direction: -1)
        )
    }

    func testLayerReorderDoesNotCorruptGroupRelationships() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        let b = element(x: 0.2, y: 0.1, groupID: groupID)
        let c = element(x: 0.3, y: 0.1)
        let reordered = EditorDocumentOperations.reorderElements(
            [a, b, c],
            selectedIDs: [a.id, b.id],
            toFront: true
        )

        XCTAssertEqual(reordered?.map(\.groupID), [nil, groupID, groupID])
        XCTAssertEqual(Set(reordered?.filter { $0.groupID == groupID }.map(\.id) ?? []), [a.id, b.id])
    }

    // MARK: - Movement

    func testGroupedMoveKeepsSpacingAndClampsToCanvas() throws {
        let a = element(x: 0.7, y: 0.1, width: 0.1, height: 0.1)
        let b = element(x: 0.8, y: 0.2, width: 0.1, height: 0.1)
        let moved = try XCTUnwrap(EditorDocumentOperations.moveElements(
            [a, b],
            selectedIDs: [a.id, b.id],
            deltaX: 0.2,
            deltaY: 0,
            snapIncrement: 0
        ))

        XCTAssertEqual(moved[0].frame.x, 0.8, accuracy: 0.0001)
        XCTAssertEqual(moved[1].frame.x, 0.9, accuracy: 0.0001)
        XCTAssertEqual(
            moved[1].frame.x - moved[0].frame.x,
            0.1,
            accuracy: 0.0001
        )
    }

    func testIndividualMoveAppliesSnapAndBounds() throws {
        let a = element(x: 0.1, y: 0.1, width: 0.2, height: 0.2)
        let moved = try XCTUnwrap(EditorDocumentOperations.moveElements(
            [a],
            selectedIDs: [a.id],
            deltaX: 0.03,
            deltaY: -0.2
        ))

        XCTAssertEqual(moved[0].frame.x, 0.125, accuracy: 0.0001)
        XCTAssertEqual(moved[0].frame.y, 0, accuracy: 0.0001)
    }

    func testMoveSnapIsReClampedInsideCanvas() throws {
        let a = element(x: 0.5, y: 0.1, width: 0.26, height: 0.2)
        let moved = try XCTUnwrap(EditorDocumentOperations.moveElements(
            [a],
            selectedIDs: [a.id],
            deltaX: 0.24,
            deltaY: 0
        ))

        XCTAssertLessThanOrEqual(moved[0].frame.x + moved[0].frame.width, 1)
        XCTAssertEqual(moved[0].frame.x, 0.74, accuracy: 0.0001)
    }

    func testMoveNoOpForEmptyOrBlockedDelta() {
        let a = element(x: 0, y: 0, width: 0.2, height: 0.2)
        XCTAssertNil(
            EditorDocumentOperations.moveElements([a], selectedIDs: [a.id], deltaX: -0.5, deltaY: 0)
        )
        XCTAssertNil(
            EditorDocumentOperations.moveElements([a], selectedIDs: [UUID()], deltaX: 0.1, deltaY: 0.1)
        )
    }

    // MARK: - Deletion / assets

    func testDeleteRemovesElementsAssetsAndEmptyGroupsWithoutOrphans() {
        let assetID = UUID()
        let sharedAssetID = UUID()
        let groupID = UUID()
        let image = DesignElement(
            kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.2, height: 0.2),
            assetID: assetID,
            groupID: groupID
        )
        let shared = DesignElement(
            kind: .image,
            frame: .init(x: 0.4, y: 0.1, width: 0.2, height: 0.2),
            assetID: sharedAssetID
        )
        let sibling = DesignElement(
            kind: .shape,
            frame: .init(x: 0.7, y: 0.1, width: 0.2, height: 0.2),
            groupID: groupID
        )
        let document = WidgetDesignDocument(
            name: "Doc",
            elements: [image, shared, sibling],
            groups: [DesignGroup(id: groupID, name: "Pair", elementIDs: [image.id, sibling.id])],
            assets: [
                AssetReference(
                    id: assetID,
                    fileName: "\(assetID.uuidString.lowercased()).jpg",
                    mimeType: "image/jpeg",
                    byteCount: 10
                ),
                AssetReference(
                    id: sharedAssetID,
                    fileName: "\(sharedAssetID.uuidString.lowercased()).jpg",
                    mimeType: "image/jpeg",
                    byteCount: 10
                )
            ]
        )

        let deleted = EditorDocumentOperations.deleteElements(document, selectedIDs: [image.id])

        XCTAssertEqual(deleted?.elements.map(\.id), [shared.id, sibling.id])
        XCTAssertEqual(deleted?.assets.map(\.id), [sharedAssetID])
        XCTAssertEqual(deleted?.groups.count, 1)
        XCTAssertEqual(deleted?.groups.first?.elementIDs, [sibling.id])
        XCTAssertEqual(deleted?.elements.first(where: { $0.id == sibling.id })?.groupID, groupID)
    }

    func testDeleteDropsGroupWhenLastMemberRemoved() {
        let groupID = UUID()
        let a = element(x: 0.1, y: 0.1, groupID: groupID)
        var document = WidgetDesignDocument(name: "Doc", elements: [a])
        document.groups = [DesignGroup(id: groupID, name: "Solo", elementIDs: [a.id])]

        let deleted = EditorDocumentOperations.deleteElements(document, selectedIDs: [a.id])
        XCTAssertTrue(deleted?.elements.isEmpty ?? false)
        XCTAssertTrue(deleted?.groups.isEmpty ?? false)
    }

    // MARK: - Undo / redo integrity

    func testGroupingAndUngroupingRoundTripThroughDesignHistory() {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.4, y: 0.1)
        var document = WidgetDesignDocument(name: "Doc", elements: [a, b])
        var history = DesignHistory()

        history.checkpoint(document)
        let grouped = EditorDocumentOperations.groupElements(document, selectedIDs: [a.id, b.id])!
        document = grouped
        XCTAssertEqual(document.groups.count, 1)

        history.checkpoint(document)
        document = EditorDocumentOperations.ungroupElements(document, selectedIDs: [a.id, b.id])!
        XCTAssertTrue(document.groups.isEmpty)

        let afterUndoUngroup = history.undo(current: document)!
        XCTAssertEqual(afterUndoUngroup.groups.count, 1)
        XCTAssertEqual(Set(afterUndoUngroup.elements.compactMap(\.groupID)).count, 1)

        let afterUndoGroup = history.undo(current: afterUndoUngroup)!
        XCTAssertTrue(afterUndoGroup.groups.isEmpty)
        XCTAssertTrue(afterUndoGroup.elements.allSatisfy { $0.groupID == nil })

        let redone = history.redo(current: afterUndoGroup)!
        XCTAssertEqual(redone.groups.count, 1)
    }

    func testDuplicateCreatesHistoryFriendlyDistinctDocuments() {
        let a = element(x: 0.1, y: 0.1)
        var document = WidgetDesignDocument(name: "Doc", elements: [a])
        var history = DesignHistory()
        history.checkpoint(document)

        let duplicated = EditorDocumentOperations.duplicateElements(document, selectedIDs: [a.id])!
        document = duplicated.document
        XCTAssertEqual(document.elements.count, 2)

        let restored = history.undo(current: document)!
        XCTAssertEqual(restored.elements.count, 1)
        let selection = EditorDocumentOperations.synchronizedSelection(
            selectedID: duplicated.pastedIDs.first,
            selectedLayerIDs: Set(duplicated.pastedIDs),
            multiSelectionEnabled: false,
            in: restored.elements
        )
        XCTAssertNil(selection.selectedID)
        XCTAssertTrue(selection.selectedLayerIDs.isEmpty)

        // Identical checkpoints are ignored so no-op edits do not grow history.
        history.checkpoint(restored)
        let before = history.undoStack.count
        history.checkpoint(restored)
        XCTAssertEqual(history.undoStack.count, before)
    }

    func testGroupedDocumentPersistsThroughValidatedCodecRoundTrip() throws {
        let a = element(x: 0.1, y: 0.1)
        let b = element(x: 0.4, y: 0.1)
        let document = WidgetDesignDocument(name: "Persist", elements: [a, b])
        let grouped = EditorDocumentOperations.groupElements(document, selectedIDs: [a.id, b.id])!
        let duplicated = EditorDocumentOperations.duplicateElements(
            grouped,
            selectedIDs: Set(grouped.elements.map(\.id))
        )!

        let data = try DesignDocumentCodec.encodeValidated(duplicated.document)
        let restored = try DesignDocumentCodec.decodeValidated(data)

        XCTAssertEqual(restored.elements.count, 4)
        XCTAssertEqual(restored.groups.count, 2)
        XCTAssertTrue(DesignValidator.validate(restored).isEmpty)
        for group in restored.groups {
            let members = restored.elements.filter { $0.groupID == group.id }
            XCTAssertEqual(Set(members.map(\.id)), Set(group.elementIDs))
        }
    }

    func testHistoryPreservesAssetReferencesAcrossDeleteUndo() {
        let assetID = UUID()
        let image = DesignElement(
            kind: .image,
            frame: .init(x: 0.1, y: 0.1, width: 0.4, height: 0.4),
            assetID: assetID
        )
        let asset = AssetReference(
            id: assetID,
            fileName: "\(assetID.uuidString.lowercased()).png",
            mimeType: "image/png",
            byteCount: 32
        )
        var document = WidgetDesignDocument(name: "Doc", elements: [image], assets: [asset])
        var history = DesignHistory()
        history.checkpoint(document)

        document = EditorDocumentOperations.deleteElements(document, selectedIDs: [image.id])!
        XCTAssertTrue(document.assets.isEmpty)

        let restored = history.undo(current: document)!
        XCTAssertEqual(restored.assets, [asset])
        XCTAssertEqual(restored.elements.first?.assetID, assetID)
    }

    // MARK: - Helpers

    private func element(
        x: Double,
        y: Double,
        width: Double = 0.2,
        height: Double = 0.2,
        groupID: UUID? = nil
    ) -> DesignElement {
        DesignElement(
            kind: .shape,
            frame: .init(x: x, y: y, width: width, height: height),
            groupID: groupID
        )
    }
}
