import CurioCore
import SwiftUI
import TipKit
import UIKit

// MARK: - MobileWorkspaceStore Web Clips Support

extension MobileWorkspaceStore {
    public var webClipsCollection: CollectionSchema? {
        coreStore.webClipsCollection
    }

    public var savedWebClipsCount: Int {
        guard let wc = webClipsCollection else { return 0 }
        return documents(in: wc.id).count
    }

    public var shouldShowWebClipsSectionOnPad: Bool {
        let isSelected = !showingPadWorkspaceHome
            && selectedTab == 0
            && webClipsCollection != nil
            && selectedCollectionID == webClipsCollection?.id
        return savedWebClipsCount > 0 || isSelected
    }

    public var shouldShowWebClipsSectionOnPhone: Bool {
        savedWebClipsCount > 0
    }

    public func ensureWebClipsCollectionID() -> UUID? {
        ((try? coreStore.ensureWebClipsCollection(scheduleSync: false)) ?? webClipsCollection)?.id
    }

    public func configureWebClipsOnLaunch() {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        WebClipSpoolQueue.shared.syncOfflineModeFlag(isOffline: isOffline)
        WebClipDarwinNotifier.startListeningInHostApp()
        ingestPendingShareItems(silent: true)
    }

    public func notifyWebClipsOfflineBlocked() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        centerGlassNotice = MobileCenterGlassNotice(
            title: "Offline Mode Is On",
            message: "Turn off Offline Mode in Settings → Privacy & Security to open Web Clips.",
            symbolName: "wifi.slash"
        )
    }

    public func openWebClipsOnPad() {
        guard let wc = (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) ?? webClipsCollection else {
            return
        }
        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            ingestPendingWebClipsIfOnline(silent: true)
        }
        selectedTab = 0
        selectedCollectionID = wc.id
        selectedDocumentID = documents(in: wc.id).first?.id
    }

    public func openWebClipsOnPhone() {
        guard let wc = (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) ?? webClipsCollection else {
            return
        }
        if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            ingestPendingWebClipsIfOnline(silent: true)
        }
        if selectedTab != CurioMobileTab.collections {
            selectedTab = CurioMobileTab.home
        }
        selectedCollectionID = wc.id
        collectionsNavPath = [.collection(wc.id)]
    }

    public func ingestPendingShareItems(silent: Bool) {
        coreStore.syncShareTargetCatalogToSpool()
        var didImportSharedItems = false

        do {
            let noteOutcomes = try coreStore.drainPendingShareNoteSpool()
            if !noteOutcomes.isEmpty {
                didImportSharedItems = true
                if !silent, let last = noteOutcomes.last {
                    if noteOutcomes.count == 1 {
                        if last.appendedToExistingNote {
                            let noteTitle = coreStore.readNotePayload(for: last.note).title
                            showToast("Added to “\(noteTitle)”")
                        } else {
                            showToast("Saved to “\(last.container.name)”")
                        }
                    } else {
                        showToast("Saved \(noteOutcomes.count) shared notes")
                    }
                }
            }
        } catch let nsError as NSError where nsError.code == 402 {
            // Free-tier cap notifications are surfaced via `blockedFreeTierShareSpoolCount` banner + paywall.
        } catch {
            if !silent { showToast(error.localizedDescription) }
        }

        do {
            let docOutcomes = try coreStore.drainPendingShareDocumentSpool()
            if !docOutcomes.isEmpty {
                didImportSharedItems = true
                if !silent, let last = docOutcomes.last {
                    showToast(
                        docOutcomes.count == 1
                            ? "Saved to “\(last.collection.name)”"
                            : "Saved \(docOutcomes.count) shared items"
                    )
                }
            }
        } catch let nsError as NSError where nsError.code == 402 {
            // Handled via `blockedFreeTierShareSpoolCount` banner + paywall.
        } catch {
            if !silent { showToast(error.localizedDescription) }
        }

        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        do {
            let csvCols = try coreStore.drainPendingShareCSVSpool(freeTierCapPerCollection: cap)
            if let latestCol = csvCols.last {
                didImportSharedItems = true
                selectedTab = 0
                selectedCollectionID = latestCol.id
                selectedDocumentID = documents(in: latestCol.id).first?.id
                if !silent {
                    showToast("Imported “\(latestCol.name)”")
                }
            }
        } catch {
            if !silent { showToast(error.localizedDescription) }
        }

        if didImportSharedItems {
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
        }

        ingestPendingWebClipsIfOnline(silent: silent)
        if coreStore.blockedFreeTierShareSpoolCount > 0 {
            privacyRefreshRevision &+= 1
        }
    }

    public func ingestPendingWebClipsIfOnline(silent: Bool) {
        guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
        let imported: [DocumentRecord]
        do {
            imported = try coreStore.drainPendingWebClipSpool()
        } catch let nsError as NSError where nsError.code == 402 {
            privacyRefreshRevision &+= 1
            return
        } catch {
            if !silent { showToast(error.localizedDescription) }
            return
        }
        guard !imported.isEmpty else { return }
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh()
        if !silent {
            showToast(imported.count == 1 ? "Added 1 Web Clip" : "Added \(imported.count) Web Clips")
        }
    }

    public func handleOfflineModeDidChange() {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        WebClipSpoolQueue.shared.syncOfflineModeFlag(isOffline: isOffline)
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh(delayNanoseconds: 50_000_000)

        if !isOffline {
            _ = try? coreStore.ensureWebClipsCollection(scheduleSync: false)
            ingestPendingWebClipsIfOnline(silent: false)
            coreStore.scheduleBackgroundRemoteImageHydrationIfOnline(in: nil)
            scheduleAutomaticSyncIfEnabled()
        }
    }

    public func promptOrHydrateImportedImagesIfNeeded(in collectionID: UUID) {
        _ = coreStore.ingestPendingInlineDataImages(in: collectionID, scheduleSync: false)
        let pending = coreStore.pendingRemoteImageCount(in: collectionID, includePreviouslyFailed: false)
        guard pending > 0 else { return }
        let colName = collections.first(where: { $0.id == collectionID })?.name ?? "Collection"

        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            pendingConfirmationPrompt = CurioDestructiveImpact.importedRemoteImagesOfflinePrompt(
                pendingCount: pending,
                collectionName: colName
            ) { [weak self] in
                guard let self else { return }
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let count = await self.coreStore.hydratePendingRemoteImages(in: collectionID, forceRetryFailed: true)
                    if count > 0 {
                        self.showToast("Downloaded \(count) \(count == 1 ? "image" : "images")")
                    }
                }
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self else { return }
                let count = await self.coreStore.hydratePendingRemoteImages(in: collectionID, forceRetryFailed: false)
                if count > 1 {
                    self.showToast("Downloaded \(count) images")
                }
            }
        }
    }

    public func requestLoadSingleRemoteImage(docID: UUID, fieldID: UUID, groupSlotIndex: Int? = nil) {
        guard let doc = documentsByID[docID] else { return }
        let colName = collections.first(where: { $0.id == doc.collectionID })?.name ?? "Collection"
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            let pendingInCol = max(1, coreStore.pendingRemoteImageCount(in: doc.collectionID, includePreviouslyFailed: true))
            pendingConfirmationPrompt = CurioDestructiveImpact.importedRemoteImagesOfflinePrompt(
                pendingCount: pendingInCol,
                collectionName: colName
            ) { [weak self] in
                guard let self else { return }
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let count = await self.coreStore.hydratePendingRemoteImages(in: doc.collectionID, forceRetryFailed: true)
                    if count > 0 {
                        self.showToast("Downloaded \(count) \(count == 1 ? "image" : "images")")
                    }
                }
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self else { return }
                let ok = await self.coreStore.retryRemoteImageDownload(
                    docID: docID,
                    fieldID: fieldID,
                    groupSlotIndex: groupSlotIndex
                )
                if !ok {
                    self.showToast("Unable to load remote image")
                }
            }
        }
    }
}

struct MobilePendingRemoteImageCardView: View {
    @Bindable var store: MobileWorkspaceStore
    let docID: UUID
    let collectionID: UUID
    let fieldID: UUID
    let rawSource: String
    let remoteURL: URL
    var accentHex: String = "#007AFF"
    var compact: Bool = false
    var onSearchReplacement: (() -> Void)? = nil

    var body: some View {
        let _ = store.privacyRefreshRevision
        CurioPendingRemoteImageStatusCard(
            remoteURL: remoteURL,
            isHydrating: store.coreStore.isHydratingRemoteImages(in: collectionID),
            isOfflineMode: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
            failureMessage: store.coreStore.remoteImageFailureMessage(for: rawSource),
            accentHex: accentHex,
            compact: compact,
            onLoadOrRetry: {
                store.requestLoadSingleRemoteImage(docID: docID, fieldID: fieldID)
            },
            onSearchReplacement: onSearchReplacement
        )
    }
}

// MARK: - iPad Sidebar Section (`Pinned` → `Web Clips` → `Collections`)

struct PadSidebarWebClipsSectionView: View {
    @Bindable var store: MobileWorkspaceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    var body: some View {
        let _ = store.privacyRefreshRevision
        if store.shouldShowWebClipsSectionOnPad {
            let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
            let wc = store.webClipsCollection
            let isSelected = !store.showingPadWorkspaceHome
                && store.selectedTab == 0
                && wc != nil
                && store.selectedCollectionID == wc?.id
            let count = store.savedWebClipsCount

            Section {
            Button {
                CurioMobileAppleMotion.performSelection(reduceMotion: reduceMotion) {
                    store.showingPadWorkspaceHome = false
                    store.openWebClipsOnPad()
                }
            } label: {
                HStack(spacing: 11) {
                    CurioMobileBadgeIcon(
                        systemName: "globe",
                        colorHex: "#007AFF",
                        size: 26
                    )
                    Text("Web Clips")
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if isOffline {
                        Image(systemName: "wifi.slash")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    if count > 0 {
                        Text("\(count)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    CurioAppleDisclosureChevron(isSelected: isSelected)
                }
                .padding(.leading, 6)
                .padding(.trailing, 4)
                .padding(.vertical, 3.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioMobileInteractiveRowButtonStyle(cornerRadius: 11, showsHoverFill: !isSelected))
            .accessibilityIdentifier("Web Clips")
            .accessibilityLabel(isOffline ? "Web Clips, \(count) saved, Offline Mode enabled" : "Web Clips")
            .listRowBackground(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
                    .padding(.vertical, 1)
            )
            } header: {
                CurioMobileSectionHeader("Web Clips")
                    .padding(.leading, 6)
            }
            .textCase(nil)
        }
    }
}

// MARK: - iPhone Collections Top Pinned Card (`Web Clips` Above `Collections`)

struct PhonePinnedWebClipsSectionView: View {
    @Bindable var store: MobileWorkspaceStore

    @ViewBuilder
    var body: some View {
        let _ = store.privacyRefreshRevision
        if store.shouldShowWebClipsSectionOnPhone {
            let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
            let count = store.savedWebClipsCount

            Section {
            Button {
                store.openWebClipsOnPhone()
            } label: {
                HStack(spacing: 11) {
                    CurioMobileBadgeIcon(
                        systemName: "globe",
                        colorHex: "#007AFF",
                        size: 28
                    )

                    Text("Web Clips")
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    if isOffline {
                        Image(systemName: "wifi.slash")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(count)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    CurioAppleDisclosureChevron()
                }
                .padding(.leading, 2)
                .padding(.vertical, 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(CurioMobileInteractiveRowButtonStyle())
            .listRowInsets(EdgeInsets(top: 7, leading: 14, bottom: 7, trailing: 14))
            .accessibilityIdentifier("Web Clips")
            .accessibilityLabel(isOffline ? "Web Clips, \(count) saved, Offline Mode enabled" : "Web Clips")
            } header: {
                CurioMobileSectionHeader("Web Clips")
            }
            .textCase(nil)
        }
    }
}

// MARK: - Centered iOS Liquid Glass Modal HUD Notice (Auto-Dismisses or Tap OK)

public struct MobileCenterGlassNotice: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let message: String
    public let symbolName: String

    public init(
        id: UUID = UUID(),
        title: String,
        message: String,
        symbolName: String = "wifi.slash"
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.symbolName = symbolName
    }
}

public struct MobileCenterLiquidGlassNoticeOverlay: View {
    public let notice: MobileCenterGlassNotice
    public let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(notice: MobileCenterGlassNotice, onDismiss: @escaping () -> Void) {
        self.notice = notice
        self.onDismiss = onDismiss
    }

    public var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.24 : 0.10)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            cardBody
                .padding(.horizontal, 36)
                .frame(maxWidth: 340)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: notice.id) {
            do {
                try await Task.sleep(for: .seconds(3.8))
                guard !Task.isCancelled else { return }
                onDismiss()
            } catch {
                // Task cancelled; keep notice state intact unless explicitly dismissed.
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    @ViewBuilder
    private var cardBody: some View {
        let content = VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                    .frame(width: 48, height: 48)
                Image(systemName: notice.symbolName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.top, 2)

            VStack(spacing: 6) {
                Text(notice.title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text(notice.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onDismiss()
            } label: {
                Text("OK")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08),
                        in: Capsule()
                    )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 22)

        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        if reduceTransparency {
            content
                .background(Color(.secondarySystemGroupedBackground), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.18), radius: 22, y: 10)
        } else if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: shape)
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.32 : 0.14), radius: 24, y: 10)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        Color.white.opacity(colorScheme == .dark ? 0.18 : 0.55),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.30 : 0.14), radius: 24, y: 10)
        }
    }
}

// MARK: - Shared Apple Files–Style Collection Toolbar Modifier

struct MobileCollectionToolbarModifier<MenuItems: View>: ViewModifier {
    let accessible: Bool
    let isSplitViewContentColumn: Bool
    let activeMode: MobileWorkspaceInlineMode
    let collection: CollectionSchema
    let onNewDocument: () -> Void
    let onShareCollection: () -> Void
    let onReturnFromExplore: () -> Void
    let onToggleBrowsingMode: () -> Void
    var onSelectInlineMode: ((MobileWorkspaceInlineMode) -> Void)? = nil
    var onOpenCharts: (() -> Void)? = nil
    var onOpenFields: (() -> Void)? = nil
    @ViewBuilder let optionsMenuContent: () -> MenuItems

    @ViewBuilder
    private var viewSwitcherControl: some View {
        if collection.containerKind == .collection, let onSelectInlineMode {
            Menu {
                ForEach([MobileWorkspaceInlineMode.list, .gallery, .table, .kanban], id: \.self) { mode in
                    Button {
                        CurioTipKitCoordinator.markViewSwitcherUsed()
                        onSelectInlineMode(mode)
                    } label: {
                        Label(mode.displayName, systemImage: activeMode == mode ? "checkmark" : mode.symbolName)
                    }
                }
            } label: {
                CurioAppleToolbarIcon(activeMode.symbolName)
            }
            .accessibilityLabel("View as (\(activeMode.displayName))")
        } else {
            let isExploring = (activeMode == .table || activeMode == .kanban)
            Button(action: isExploring ? onReturnFromExplore : onToggleBrowsingMode) {
                CurioAppleToolbarIcon(
                    isExploring
                        ? collection.browsingMode.symbolName
                        : collection.browsingMode.opposite.symbolName
                )
            }
            .accessibilityLabel(
                isExploring
                    ? "Return to \(collection.browsingMode.displayName)"
                    : "View as \(collection.browsingMode.opposite.displayName)"
            )
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        let isStandardCol = (collection.containerKind == .collection)
        if !accessible {
            content
        } else if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if collection.containerKind.isNoteContainer {
                            CurioTipKitCoordinator.markNoteLinkUsed()
                        } else {
                            CurioTipKitCoordinator.markAddItemUsed()
                        }
                        onNewDocument()
                    } label: {
                        CurioAppleToolbarIcon(
                            collection.containerKind.isNoteContainer ? "square.and.pencil" : "doc.badge.plus"
                        )
                    }
                    .keyboardShortcut("n", modifiers: [.command])
                    .accessibilityLabel(collection.containerKind.isNoteContainer ? "New Note" : "New Item")
                }

                ToolbarSpacer(.fixed, placement: .topBarTrailing)

                ToolbarItemGroup(placement: .topBarTrailing) {
                    viewSwitcherControl

                    if isStandardCol, let onOpenCharts {
                        Button(action: onOpenCharts) {
                            CurioAppleToolbarIcon("chart.bar.xaxis")
                        }
                        .accessibilityLabel("Charts")
                    }

                    if isStandardCol, let onOpenFields {
                        Button(action: onOpenFields) {
                            CurioAppleToolbarIcon("slider.horizontal.3")
                        }
                        .accessibilityLabel("Fields")
                    } else if !isSplitViewContentColumn {
                        Button(action: onShareCollection) {
                            CurioAppleToolbarIcon("square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")
                    }

                    Menu {
                        optionsMenuContent()
                    } label: {
                        CurioAppleToolbarIcon("ellipsis")
                    }
                    .accessibilityLabel("Collection Options")
                }
            }
        } else {
            content.toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onNewDocument) {
                        CurioAppleToolbarIcon(
                            collection.containerKind.isNoteContainer ? "square.and.pencil" : "doc.badge.plus"
                        )
                    }
                    .keyboardShortcut("n", modifiers: [.command])
                    .accessibilityLabel(collection.containerKind.isNoteContainer ? "New Note" : "New Document")

                    viewSwitcherControl

                    if isStandardCol, let onOpenCharts {
                        Button(action: onOpenCharts) {
                            CurioAppleToolbarIcon("chart.bar.xaxis")
                        }
                        .accessibilityLabel("Charts")
                    }

                    if isStandardCol, let onOpenFields {
                        Button(action: onOpenFields) {
                            CurioAppleToolbarIcon("slider.horizontal.3")
                        }
                        .accessibilityLabel("Fields")
                    }

                    Menu {
                        optionsMenuContent()
                    } label: {
                        CurioAppleToolbarIcon("ellipsis")
                    }
                    .accessibilityLabel("Collection Options")
                }
            }
        }
    }
}
