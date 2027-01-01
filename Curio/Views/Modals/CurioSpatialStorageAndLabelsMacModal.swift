import AppKit
import CurioCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

public enum MacSpatialStorageTab: String, CaseIterable, Identifiable, Sendable {
    case storage = "Storage Tree"
    case lending = "Lending Desk"
    case qrLabels = "QR Label Sheets"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .storage: return "shippingbox"
        case .lending: return "arrow.up.right.circle"
        case .qrLabels: return "qrcode.viewfinder"
        }
    }
}

public struct MacSpatialStorageSheetRequest: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var initialTab: MacSpatialStorageTab
    public var targetCollectionID: UUID?
    public var targetDocumentID: UUID?

    public init(
        id: UUID = UUID(),
        initialTab: MacSpatialStorageTab = .storage,
        targetCollectionID: UUID? = nil,
        targetDocumentID: UUID? = nil
    ) {
        self.id = id
        self.initialTab = initialTab
        self.targetCollectionID = targetCollectionID
        self.targetDocumentID = targetDocumentID
    }
}

extension WorkspaceStore {
    public func openSpatialStorageModal(
        tab: MacSpatialStorageTab = .storage,
        collectionID: UUID? = nil,
        documentID: UUID? = nil
    ) {
        guard !isAppLocked else { return }
        CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
        let resolvedCollectionID = collectionID
            ?? (activeCollection?.containerKind == .collection ? activeCollection?.id : nil)
        let resolvedDocID = documentID ?? primarySelectedDocument?.id
        spatialStorageSheetRequest = MacSpatialStorageSheetRequest(
            initialTab: tab,
            targetCollectionID: resolvedCollectionID,
            targetDocumentID: resolvedDocID
        )
    }
}

private struct MacInlinePDFPreviewView: NSViewRepresentable {
    let pdfData: Data?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .clear
        return view
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        if let data = pdfData, let doc = PDFDocument(data: data) {
            nsView.document = doc
        } else {
            nsView.document = nil
        }
    }
}

public struct MacSpatialStorageAndLabelsSheet: View {
    @Bindable var store: WorkspaceStore
    public let request: MacSpatialStorageSheetRequest

    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: MacSpatialStorageTab
    @State private var newContainerName: String = ""
    @State private var newContainerTier: CurioStorageContainerTier = .box
    @State private var newContainerParentID: UUID? = nil
    @State private var expandedNodeIDs: Set<UUID> = []
    @State private var assignTargetContainerID: UUID? = nil

    // Lending form state
    @State private var lendingCollectionID: UUID?
    @State private var lendingDocumentID: UUID?
    @State private var borrowerName: String = ""
    @State private var hasDueBackDate: Bool = true
    @State private var dueBackDate: Date = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var lendingNote: String = ""

    // QR Label Sheet state
    @State private var labelPreset: CurioLabelSheetPreset = .avery5163
    @State private var showCutGuides: Bool = true
    @State private var startSlotOffset: Int = 0
    @State private var useCollectionItemsForLabels: Bool = false
    @State private var selectedLabelTargetIDs: Set<UUID> = []
    @State private var statusBanner: String? = nil

    public init(store: WorkspaceStore, request: MacSpatialStorageSheetRequest) {
        self.store = store
        self.request = request
        self._selectedTab = State(initialValue: request.initialTab)
        self._lendingCollectionID = State(initialValue: request.targetCollectionID)
        self._lendingDocumentID = State(initialValue: request.targetDocumentID)
    }

    private var unlockedCollections: [CollectionSchema] {
        store.collections.filter { col in
            col.containerKind == .collection && (!col.isLocked || store.isCollectionUnlocked(col))
        }
    }

    private var unlockedDocumentsByCollection: [UUID: [DocumentRecord]] {
        var map: [UUID: [DocumentRecord]] = [:]
        for col in unlockedCollections {
            map[col.id] = store.coreStore.documents(in: col.id)
        }
        return map
    }

    private var spatialRoots: [CurioSpatialNode] {
        CurioSpatialStorageEngine.buildSpatialTree(
            collections: unlockedCollections,
            fieldsByCollection: store.coreStore.fieldsByCollection,
            documentsByCollection: unlockedDocumentsByCollection
        )
    }

    private var allSpatialNodes: [CurioSpatialNode] {
        CurioSpatialStorageEngine.flattenTree(spatialRoots)
    }

    private var activeLoansList: [CurioLendingLoanItem] {
        CurioLendingWorkflowEngine.activeLoans(
            collections: unlockedCollections,
            fieldsByCollection: store.coreStore.fieldsByCollection,
            documentsByCollection: unlockedDocumentsByCollection
        )
    }

    private var targetItemContext: (collection: CollectionSchema, document: DocumentRecord, title: String)? {
        guard let colID = request.targetCollectionID,
              let docID = request.targetDocumentID,
              let col = unlockedCollections.first(where: { $0.id == colID }),
              let doc = store.coreStore.documents(in: colID).first(where: { $0.id == docID }) else {
            return nil
        }
        let fields = store.coreStore.fields(for: colID)
        return (col, doc, doc.primaryTitle(fields: fields))
    }

    private var availableLabelSpecs: [CurioQRLabelCardSpec] {
        if !useCollectionItemsForLabels {
            return allSpatialNodes.map(CurioQRLabelCardSpec.fromSpatialNode)
        }
        guard let colID = request.targetCollectionID ?? unlockedCollections.first?.id,
              let col = unlockedCollections.first(where: { $0.id == colID }) else {
            return []
        }
        let fields = store.coreStore.fields(for: colID)
        let docs = store.coreStore.documents(in: colID)
        let nodeByID = Dictionary(uniqueKeysWithValues: allSpatialNodes.map { ($0.id, $0) })
        let storageCol = CurioSpatialStorageEngine.findStorageCollection(
            collections: unlockedCollections,
            fieldsByCollection: store.coreStore.fieldsByCollection
        )
        let storageLinkField = storageCol.flatMap { sc in
            fields.first { $0.kind == .documentReference && $0.configuration.targetCollectionID == sc.id }
        }

        return docs.map { doc in
            var breadcrumb = col.name
            var badge = ""
            if let lf = storageLinkField,
               case .documentRef(let cid) = doc.values[lf.id],
               let node = nodeByID[cid] {
                breadcrumb = node.breadcrumbPath
                badge = node.containerCode
            }
            return CurioQRLabelCardSpec(
                id: doc.id,
                title: doc.primaryTitle(fields: fields),
                codeBadge: badge,
                breadcrumbSubtitle: breadcrumb,
                contentsSummary: col.name,
                qrPayload: BarcodeEngine.makeCurioDocumentDeepLink(documentID: doc.id, collectionID: colID)
            )
        }
    }

    private var selectedLabelSpecs: [CurioQRLabelCardSpec] {
        let specs = availableLabelSpecs
        if selectedLabelTargetIDs.isEmpty {
            return specs
        }
        return specs.filter { selectedLabelTargetIDs.contains($0.id) }
    }

    private var generatedPDFData: Data? {
        try? CurioQRLabelSheetRenderer.renderPDFData(
            labels: selectedLabelSpecs,
            preset: labelPreset,
            showCutGuides: showCutGuides,
            startSlotOffset: startSlotOffset
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            modalHeaderBar
            Divider().opacity(0.35)

            if let statusBanner {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(statusBanner)
                        .font(CurioTypography.secondaryMetaMedium)
                    Spacer()
                    Button("Dismiss") {
                        self.statusBanner = nil
                    }
                    .buttonStyle(.plain)
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Color.accentColor.opacity(0.08))
            }

            Group {
                switch selectedTab {
                case .storage:
                    storageHierarchyTab
                case .lending:
                    lendingDeskTab
                case .qrLabels:
                    qrLabelSheetTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 620)
        .onAppear {
            expandedNodeIDs = Set(allSpatialNodes.map(\.id))
            if allSpatialNodes.isEmpty && !unlockedCollections.isEmpty {
                useCollectionItemsForLabels = (selectedTab == .qrLabels && request.targetCollectionID != nil)
            }
            selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
        }
    }

    // MARK: - Unified 52pt Modal Header

    private var modalHeaderBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                CurioMacToolbarIcon("xmark")
                    .frame(width: 24, height: 24)
            }
            .curioGlassButton(shape: .circle)
            .help("Close")
            .accessibilityLabel("Close Storage & QR Labels")
            .keyboardShortcut(.cancelAction)

            Text("Storage, Lending & QR Box Labels")
                .font(CurioTypography.sheetTitle)
                .lineLimit(1)

            Spacer()

            Picker("Section", selection: $selectedTab) {
                ForEach(MacSpatialStorageTab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.symbolName)
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 340)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
    }

    // MARK: - Tab 1: Spatial Container Tree (Room → Shelf → Box → Item)

    private var storageHierarchyTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Create Room / Shelf / Box bar
            VStack(alignment: .leading, spacing: 8) {
                Text("ADD STORAGE CONTAINER (ROOM → SHELF → BOX)")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Picker("Tier", selection: $newContainerTier) {
                        ForEach(CurioStorageContainerTier.allCases) { tier in
                            Label(tier.displayName, systemImage: tier.symbolName).tag(tier)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)

                    TextField("e.g. Garage, North Rack B, Winter Gear Bin…", text: $newContainerName)
                        .textFieldStyle(.roundedBorder)
                        .font(CurioTypography.rowTitle)

                    Picker("Inside", selection: $newContainerParentID) {
                        Text("Top Level (No Parent)").tag(UUID?.none)
                        ForEach(allSpatialNodes) { node in
                            Text(node.breadcrumbPath).tag(UUID?.some(node.id))
                        }
                    }
                    .frame(width: 210)

                    Button("Add Container") {
                        createContainerAction()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(newContainerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let ctx = targetItemContext,
               ctx.collection.name.caseInsensitiveCompare(CurioSpatialStorageEngine.canonicalStorageCollectionName) != .orderedSame {
                HStack(spacing: 10) {
                    Image(systemName: "shippingbox.and.arrow.backward.fill")
                        .foregroundStyle(.orange)
                    Text("Place “\(ctx.title)” inside:")
                        .font(CurioTypography.rowTitleSelected)
                        .lineLimit(1)
                    Picker("Container", selection: $assignTargetContainerID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(allSpatialNodes) { node in
                            Text("\(node.breadcrumbPath) [\(node.containerCode)]").tag(UUID?.some(node.id))
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280)

                    Button("Save Location") {
                        do {
                            try CurioSpatialStorageEngine.assignItemToStorageContainer(
                                documentID: ctx.document.id,
                                collectionID: ctx.collection.id,
                                containerID: assignTargetContainerID,
                                in: store.coreStore
                            )
                            statusBanner = assignTargetContainerID == nil
                                ? "Cleared storage location for “\(ctx.title)”."
                                : "Assigned “\(ctx.title)” to storage container."
                        } catch {
                            store.alertBannerMessage = error.localizedDescription
                        }
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if spatialRoots.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "shippingbox")
                        .font(CurioTypography.brandDisplay)
                        .foregroundStyle(.secondary)
                    Text("No Storage Containers Yet")
                        .font(CurioTypography.sheetTitle)
                    Text("Create Rooms, Shelves, and Boxes above to track physical storage and print scannable curio:// QR box stickers.")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(spatialRoots) { root in
                            spatialNodeRow(root, depth: 0)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
    }

    private func spatialNodeRow(_ node: CurioSpatialNode, depth: Int) -> AnyView {
        let isExpanded = expandedNodeIDs.contains(node.id)
        let hasChildrenOrItems = !node.children.isEmpty || !node.directItems.isEmpty
        return AnyView(
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if depth > 0 {
                        Spacer().frame(width: CGFloat(depth) * 18)
                    }
                    Button {
                        if isExpanded {
                            expandedNodeIDs.remove(node.id)
                        } else {
                            expandedNodeIDs.insert(node.id)
                        }
                    } label: {
                        Image(systemName: hasChildrenOrItems ? (isExpanded ? "chevron.down" : "chevron.right") : "circle.fill")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                            .frame(width: 14)
                    }
                    .buttonStyle(.plain)

                    Image(systemName: node.tier.symbolName)
                        .foregroundStyle(.orange)

                    Text(node.title)
                        .font(CurioTypography.rowTitleSelected)

                    if !node.containerCode.isEmpty {
                        Text(node.containerCode)
                            .font(CurioTypography.badge)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                            .foregroundStyle(.orange)
                    }

                    Text(node.tier.displayName)
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text(node.recursiveItemCount == 1 ? "1 item" : "\(node.recursiveItemCount) items")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)

                    Button("Print QR") {
                        useCollectionItemsForLabels = false
                        selectedLabelTargetIDs = [node.id]
                        selectedTab = .qrLabels
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Open") {
                        store.selectCollection(node.storageCollectionID, selectingDocumentID: node.id)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                if isExpanded {
                    ForEach(node.directItems) { item in
                        HStack(spacing: 8) {
                            Spacer().frame(width: CGFloat(depth + 1) * 18 + 14)
                            Image(systemName: "cube.box")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                            Text(item.title)
                                .font(CurioTypography.rowTitle)
                            Text(item.collectionName)
                                .font(CurioTypography.badge)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                            Spacer()
                            Button("Jump") {
                                store.selectCollection(item.collectionID, selectingDocumentID: item.id)
                                dismiss()
                            }
                            .buttonStyle(.plain)
                            .font(CurioTypography.badge)
                            .foregroundStyle(Color.accentColor)
                        }
                        .padding(.vertical, 3)
                    }

                    ForEach(node.children) { child in
                        spatialNodeRow(child, depth: depth + 1)
                    }
                }
            }
        )
    }

    private func createContainerAction() {
        do {
            if let created = try CurioSpatialStorageEngine.createStorageContainer(
                name: newContainerName,
                tier: newContainerTier,
                parentContainerID: newContainerParentID,
                in: store.coreStore
            ) {
                expandedNodeIDs.insert(created.id)
                if let pid = newContainerParentID {
                    expandedNodeIDs.insert(pid)
                }
                selectedLabelTargetIDs.insert(created.id)
                statusBanner = "Created \(newContainerTier.displayName) “\(newContainerName.trimmingCharacters(in: .whitespacesAndNewlines))”."
                newContainerName = ""
            }
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }

    // MARK: - Tab 2: Lending Desk ("Lent To / Due Back")

    private var lendingDeskTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("CHECK OUT / LEND AN ITEM")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Picker("Collection", selection: $lendingCollectionID) {
                        Text("Select Collection…").tag(UUID?.none)
                        ForEach(unlockedCollections) { col in
                            Text(col.name).tag(UUID?.some(col.id))
                        }
                    }
                    .frame(width: 200)
                    .onChange(of: lendingCollectionID) { _, newColID in
                        if let newColID {
                            let docs = store.coreStore.documents(in: newColID)
                            if !docs.contains(where: { $0.id == lendingDocumentID }) {
                                lendingDocumentID = docs.first?.id
                            }
                        }
                    }

                    let candidateDocs: [DocumentRecord] = lendingCollectionID.map { store.coreStore.documents(in: $0) } ?? []
                    let candidateFields: [FieldDefinition] = lendingCollectionID.map { store.coreStore.fields(for: $0) } ?? []

                    Picker("Item", selection: $lendingDocumentID) {
                        Text("Select Item…").tag(UUID?.none)
                        ForEach(candidateDocs) { doc in
                            Text(doc.primaryTitle(fields: candidateFields)).tag(UUID?.some(doc.id))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                HStack(spacing: 10) {
                    TextField("Lent to (Borrower name)…", text: $borrowerName)
                        .textFieldStyle(.roundedBorder)
                        .font(CurioTypography.rowTitle)

                    Toggle("Due Back", isOn: $hasDueBackDate)
                        .font(CurioTypography.secondaryMetaMedium)

                    if hasDueBackDate {
                        DatePicker("", selection: $dueBackDate, displayedComponents: .date)
                            .labelsHidden()
                            .frame(width: 120)
                    }

                    TextField("Optional note…", text: $lendingNote)
                        .textFieldStyle(.roundedBorder)
                        .font(CurioTypography.rowTitle)
                        .frame(width: 150)

                    Button("Check Out") {
                        performCheckOut()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lendingCollectionID == nil || lendingDocumentID == nil || borrowerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(12)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Text("ACTIVE & OVERDUE LOANS (\(activeLoansList.count))")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Due Back dates sync automatically with Calendar View & Local Reminders")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            if activeLoansList.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal")
                        .font(CurioTypography.brandDisplay)
                        .foregroundStyle(.green)
                    Text("All Items Accounted For")
                        .font(CurioTypography.sheetTitle)
                    Text("Nothing is currently lent out across your unlocked collections.")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(activeLoansList) { loan in
                            HStack(spacing: 10) {
                                Image(systemName: loan.status.symbolName)
                                    .foregroundStyle(loan.status == .overdue ? .red : .orange)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(loan.title)
                                            .font(CurioTypography.rowTitleSelected)
                                        Text(loan.collectionName)
                                            .font(CurioTypography.badge)
                                            .foregroundStyle(.secondary)
                                    }
                                    HStack(spacing: 8) {
                                        Text("Lent to \(loan.borrower)")
                                            .font(CurioTypography.secondaryMetaMedium)
                                        if let due = loan.dueBackDate {
                                            Text("Due \(due.formatted(date: .abbreviated, time: .omitted))")
                                                .font(CurioTypography.secondaryMeta)
                                                .foregroundStyle(loan.status == .overdue ? .red : .secondary)
                                        }
                                    }
                                }

                                Spacer()

                                Text(loan.status.rawValue.uppercased())
                                    .font(CurioTypography.badge)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background((loan.status == .overdue ? Color.red : Color.orange).opacity(0.15), in: Capsule())
                                    .foregroundStyle(loan.status == .overdue ? .red : .orange)

                                Button("Mark Returned") {
                                    do {
                                        _ = try CurioLendingWorkflowEngine.returnItem(
                                            documentID: loan.id,
                                            collectionID: loan.collectionID,
                                            in: store.coreStore
                                        )
                                        statusBanner = "Marked “\(loan.title)” as returned from \(loan.borrower)."
                                    } catch {
                                        store.alertBannerMessage = error.localizedDescription
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .padding(10)
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(16)
    }

    private func performCheckOut() {
        guard let colID = lendingCollectionID, let docID = lendingDocumentID else { return }
        do {
            _ = try CurioLendingWorkflowEngine.checkOutItem(
                documentID: docID,
                collectionID: colID,
                borrower: borrowerName,
                dueBackDate: hasDueBackDate ? dueBackDate : nil,
                note: lendingNote,
                in: store.coreStore
            )
            statusBanner = "Checked out item to \(borrowerName.trimmingCharacters(in: .whitespacesAndNewlines))."
            borrowerName = ""
            lendingNote = ""
        } catch {
            store.alertBannerMessage = error.localizedDescription
        }
    }

    // MARK: - Tab 3: Printable Multi-Up PDF / Avery QR Box Label Sheets

    private var qrLabelSheetTab: some View {
        HStack(spacing: 16) {
            // Left controls & label checklist
            VStack(alignment: .leading, spacing: 12) {
                Text("SHEET STOCK & LAYOUT")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)

                Picker("Label Stock", selection: $labelPreset) {
                    ForEach(CurioLabelSheetPreset.allCases) { preset in
                        Text(preset.shortName).tag(preset)
                    }
                }
                .onChange(of: labelPreset) { _, newPreset in
                    if startSlotOffset >= newPreset.labelsPerPage {
                        startSlotOffset = 0
                    }
                }

                Picker("Source", selection: $useCollectionItemsForLabels) {
                    Text("Storage Boxes (\(allSpatialNodes.count))").tag(false)
                    Text("Active Collection Items").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: useCollectionItemsForLabels) { _, _ in
                    selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
                }

                HStack {
                    Toggle("Dashed Cut Guides", isOn: $showCutGuides)
                        .font(CurioTypography.secondaryMetaMedium)
                    Spacer()
                    Stepper("Skip \(startSlotOffset) slots", value: $startSlotOffset, in: 0...max(0, labelPreset.labelsPerPage - 1))
                        .font(CurioTypography.secondaryMeta)
                }

                Divider()

                HStack {
                    Text("LABELS TO PRINT (\(selectedLabelSpecs.count))")
                        .font(CurioTypography.badge)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Select All") {
                        selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
                    }
                    .buttonStyle(.plain)
                    .font(CurioTypography.badge)
                    .foregroundStyle(Color.accentColor)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(availableLabelSpecs) { spec in
                            let isSelected = selectedLabelTargetIDs.isEmpty || selectedLabelTargetIDs.contains(spec.id)
                            Button {
                                if selectedLabelTargetIDs.isEmpty {
                                    selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
                                }
                                if selectedLabelTargetIDs.contains(spec.id) {
                                    selectedLabelTargetIDs.remove(spec.id)
                                } else {
                                    selectedLabelTargetIDs.insert(spec.id)
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(spec.codeBadge.isEmpty ? spec.title : "[\(spec.codeBadge)] \(spec.title)")
                                            .font(CurioTypography.rowTitle)
                                            .lineLimit(1)
                                        if !spec.breadcrumbSubtitle.isEmpty {
                                            Text(spec.breadcrumbSubtitle)
                                                .font(CurioTypography.secondaryMeta)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        exportLabelSheetPDF()
                    } label: {
                        Label("Export PDF…", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .disabled(generatedPDFData == nil)

                    Button {
                        printLabelSheetPDF()
                    } label: {
                        Label("Print Sheet…", systemImage: "printer.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(generatedPDFData == nil)
                }
            }
            .frame(width: 320)

            // Right live PDFKit multi-up sheet preview
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(labelPreset.displayName)
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.05))
                    if let pdfData = generatedPDFData {
                        MacInlinePDFPreviewView(pdfData: pdfData)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "qrcode")
                                .font(CurioTypography.brandDisplay)
                                .foregroundStyle(.secondary)
                            Text("Create or select at least one box or item to preview its printable QR sticker sheet.")
                                .font(CurioTypography.secondaryMeta)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 260)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
    }

    private func exportLabelSheetPDF() {
        guard let data = generatedPDFData else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "Curio-QR-Labels-\(labelPreset.rawValue).pdf"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                statusBanner = "Saved QR label sheet PDF to \(url.lastPathComponent)."
            } catch {
                store.alertBannerMessage = error.localizedDescription
            }
        }
    }

    private func printLabelSheetPDF() {
        guard let data = generatedPDFData,
              let pdfDoc = PDFDocument(data: data) else { return }
        let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .fit
        if let op = pdfDoc.printOperation(for: printInfo, scalingMode: .pageScaleNone, autoRotate: false) {
            op.showsPrintPanel = true
            op.showsProgressPanel = true
            op.run()
        }
    }
}
