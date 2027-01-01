import CurioCore
import PDFKit
import SwiftUI
import UIKit

public enum MobileSpatialStorageTab: String, CaseIterable, Identifiable, Sendable {
    case storage = "Storage"
    case lending = "Lending"
    case qrLabels = "QR Labels"

    public var id: String { rawValue }
}

private struct MobileInlinePDFPreview: UIViewRepresentable {
    let pdfData: Data?

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = .secondarySystemBackground
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if let data = pdfData, let doc = PDFDocument(data: data) {
            uiView.document = doc
        } else {
            uiView.document = nil
        }
    }
}

public struct MobileSpatialStorageAndLabelsSheet: View {
    @Bindable var store: MobileWorkspaceStore
    public var initialTab: MobileSpatialStorageTab = .storage
    public var initialCollectionID: UUID? = nil
    public var initialDocumentID: UUID? = nil

    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: MobileSpatialStorageTab
    @State private var newContainerName: String = ""
    @State private var newContainerTier: CurioStorageContainerTier = .box
    @State private var newContainerParentID: UUID? = nil
    @State private var assignTargetContainerID: UUID? = nil

    // Lending state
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

    public init(
        store: MobileWorkspaceStore,
        initialTab: MobileSpatialStorageTab = .storage,
        initialCollectionID: UUID? = nil,
        initialDocumentID: UUID? = nil
    ) {
        self.store = store
        self.initialTab = initialTab
        self.initialCollectionID = initialCollectionID
        self.initialDocumentID = initialDocumentID
        self._selectedTab = State(initialValue: initialTab)
        self._lendingCollectionID = State(initialValue: initialCollectionID)
        self._lendingDocumentID = State(initialValue: initialDocumentID)
    }

    private var itemCollections: [CollectionSchema] {
        store.unlockedCollections.filter { $0.containerKind == .collection }
    }

    private var unlockedDocumentsByCollection: [UUID: [DocumentRecord]] {
        var map: [UUID: [DocumentRecord]] = [:]
        for col in itemCollections {
            map[col.id] = store.documents(in: col.id)
        }
        return map
    }

    private var spatialRoots: [CurioSpatialNode] {
        CurioSpatialStorageEngine.buildSpatialTree(
            collections: itemCollections,
            fieldsByCollection: store.coreStore.fieldsByCollection,
            documentsByCollection: unlockedDocumentsByCollection
        )
    }

    private var allSpatialNodes: [CurioSpatialNode] {
        CurioSpatialStorageEngine.flattenTree(spatialRoots)
    }

    private var activeLoansList: [CurioLendingLoanItem] {
        CurioLendingWorkflowEngine.activeLoans(
            collections: itemCollections,
            fieldsByCollection: store.coreStore.fieldsByCollection,
            documentsByCollection: unlockedDocumentsByCollection
        )
    }

    private var targetItemContext: (collection: CollectionSchema, document: DocumentRecord, title: String)? {
        guard let colID = initialCollectionID,
              let docID = initialDocumentID,
              let col = itemCollections.first(where: { $0.id == colID }),
              let doc = store.documents(in: colID).first(where: { $0.id == docID }) else {
            return nil
        }
        let fields = store.fields(for: colID)
        return (col, doc, doc.primaryTitle(fields: fields))
    }

    private var availableLabelSpecs: [CurioQRLabelCardSpec] {
        if !useCollectionItemsForLabels {
            return allSpatialNodes.map(CurioQRLabelCardSpec.fromSpatialNode)
        }
        guard let colID = initialCollectionID ?? itemCollections.first?.id,
              let col = itemCollections.first(where: { $0.id == colID }) else {
            return []
        }
        let fields = store.fields(for: colID)
        let docs = store.documents(in: colID)
        let nodeByID = Dictionary(uniqueKeysWithValues: allSpatialNodes.map { ($0.id, $0) })
        let storageCol = CurioSpatialStorageEngine.findStorageCollection(
            collections: itemCollections,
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
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedTab) {
                    ForEach(MobileSpatialStorageTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch selectedTab {
                case .storage:
                    storageTabList
                case .lending:
                    lendingTabList
                case .qrLabels:
                    qrLabelsTabList
                }
            }
            .navigationTitle("Storage & QR Labels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                CurioTipKitCoordinator.markSpatialStorageOrReceiptScanUsed()
                if allSpatialNodes.isEmpty && !itemCollections.isEmpty && initialCollectionID != nil {
                    useCollectionItemsForLabels = (selectedTab == .qrLabels)
                }
                selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
            }
        }
    }

    // MARK: - Storage Tab

    private var storageTabList: some View {
        List {
            if let ctx = targetItemContext,
               ctx.collection.name.caseInsensitiveCompare(CurioSpatialStorageEngine.canonicalStorageCollectionName) != .orderedSame {
                Section("Place “\(ctx.title)” Inside") {
                    Picker("Container", selection: $assignTargetContainerID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(allSpatialNodes) { node in
                            Text("\(node.breadcrumbPath) [\(node.containerCode)]").tag(UUID?.some(node.id))
                        }
                    }
                    Button {
                        do {
                            try CurioSpatialStorageEngine.assignItemToStorageContainer(
                                documentID: ctx.document.id,
                                collectionID: ctx.collection.id,
                                containerID: assignTargetContainerID,
                                in: store.coreStore
                            )
                            store.reconcileLocalDateNotifications()
                            store.showToast("Saved storage location")
                        } catch {
                            store.showToast(error.localizedDescription)
                        }
                    } label: {
                        Label("Save Storage Location", systemImage: "shippingbox.and.arrow.backward.fill")
                    }
                }
            }

            Section("Add Room, Shelf, or Box") {
                Picker("Type", selection: $newContainerTier) {
                    ForEach(CurioStorageContainerTier.allCases) { tier in
                        Label(tier.displayName, systemImage: tier.symbolName).tag(tier)
                    }
                }
                TextField("Container Name (e.g. Garage, Shelf B, Gear Bin)", text: $newContainerName)
                Picker("Parent Location", selection: $newContainerParentID) {
                    Text("Top Level (No Parent)").tag(UUID?.none)
                    ForEach(allSpatialNodes) { node in
                        Text(node.breadcrumbPath).tag(UUID?.some(node.id))
                    }
                }
                Button {
                    do {
                        if let created = try CurioSpatialStorageEngine.createStorageContainer(
                            name: newContainerName,
                            tier: newContainerTier,
                            parentContainerID: newContainerParentID,
                            in: store.coreStore
                        ) {
                            selectedLabelTargetIDs.insert(created.id)
                            store.showToast("Created \(newContainerTier.displayName)")
                            newContainerName = ""
                        }
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                } label: {
                    Label("Add Container", systemImage: "plus.circle.fill")
                }
                .disabled(newContainerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section("Physical Hierarchy (Room → Shelf → Box)") {
                if allSpatialNodes.isEmpty {
                    Text("Create Rooms, Shelves, and Boxes above to map physical locations and print scannable curio:// QR box labels.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(allSpatialNodes) { node in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: node.tier.symbolName)
                                    .foregroundStyle(.orange)
                                Text(node.breadcrumbPath)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                if !node.containerCode.isEmpty {
                                    Text(node.containerCode)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.16), in: Capsule())
                                        .foregroundStyle(.orange)
                                }
                            }

                            HStack {
                                Text(node.recursiveItemCount == 1 ? "1 stored item" : "\(node.recursiveItemCount) stored items")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Print QR") {
                                    useCollectionItemsForLabels = false
                                    selectedLabelTargetIDs = [node.id]
                                    selectedTab = .qrLabels
                                }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.bordered)
                            }

                            if !node.directItems.isEmpty {
                                ForEach(node.directItems) { item in
                                    HStack(spacing: 6) {
                                        Image(systemName: "cube.box")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text(item.title)
                                            .font(.footnote)
                                        Spacer()
                                        Text(item.collectionName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    // MARK: - Lending Tab

    private var lendingTabList: some View {
        List {
            Section("Check Out / Lend Item") {
                Picker("Collection", selection: $lendingCollectionID) {
                    Text("Select Collection…").tag(UUID?.none)
                    ForEach(itemCollections) { col in
                        Text(col.name).tag(UUID?.some(col.id))
                    }
                }
                .onChange(of: lendingCollectionID) { _, newCol in
                    if let newCol {
                        let docs = store.documents(in: newCol)
                        if !docs.contains(where: { $0.id == lendingDocumentID }) {
                            lendingDocumentID = docs.first?.id
                        }
                    }
                }

                let docs = lendingCollectionID.map { store.documents(in: $0) } ?? []
                let fields = lendingCollectionID.map { store.fields(for: $0) } ?? []

                Picker("Item", selection: $lendingDocumentID) {
                    Text("Select Item…").tag(UUID?.none)
                    ForEach(docs) { doc in
                        Text(doc.primaryTitle(fields: fields)).tag(UUID?.some(doc.id))
                    }
                }

                TextField("Lent To (Borrower Name)", text: $borrowerName)
                Toggle("Set Due Back Date", isOn: $hasDueBackDate)
                if hasDueBackDate {
                    DatePicker("Due Back", selection: $dueBackDate, displayedComponents: .date)
                }
                TextField("Optional Note", text: $lendingNote)

                Button {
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
                        store.reconcileLocalDateNotifications(requestPermissionIfNeeded: hasDueBackDate)
                        store.showToast("Checked out to \(borrowerName)")
                        borrowerName = ""
                        lendingNote = ""
                    } catch {
                        store.showToast(error.localizedDescription)
                    }
                } label: {
                    Label("Check Out Item", systemImage: "arrow.up.right.circle.fill")
                }
                .disabled(lendingCollectionID == nil || lendingDocumentID == nil || borrowerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section("Active & Overdue Loans (\(activeLoansList.count))") {
                if activeLoansList.isEmpty {
                    Text("Nothing is currently lent out across your unlocked collections.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(activeLoansList) { loan in
                        HStack(spacing: 10) {
                            Image(systemName: loan.status.symbolName)
                                .foregroundStyle(loan.status == .overdue ? .red : .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(loan.title)
                                    .font(.subheadline.weight(.semibold))
                                Text("Lent to \(loan.borrower)")
                                    .font(.footnote)
                                if let due = loan.dueBackDate {
                                    Text("Due \(due.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption)
                                        .foregroundStyle(loan.status == .overdue ? .red : .secondary)
                                }
                            }
                            Spacer()
                            Button("Returned") {
                                do {
                                    _ = try CurioLendingWorkflowEngine.returnItem(
                                        documentID: loan.id,
                                        collectionID: loan.collectionID,
                                        in: store.coreStore
                                    )
                                    store.reconcileLocalDateNotifications()
                                    store.showToast("Marked returned")
                                } catch {
                                    store.showToast(error.localizedDescription)
                                }
                            }
                            .buttonStyle(.bordered)
                            .font(.caption.weight(.semibold))
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    // MARK: - QR Labels Tab

    private var qrLabelsTabList: some View {
        List {
            Section("Avery / A4 Sticker Layout") {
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
                    Text("Storage Boxes").tag(false)
                    Text("Collection Items").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: useCollectionItemsForLabels) { _, _ in
                    selectedLabelTargetIDs = Set(availableLabelSpecs.map(\.id))
                }

                Toggle("Dashed Cut Guides", isOn: $showCutGuides)
                Stepper("Skip First \(startSlotOffset) Slots", value: $startSlotOffset, in: 0...max(0, labelPreset.labelsPerPage - 1))
            }

            Section("Sheet Preview (\(selectedLabelSpecs.count) Labels)") {
                if let pdfData = generatedPDFData {
                    MobileInlinePDFPreview(pdfData: pdfData)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    Button {
                        airPrintLabelSheet(pdfData: pdfData)
                    } label: {
                        Label("AirPrint QR Label Sheet…", systemImage: "printer.fill")
                    }

                    if let tempURL = writeTempLabelPDF(pdfData) {
                        ShareLink(item: tempURL) {
                            Label("Share / Save PDF…", systemImage: "square.and.arrow.up")
                        }
                    }
                } else {
                    Text("Create or select at least one storage container or item to generate a printable QR sheet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if !availableLabelSpecs.isEmpty {
                Section("Included Labels") {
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
                            HStack {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(spec.codeBadge.isEmpty ? spec.title : "[\(spec.codeBadge)] \(spec.title)")
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                    if !spec.breadcrumbSubtitle.isEmpty {
                                        Text(spec.breadcrumbSubtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func writeTempLabelPDF(_ data: Data) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Curio-QR-Labels-\(labelPreset.rawValue).pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func airPrintLabelSheet(pdfData: Data) {
        guard UIPrintInteractionController.canPrint(pdfData) else {
            store.showToast("AirPrint is unavailable for this document.")
            return
        }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = "Curio QR Box Labels"
        controller.printInfo = info
        controller.printingItem = pdfData
        controller.present(animated: true)
    }
}
