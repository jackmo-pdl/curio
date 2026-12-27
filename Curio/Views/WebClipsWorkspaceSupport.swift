import AppKit
import CurioCore
import SwiftUI

// MARK: - WorkspaceStore Web Clips Integration

extension WorkspaceStore {
    public var webClipsCollection: CollectionSchema? {
        coreStore.webClipsCollection
    }

    public var isWebClipsAvailableOnline: Bool {
        !CurioPrivacyPolicy.shared.isOfflineModeEnabled
    }

    public func configureWebClipsOnLaunch() {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        WebClipSpoolQueue.shared.syncOfflineModeFlag(isOffline: isOffline)
        coreStore.syncShareTargetCatalogToSpool()
        WebClipDarwinNotifier.startListeningInHostApp()
        ingestPendingShareItems(silent: true)
    }

    public func openWebClipsSection() {
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            alertBannerMessage = WebClipCollectionSpec.offlineModeReminderMessage
            return
        }
        guard let wc = (try? coreStore.ensureWebClipsCollection(scheduleSync: false)) ?? webClipsCollection else {
            return
        }
        ingestPendingWebClipsIfOnline(silent: true)
        selectCollection(wc.id)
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
                            alertBannerMessage = "Added to “\(noteTitle)”."
                        } else {
                            alertBannerMessage = "Saved note to “\(last.container.name)”."
                        }
                    } else {
                        alertBannerMessage = "Saved \(noteOutcomes.count) shared notes."
                    }
                }
            }
        } catch let nsError as NSError where nsError.code == 402 {
            // Free-tier cap notifications are surfaced via `blockedFreeTierShareSpoolCount` banner + paywall.
        } catch {
            if !silent { alertBannerMessage = error.localizedDescription }
        }

        do {
            let docOutcomes = try coreStore.drainPendingShareDocumentSpool()
            if !docOutcomes.isEmpty {
                didImportSharedItems = true
                if !silent, let last = docOutcomes.last {
                    alertBannerMessage = docOutcomes.count == 1
                        ? "Saved shared item to “\(last.collection.name)”."
                        : "Saved \(docOutcomes.count) shared items."
                }
            }
        } catch let nsError as NSError where nsError.code == 402 {
            // Handled via `blockedFreeTierShareSpoolCount` banner + paywall.
        } catch {
            if !silent { alertBannerMessage = error.localizedDescription }
        }

        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        do {
            let csvCols = try coreStore.drainPendingShareCSVSpool(freeTierCapPerCollection: cap)
            if let latestCol = csvCols.last {
                didImportSharedItems = true
                selectCollection(latestCol.id)
                if !silent {
                    alertBannerMessage = "Imported spreadsheet “\(latestCol.name)”."
                }
            }
        } catch {
            if !silent { alertBannerMessage = error.localizedDescription }
        }

        if didImportSharedItems {
            invalidateCachedSidebarDocumentSnapshots()
            scheduleWidgetSnapshotRefresh()
        }

        ingestPendingWebClipsIfOnline(silent: silent)
        if coreStore.blockedFreeTierShareSpoolCount > 0 {
            privacyRefreshRevision &+= 1
        }
    }

    public func ingestPendingWebClipsIfOnline(silent: Bool) {
        guard !CurioPrivacyPolicy.shared.isOfflineModeEnabled else { return }
        do {
            let imported = try coreStore.drainPendingWebClipSpool()
            guard !imported.isEmpty else { return }
            invalidateCachedSidebarDocumentSnapshots()
            scheduleWidgetSnapshotRefresh()
            if !silent {
                alertBannerMessage = imported.count == 1
                    ? "Added 1 Web Clip."
                    : "Added \(imported.count) Web Clips."
            }
        } catch let nsError as NSError where nsError.code == 402 {
            privacyRefreshRevision &+= 1
        } catch {
            if !silent { alertBannerMessage = error.localizedDescription }
        }
    }

    public func handleOfflineModeDidChange() {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        WebClipSpoolQueue.shared.syncOfflineModeFlag(isOffline: isOffline)
        invalidateCachedSidebarDocumentSnapshots()
        privacyRefreshRevision &+= 1
        scheduleWidgetSnapshotRefresh(delayNanoseconds: 50_000_000)

        if isOffline {
            if let active = activeCollection, active.containerKind == .webClips {
                if let fallback = rootCollections.first {
                    selectCollection(fallback.id, recordHistory: false)
                } else {
                    selectedCollectionID = nil
                    closeActiveDocument()
                }
            }
            if let wcID = webClipsCollection?.id {
                let filteredSelection = selectedDocumentIDs.filter { documentsByID[$0]?.collectionID != wcID }
                if filteredSelection.count != selectedDocumentIDs.count {
                    selectedDocumentIDs = filteredSelection
                    if filteredSelection.isEmpty {
                        isInspectorVisible = false
                    }
                }
            }
        } else {
            _ = try? coreStore.ensureWebClipsCollection(scheduleSync: false)
            ingestPendingWebClipsIfOnline(silent: false)
            coreStore.scheduleBackgroundRemoteImageHydrationIfOnline(in: nil)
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
                        self.alertBannerMessage = "Downloaded \(count) \(count == 1 ? "image" : "images") into “\(colName)”."
                    }
                }
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self else { return }
                let count = await self.coreStore.hydratePendingRemoteImages(in: collectionID, forceRetryFailed: false)
                if count > 1 {
                    self.alertBannerMessage = "Downloaded \(count) images into “\(colName)”."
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
                        self.alertBannerMessage = "Downloaded \(count) \(count == 1 ? "image" : "images") into “\(colName)”."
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
                    self.alertBannerMessage = "Unable to load remote image."
                }
            }
        }
    }
}

// MARK: - MainWorkspaceView Sidebar & Gallery Views for Web Clips

extension MainWorkspaceView {
    var sidebarWebClipsSection: some View {
        let _ = store.privacyRefreshRevision
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let clipCount: Int = {
            guard !isOffline, let wc = store.webClipsCollection else { return 0 }
            return store.totalDocumentCount(in: wc.id)
        }()

        return VStack(alignment: .leading, spacing: 2) {
            sidebarSectionTitleRow("Web Clips")
            sidebarWebClipsRow(isOffline: isOffline, count: clipCount)
        }
    }

    func sidebarWebClipsRow(isOffline: Bool, count: Int) -> some View {
        let wcID = store.webClipsCollection?.id
        let isSelected = !isOffline
            && !store.showingFavoritesOnly
            && wcID != nil
            && store.selectedCollectionID == wcID
        let isKeyWindow = showsActiveSidebarSelection
        let isSelectedAndKey = isSelected && isKeyWindow

        let activeFg: Color = isSelectedAndKey ? .white : .primary

        return Button {
            CurioFocusHelper.resignActiveTextInput()
            CurioMotion.performPageTransition(reduceMotion: reduceMotion) {
                store.openWebClipsSection()
            }
        } label: {
            HStack(spacing: 8) {
                sidebarLeadingGlyph(
                    symbol: "globe",
                    accent: isOffline ? .secondary : Color(hex: "#007AFF"),
                    isSelectedAndKey: isSelectedAndKey,
                    isContainerRow: true
                )

                Text("Web Clips")
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(activeFg)
                    .curioSmoothFadeTruncation(fadeLength: 22)

                Spacer(minLength: 4)

                if isOffline {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                } else if store.sidebarSettings.showItemCounts {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .regular))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(isSelectedAndKey ? .white.opacity(0.9) : .secondary)
                }
            }
            .padding(.leading, 13)
            .padding(.trailing, 12)
            .padding(.vertical, 7.5)
            .opacity(isOffline ? 0.45 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .curioSidebarRowStyle(isSelected: isSelected, isWindowActive: isKeyWindow, cornerRadius: 9)
        .help(isOffline ? WebClipCollectionSpec.offlineModeReminderMessage : "Open Web Clips gallery")
        .accessibilityIdentifier("curio.sidebar.webClips")
        .accessibilityLabel(
            isOffline
                ? "Web Clips, unavailable while Offline Mode is enabled"
                : "Web Clips, \(count) \(count == 1 ? "clip" : "clips")"
        )
    }

    func webClipsEmptyGalleryState(for col: CollectionSchema) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "globe")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.tertiary)
            Text("No Web Clips Yet")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            Text("Share any webpage or selected text from Safari using the Share menu to save clips here.")
                .font(.system(size: 12.5))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button("New Clip") {
                store.beginNewDocumentSheet(in: col.id)
            }
            .curioGlassButton(prominent: true)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }
}
