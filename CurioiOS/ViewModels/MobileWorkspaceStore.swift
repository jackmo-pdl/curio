import AppIntents
import CryptoKit
import CurioCore
import Foundation
import LocalAuthentication
import Observation
import SwiftUI
import UIKit

public enum MobileNavigationRoute: Hashable {
    case collection(UUID)
    case document(UUID)
    case allPinned
}

@MainActor
@Observable
public final class MobileWorkspaceStore: CurioPlatformHostDelegate, CurioShortcutsHostStore {
    public static let shared: MobileWorkspaceStore = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-FASTLANE_SNAPSHOT"),
           let snapshotStore = try? makeSnapshotShowcaseStore() {
            return snapshotStore
        }
        #endif
        return makeRecoverable()
    }()

    public static func makeRecoverable(
        storageRootURL: URL? = nil,
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        proStore: CurioProStore? = nil
    ) -> MobileWorkspaceStore {
        do {
            return try MobileWorkspaceStore(storageRootURL: storageRootURL, secretStore: secretStore, proStore: proStore)
        } catch let primaryError {
            ZeroTelemetryDiagnostics.shared.record(
                severity: .error,
                subsystem: "MobileWorkspaceStore",
                code: "SAFE_MODE_BOOT",
                summary: primaryError.localizedDescription
            )
            let candidates = [
                FileManager.default.temporaryDirectory.appendingPathComponent("CurioiOSRecovery-\(UUID().uuidString)", isDirectory: true),
                URL(fileURLWithPath: "/tmp/CurioiOSEmergency-\(UUID().uuidString)", isDirectory: true)
            ]
            for dir in candidates {
                if let recovered = try? MobileWorkspaceStore(
                    storageRootURL: dir,
                    secretStore: InMemorySecretStore(),
                    proStore: proStore
                ) {
                    recovered.initializationErrorMessage = primaryError.localizedDescription
                    recovered.showToast("Safe-mode workspace opened: \(primaryError.localizedDescription)")
                    return recovered
                }
            }
            preconditionFailure("Unable to initialize fallback safe-mode workspace: \(primaryError.localizedDescription)")
        }
    }

    #if DEBUG
    private static func makeSnapshotShowcaseStore() throws -> MobileWorkspaceStore {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("curio-fastlane-snapshot-\(UUID().uuidString)", isDirectory: true)
        let memSecrets = InMemorySecretStore()
        let proUnlocked = CurioProStore(
            channel: .appStore,
            secretStore: memSecrets,
            testingOverrideUnlocked: true
        )

        CurioPrivacyPolicy.shared.isOfflineModeEnabled = true
        CurioPrivacyPolicy.shared.stripImageMetadataOnImport = true
        CurioPrivacyPolicy.shared.blurWhenInactive = true
        CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = 300

        let store = try MobileWorkspaceStore(
            storageRootURL: tempRoot,
            secretStore: memSecrets,
            proStore: proUnlocked
        )

        let macSecrets = InMemorySecretStore()
        let macVault = CurioVaultKeyManager(store: macSecrets)
        let macKeyring = try CurioSyncKeyring(
            secretStore: macSecrets,
            defaultDeviceName: "Studio MacBook Pro",
            platform: "macOS"
        )
        let (sessionDesc, _) = try macKeyring.createPairingSession(localHost: "192.168.1.24", localPort: 51820)
        let joinReq = try store.syncKeyring.buildJoinRequest(from: sessionDesc)
        let grant = try macKeyring.approveJoinRequest(joinReq, vaultKeyManager: macVault)
        try store.syncKeyring.acceptEpochGrant(grant, from: sessionDesc, vaultKeyManager: store.vaultKeyManager)
        store.lastSyncSummary = "Synced just now"

        _ = try store.installExampleCollections(overwriteExisting: true)

        for lockedName in ["Home & Recipes", "Logins & API Keys"] {
            if var vaultCol = store.collections.first(where: { $0.name == lockedName }) {
                vaultCol.isLocked = true
                store.updateCollection(vaultCol)
                store.lockCollectionSession(vaultCol.id)
            }
        }

        if let showcaseCol = store.collections.first(where: { $0.name == "Vinyl & Design Objects" })
            ?? store.rootCollections.first {
            store.selectedCollectionID = showcaseCol.id
            store.selectedDocumentID = store.documents(in: showcaseCol.id).first?.id
        }

        if let previewState = ProcessInfo.processInfo.environment["CURIO_PREVIEW_STATE"] {
            let placesCol = store.collections.first(where: { $0.name == "Places to Try" })
                ?? store.collections.first(where: { $0.name == "Wishlist & Gift Ideas" })
            let placesDocs = placesCol.map { store.documents(in: $0.id) } ?? []
            let featuredSpot = placesDocs.first(where: {
                $0.primaryTitle(fields: store.fields(for: $0.collectionID)).localizedCaseInsensitiveContains("Ceres")
            }) ?? placesDocs.first
            switch previewState {
            case "offline_notice":
                store.notifyWebClipsOfflineBlocked()
            case "places_gallery", "personal_library":
                if let placesCol {
                    store.selectedCollectionID = placesCol.id
                    store.setInlineMode(.gallery, for: placesCol.id)
                    store.collectionsNavPath = [.collection(placesCol.id)]
                }
            case "places_board", "personal_board":
                if let placesCol {
                    store.selectedCollectionID = placesCol.id
                    store.collectionsNavPath = [.collection(placesCol.id)]
                    store.setInlineMode(.kanban, for: placesCol.id)
                }
            case "featured_place", "invisible_cities":
                if let placesCol, let featuredSpot {
                    store.selectedCollectionID = placesCol.id
                    store.selectedDocumentID = featuredSpot.id
                    store.collectionsNavPath = [.document(featuredSpot.id)]
                }
            default:
                break
            }
        }

        return store
    }
    #endif

    // MARK: - Unified Core Session Store & Services
    public let coreStore: CurioVaultSessionStore
    public let proStore: CurioProStore
    public let localPeerSync: LocalPeerSyncService
    public let blindMailboxRelay = BlindMailboxSyncRelay()
    public let iCloudRelay = ZeroKnowledgeiCloudRelay.shared
    public var initializationErrorMessage: String?

    public var storageRootURL: URL { coreStore.storageRootURL }
    public var database: CurioDatabase { coreStore.database }
    public var mediaVault: MediaVault { coreStore.mediaVault }
    public var cipher: SecretFieldCipher { coreStore.cipher }
    public var vaultKeyManager: CurioVaultKeyManager { coreStore.vaultKeyManager }
    public var catalogService: CatalogService { coreStore.catalogService }
    public var syncKeyring: CurioSyncKeyring { coreStore.syncKeyring }
    public var syncCoordinator: CurioSyncCoordinator { coreStore.syncCoordinator }

    public var collections: [CollectionSchema] { coreStore.collections }
    public var collectionsByID: [UUID: CollectionSchema] { coreStore.collectionsByID }
    public var picklists: [PicklistDefinition] { coreStore.picklists }
    public var fieldsByCollection: [UUID: [FieldDefinition]] { coreStore.fieldsByCollection }
    public var savedViews: [SavedViewDefinition] { coreStore.savedViews }
    public var documentsByID: [UUID: DocumentRecord] { coreStore.documentsByID }
    public var orderedDocumentIDs: [UUID] { coreStore.orderedDocumentIDs }
    public var inverseLinksIndex: [FormulaEvaluationContext.InverseLinkKey: [UUID]] { coreStore.inverseLinksIndex }
    public var unlockedCollectionIDs: Set<UUID> {
        get { coreStore.unlockedCollectionIDs }
        set { coreStore.unlockedCollectionIDs = newValue }
    }
    public var undoDeletedStack: [[DocumentRecord]] {
        get { coreStore.undoDeletedStack }
        set { coreStore.undoDeletedStack = newValue }
    }
    public var formulaContext: FormulaEvaluationContext { coreStore.formulaContext }

    // MARK: - Navigation & Session State
    @ObservationIgnored private let persistPreferencesToUserDefaults: Bool
    public static let pinnedLayoutDefaultsKey = "curio.mobile.pinned.layoutMode.v1"
    public static let pinnedCardStyleDefaultsKey = "curio.mobile.pinned.cardStyle.v1"
    public var showingPadWorkspaceHome: Bool = false
    public var selectedTab: Int = 0 {
        didSet {
            if selectedTab != 0 {
                showingPadWorkspaceHome = false
            }
        }
    }
    public var isCompactHorizontalLayout: Bool = UIDevice.current.userInterfaceIdiom != .pad
    public var pinnedLayoutMode: PinnedLayoutMode = .list {
        didSet {
            if persistPreferencesToUserDefaults {
                UserDefaults.standard.set(pinnedLayoutMode.rawValue, forKey: Self.pinnedLayoutDefaultsKey)
            }
        }
    }
    public var pinnedCardStyle: GalleryCardStyle = .framed {
        didSet {
            if persistPreferencesToUserDefaults {
                UserDefaults.standard.set(pinnedCardStyle.rawValue, forKey: Self.pinnedCardStyleDefaultsKey)
            }
        }
    }
    public var selectedCollectionID: UUID?
    public var selectedDocumentID: UUID?
    public var inlineEditingDocumentID: UUID?
    public var homeNavPath: [MobileNavigationRoute] = []
    public var collectionsTabNavPath: [MobileNavigationRoute] = []
    public var notesTabNavPath: [MobileNavigationRoute] = []
    public var collectionsNavPath: [MobileNavigationRoute] {
        get {
            if isCompactHorizontalLayout {
                switch selectedTab {
                case CurioMobileTab.collections:
                    return collectionsTabNavPath
                case CurioMobileTab.notes:
                    return notesTabNavPath
                default:
                    return homeNavPath
                }
            }
            return homeNavPath
        }
        set {
            if isCompactHorizontalLayout {
                switch selectedTab {
                case CurioMobileTab.collections:
                    collectionsTabNavPath = newValue
                case CurioMobileTab.notes:
                    notesTabNavPath = newValue
                default:
                    homeNavPath = newValue
                }
            } else {
                homeNavPath = newValue
            }
        }
    }
    public var inlineModeByCollectionID: [UUID: MobileWorkspaceInlineMode] = [:]
    public var pendingExplorerLayout: ViewLayoutMode?
    public var pendingOpenChartsCollectionID: UUID?
    public var pendingOpenMapCollectionID: UUID?
    public var pendingGlobalSearchQuery: String?
    public var activeSavedViewByCollectionID: [UUID: UUID] = [:]
    public var activeIndexFilterByCollectionID: [UUID: MobileActiveIndexFilter] = [:]
    public var activePinnedOnlyCollectionIDs: Set<UUID> = []
    public var pendingOfflineRotations: [EpochRotationEnvelope] = []
    public var isSceneActive: Bool = true
    @ObservationIgnored private var isCompletingWorkspaceInit: Bool = true
    public var isAppLocked: Bool = false {
        didSet {
            coreStore.isAppLocked = isAppLocked
            if isAppLocked {
                dismissTransientSheetsForAppLock()
            } else if oldValue {
                lastAppUnlockTimestamp = Date().timeIntervalSince1970
            }
            if !isCompletingWorkspaceInit && isAppLocked != oldValue {
                if isDefaultAppStorageRoot && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                    WebClipSpoolQueue.shared.syncAppLockFlag(
                        isAppLockEnabled: isAppLocked || CurioPrivacyPolicy.shared.isAppLockEnabled
                    )
                }
                refreshWidgetSnapshotNow()
            }
        }
    }
    public var isAppUnlockInProgress: Bool = false
    public var appLockStatusMessage: String?
    @ObservationIgnored public internal(set) var pendingDeferredIncomingURLs: [URL] = []
    public var pendingDeferredIncomingURL: URL? {
        pendingDeferredIncomingURLs.last
    }
    /// Isolated `@Observable` transient feedback & sync state so toasts and sync ticks never invalidate `CurioiOSRootView.body`.
    public let transientFeedback = MobileTransientFeedbackState()
    public var toastMessage: String? {
        get { transientFeedback.toastMessage }
        set { transientFeedback.toastMessage = newValue }
    }
    public var showUndoDeleteToast: Bool {
        get { transientFeedback.showUndoDeleteToast }
        set { transientFeedback.showUndoDeleteToast = newValue }
    }
    public var centerGlassNotice: MobileCenterGlassNotice? {
        get { transientFeedback.centerGlassNotice }
        set { transientFeedback.centerGlassNotice = newValue }
    }
    public var pendingConfirmationPrompt: CurioConfirmationAlertPrompt?
    public var privacyRefreshRevision: Int = 0
    public var syncStatusRevision: Int {
        get { transientFeedback.syncStatusRevision }
        set { transientFeedback.syncStatusRevision = newValue }
    }
    public var lastSyncSummary: String? {
        get { transientFeedback.lastSyncSummary }
        set { transientFeedback.lastSyncSummary = newValue }
    }
    public var lastSyncErrorMessage: String? {
        get { transientFeedback.lastSyncErrorMessage }
        set { transientFeedback.lastSyncErrorMessage = newValue }
    }

    // MARK: - Prompts & Modals
    public var showPassphraseUnlockSheet: Bool = false
    public var pendingUnlockCollectionID: UUID?
    public var pendingFirstTimeDecryptionKey: String?
    public var showOfflineAutoFillConsentSheet: Bool = false
    @ObservationIgnored public var pendingAutoFillContinuation: (() -> Void)?
    public var showProPaywallSheet: Bool = false
    public var showSyncHubSheet: Bool = false
    public var showSettingsSheet: Bool = false
    public var pendingURLDraftDocument: DocumentRecord?
    public var pendingQuickNewDocRequest: MobileQuickNewDocRequest?
    public var showGlobalBarcodeScannerSheet: Bool = false
    public var pendingBarcodeTargetCollectionID: UUID?
    public var barcodeStudioRequest: MobileBarcodeStudioRequest?
    public var isGlobalSearchPresented: Bool = false
    public let tourCoordinator: OnboardingTourCoordinator
    public var isOnboardingTutorialActive: Bool = false
    public var onboardingTutorialStepIndex: Int = 0
    public var tutorialPresentedFieldsCollectionID: UUID?
    public var tutorialPresentedSummaryCollectionID: UUID?
    public var tutorialPresentedChartsCollectionID: UUID?
    public var showMobileNewCollectionSheetFromOnboarding: Bool = false
    public var activeTutorialModalSheetCount: Int = 0
    public var settingsNavigationResetID: Int = 0
    @ObservationIgnored internal var isApplyingTutorialStepTransition: Bool = false
    @ObservationIgnored internal var didEvaluateInitialOnboardingTutorial: Bool = false
    @ObservationIgnored internal var preTutorialInlineModes: [UUID: MobileWorkspaceInlineMode]?
    @ObservationIgnored internal var preTutorialCollectionID: UUID?

    public var isDefaultAppStorageRoot: Bool {
        persistPreferencesToUserDefaults
    }
    @ObservationIgnored private var backgroundAutoLockTask: Task<Void, Never>?
    @ObservationIgnored private var backgroundEnteredAt: TimeInterval?
    @ObservationIgnored private var suppressNextAutoUnlockOnActive: Bool = false
    @ObservationIgnored private var debouncedSyncTask: Task<Void, Never>?
    @ObservationIgnored internal var widgetSnapshotDebounceTask: Task<Void, Never>?
    public private(set) var isSynchronizingInFlight: Bool = false
    public private(set) var passphraseFailureRevision: Int = 0
    @ObservationIgnored private var syncWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var lastAppUnlockTimestamp: TimeInterval = 0
    @ObservationIgnored private var lastVaultUnlockTimestamp: TimeInterval = 0
    @ObservationIgnored private var webClipNotificationTokens: [NSObjectProtocol] = []

    public init(
        storageRootURL: URL? = nil,
        secretStore: SecretStoreProtocol = KeychainSecretStore(),
        proStore: CurioProStore? = nil
    ) throws {
        #if DEBUG
        let isSnapshotRun = ProcessInfo.processInfo.arguments.contains("-FASTLANE_SNAPSHOT")
        #else
        let isSnapshotRun = false
        #endif
        self.persistPreferencesToUserDefaults = (storageRootURL == nil)
        let onboardingDefaults = (storageRootURL == nil)
            ? UserDefaults.standard
            : (UserDefaults(suiteName: "com.curiodb.mobile.onboarding.\(UUID().uuidString)") ?? .standard)
        self.tourCoordinator = OnboardingTourCoordinator(defaults: onboardingDefaults)
        if storageRootURL == nil {
            WebClipSpoolQueue.shared.syncSharedPrivacyState(
                isOffline: CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                isAppLockEnabled: CurioPrivacyPolicy.shared.isAppLockEnabled
            )
            if let rawPinMode = UserDefaults.standard.string(forKey: Self.pinnedLayoutDefaultsKey),
               let decodedMode = PinnedLayoutMode(rawValue: rawPinMode) {
                self.pinnedLayoutMode = decodedMode
            }
            if let rawPinStyle = UserDefaults.standard.string(forKey: Self.pinnedCardStyleDefaultsKey),
               let decodedStyle = GalleryCardStyle(rawValue: rawPinStyle) {
                self.pinnedCardStyle = decodedStyle
            }
        }
        let baseDir: URL
        if let storageRootURL {
            baseDir = storageRootURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent(CurioRuntimeProfile.appSupportDirectoryName, isDirectory: true)
        }

        let resolvedVaultMgr = CurioVaultKeyManager(store: secretStore)
        let resolvedCipher = SecretFieldCipher(store: secretStore, vaultKeyManager: resolvedVaultMgr)
        let resolvedCatalog = CatalogService(cipher: resolvedCipher)
        let deviceLabel = UIDevice.current.name
        let platformLabel = UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS"
        let resolvedKeyring = try CurioSyncKeyring(
            secretStore: secretStore,
            defaultDeviceName: deviceLabel,
            platform: platformLabel
        )
        let sessionStore = try CurioVaultSessionStore(
            storageRootURL: baseDir,
            secretStore: secretStore,
            vaultKeyManager: resolvedVaultMgr,
            cipher: resolvedCipher,
            syncKeyring: resolvedKeyring,
            catalogService: resolvedCatalog,
            sortCollectionsByOrder: true
        )
        self.coreStore = sessionStore
        self.proStore = proStore ?? CurioProStore(channel: .appStore, secretStore: secretStore)
        let resolvedLocalPeer = LocalPeerSyncService(coordinator: sessionStore.syncCoordinator)
        self.localPeerSync = resolvedLocalPeer
        sessionStore.hostDelegate = self

        let isUnderXCTestLaunch = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let didSeedEmptyWorkspace = collections.isEmpty
        if didSeedEmptyWorkspace {
            try seedInitialStarterWorkspace()
        }
        UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
        scheduleColdLaunchHousekeeping(
            shouldCheckLegacyShowcasePhotos: !didSeedEmptyWorkspace,
            isUnderXCTest: isUnderXCTestLaunch
        )
        configureNotesOnLaunch()
        configureWebClipsOnLaunch()

        let appCenter = NotificationCenter.default
        let darwinToken = appCenter.addObserver(
            forName: WebClipDarwinNotifier.localDidReceiveSignalNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.ingestPendingShareItems(silent: false)
            }
        }
        let offlineToken = appCenter.addObserver(
            forName: .curioOfflineModeDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleOfflineModeDidChange()
            }
        }
        let lockVaultsToken = appCenter.addObserver(
            forName: CurioLockVaultsDarwinNotifier.localDidReceiveLockSignal,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if CurioPrivacyPolicy.shared.isAppLockEnabled {
                    self.lockAppNow()
                } else {
                    self.lockAllProtectedCollections()
                }
            }
        }
        webClipNotificationTokens = [darwinToken, offlineToken, lockVaultsToken]

        resolvedLocalPeer.onSyncApplied = { [weak self] in
            Task { @MainActor in
                try? self?.reloadFromDatabase()
                self?.lastSyncErrorMessage = nil
                self?.syncStatusRevision &+= 1
                self?.lastSyncSummary = "Synced over local encrypted channel"
                self?.showToast("Synced with linked device")
                CurioTipKitCoordinator.markSyncServiceUsed()
            }
        }
        if CurioSyncSettings.shared.isLocalPeerSyncEnabled &&
            !isSnapshotRun &&
            resolvedKeyring.hasPersistedIdentityOrPeers &&
            !resolvedKeyring.trustedPeers.isEmpty {
            resolvedLocalPeer.startListening()
        }
        if selectedCollectionID == nil {
            selectedCollectionID = rootCollections.first?.id ?? collections.first?.id
        }
        if let colID = selectedCollectionID, selectedDocumentID == nil {
            selectedDocumentID = documents(in: colID).first?.id
        }
        CurioShortcutsRuntimeRegistry.shared.activeStore = self
        let isUnderXCTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        if storageRootURL == nil && !isSnapshotRun && !isUnderXCTest && CurioPrivacyPolicy.shared.isAppLockEnabled {
            self.isAppLocked = true
            self.coreStore.isAppLocked = true
        }
        isCompletingWorkspaceInit = false
        configureWidgetsAndQuickActionsOnLaunch()
        configureOnboardingTourCoordinator()
    }

    public func close() {
        for tok in webClipNotificationTokens {
            NotificationCenter.default.removeObserver(tok)
        }
        webClipNotificationTokens.removeAll()
        debouncedSyncTask?.cancel()
        widgetSnapshotDebounceTask?.cancel()
        backgroundAutoLockTask?.cancel()
        localPeerSync.stopListening()
        coreStore.close()
    }

    // MARK: - CurioPlatformHostDelegate

    public func vaultSessionDidEncounterError(_ message: String) {
        showToast(message)
    }

    public func vaultSessionDidEvictDecryptedImageCaches() {
        MobileImageMemoryCache.evictAll()
    }

    public func vaultSessionRequestAuthenticateBiometrics(reason: String) async -> Bool {
        await authenticateBiometricsOrPasscode(reason: reason)
    }

    public func vaultSessionCanInsertDocuments(currentCountInCollection: Int, adding: Int) -> Bool {
        proStore.canInsertDocuments(currentCountInCollection: currentCountInCollection, adding: adding)
    }

    public func vaultSessionDidHitFreeTierLimit() {
        guard !isAppLocked else { return }
        showProPaywallSheet = true
    }

    public func vaultSessionScheduleAutomaticSync() {
        scheduleAutomaticSyncIfEnabled()
        scheduleWidgetSnapshotRefresh()
    }

    public func vaultSessionNavigateToCollection(_ collectionID: UUID, openCharts: Bool) {
        openCollectionInUI(collectionID, openCharts: openCharts)
    }

    public func vaultSessionNavigateToDocument(_ documentID: UUID) {
        openDocumentInUI(documentID)
    }

    public func vaultSessionNavigateToSavedView(_ view: SavedViewDefinition, in collectionID: UUID) {
        shortcutsOpenSavedView(id: view.id)
    }

    public func vaultSessionFocusGlobalSearch(collectionID: UUID?, query: String?) {
        if let query, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingGlobalSearchQuery = query
        }
        vaultSessionFocusGlobalSearch(collectionID: collectionID)
    }

    public func vaultSessionPresentURLDraft(collectionID: UUID, draftDocument: DocumentRecord) {
        selectedTab = 0
        selectedCollectionID = collectionID
        collectionsNavPath = [.collection(collectionID)]
        pendingURLDraftDocument = draftDocument
    }

    // MARK: - Reload & Seed

    public func reloadFromDatabase() throws {
        try coreStore.reloadFromDatabase()
        scheduleWidgetSnapshotRefresh()
    }

    private func seedInitialStarterWorkspace() throws {
        let archive = BuiltInTemplates.makeStarterShowcaseWorkspace(mediaVault: mediaVault)
        try coreStore.bulkImportArchive(archive, scheduleSync: false)
    }

    @discardableResult
    public func installExampleCollections(overwriteExisting: Bool = false) throws -> Int {
        let count = try CurioExampleShowcase.install(
            into: database,
            mediaVault: mediaVault,
            secretCipher: cipher,
            overwriteExisting: overwriteExisting
        )
        try reloadFromDatabase()
        scheduleAutomaticSyncIfEnabled()
        return count
    }

    // MARK: - Computed Helpers & Formula Evaluation

    public var rootCollections: [CollectionSchema] {
        collections.filter { $0.containerKind == .collection && $0.parentID == nil }
    }

    public func subcollections(of parentID: UUID) -> [CollectionSchema] {
        collections.filter { $0.containerKind == .collection && $0.parentID == parentID }
    }

    public var activeCollection: CollectionSchema? {
        if let id = selectedCollectionID,
           let match = collections.first(where: { $0.id == id }),
           !(match.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled) {
            return match
        }
        return rootCollections.first ?? collections.first(where: { $0.containerKind == .collection })
    }

    public var unlockedCollections: [CollectionSchema] {
        collections.filter { isCollectionAccessible($0) }
    }

    public func isCollectionAccessible(_ collection: CollectionSchema) -> Bool {
        if collection.containerKind == .webClips && CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            return false
        }
        return coreStore.isCollectionUnlocked(collection)
    }

    public func fields(for collectionID: UUID) -> [FieldDefinition] {
        coreStore.fields(for: collectionID)
    }

    public func documents(in collectionID: UUID) -> [DocumentRecord] {
        guard let col = collections.first(where: { $0.id == collectionID }),
              isCollectionAccessible(col) else { return [] }
        return coreStore.documents(in: collectionID)
    }

    public var pinnedDocuments: [DocumentRecord] {
        let collectionsByID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })
        return coreStore.orderedPinnedDocumentIDs.compactMap { id in
            guard let doc = documentsByID[id],
                  let col = collectionsByID[doc.collectionID],
                  isCollectionAccessible(col) else { return nil }
            return doc
        }
    }

    public func recentDocuments(limit: Int = 10) -> [DocumentRecord] {
        let isOffline = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        let candidates = documentsByID.values.filter { doc in
            guard let col = collections.first(where: { $0.id == doc.collectionID }),
                  isCollectionAccessible(col) else {
                return false
            }
            if col.containerKind == .webClips && isOffline {
                return false
            }
            if col.containerKind.isNoteContainer {
                let payload = coreStore.readNotePayload(for: doc)
                let cleanTitle = payload.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanBody = payload.bodyMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
                if cleanBody.isEmpty && (cleanTitle.isEmpty || cleanTitle == "New Note") {
                    return false
                }
            }
            return true
        }
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return Array(sorted.prefix(max(1, limit)))
    }

    public var databaseSizeBytes: Int64 {
        (try? FileManager.default.attributesOfItem(atPath: database.databaseURL.path)[.size] as? Int64) ?? 0
    }

    public var mediaVaultSizeBytes: Int64 {
        let mediaDir = storageRootURL.appendingPathComponent("MediaVault", isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: mediaDir,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    public func resolvedOptions(for field: FieldDefinition) -> [PicklistOption] {
        coreStore.resolvedOptions(for: field)
    }

    public func incomingReferenceCandidates(for targetCollectionID: UUID) -> [(collection: CollectionSchema, field: FieldDefinition)] {
        coreStore.incomingReferenceCandidates(for: targetCollectionID)
    }

    public func targetFieldsForRelationshipField(_ linkField: FieldDefinition) -> [FieldDefinition] {
        coreStore.targetFieldsForRelationshipField(linkField)
    }

    public func evaluateSummaryEntry(
        _ entry: CollectionSummaryEntry,
        in collection: CollectionSchema,
        documents docs: [DocumentRecord]
    ) -> String {
        coreStore.evaluateSummaryEntry(entry, in: collection, documents: docs)
    }

    public func isFieldConditionallyVisible(_ field: FieldDefinition, on document: DocumentRecord) -> Bool {
        FormulaAndSummaryEngine.isFieldConditionallyVisible(
            field,
            on: document,
            collectionFields: fields(for: document.collectionID),
            context: formulaContext
        )
    }

    public func displayString(for field: FieldDefinition, on document: DocumentRecord) -> String {
        switch field.kind {
        case .secret:
            return (document.values[field.id] ?? .empty).isEmpty ? "" : "••••••••"
        case .group:
            let itemField = field.syntheticGroupItemField()
            let items = field.normalizedGroupItems(from: document.values[field.id]).filter { !$0.isEmpty }
            guard !items.isEmpty else { return "" }
            switch itemField.kind {
            case .secret:
                return "••••••••"
            case .image:
                return "\(items.count) \(items.count == 1 ? "photo" : "photos")"
            case .attachment:
                return "\(items.count) \(items.count == 1 ? "file" : "files")"
            default:
                return coreStore.displayString(for: field, on: document)
            }
        default:
            return coreStore.displayString(for: field, on: document)
        }
    }

    public func compareDocuments(_ lhs: DocumentRecord, _ rhs: DocumentRecord, by field: FieldDefinition) -> ComparisonResult {
        coreStore.compareDocuments(lhs, rhs, by: field)
    }

    public func sortedDocuments(_ documents: [DocumentRecord], by field: FieldDefinition, ascending: Bool) -> [DocumentRecord] {
        coreStore.sortedDocuments(documents, by: field, ascending: ascending)
    }

    public func loadUIImage(for ref: MediaReference, in collectionID: UUID, preferOriginal: Bool) -> UIImage? {
        let isLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        if isLocked, vaultKeyManager.unlockedSymmetricKey == nil {
            return nil
        }
        let cacheKey = MobileImageMemoryCache.cacheKey(
            sha256: ref.sha256,
            collectionID: collectionID,
            preferOriginal: preferOriginal,
            maxPixelDimension: nil
        )
        if let cached = MobileImageMemoryCache.cachedImage(forKey: cacheKey) {
            return cached
        }
        let key = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        guard let bytes = try? mediaVault.loadImageData(
            for: ref,
            preferOriginal: preferOriginal,
            isLockedDomain: isLocked,
            decryptionKey: key
        ), let decoded = UIImage(data: bytes) else {
            return nil
        }
        MobileImageMemoryCache.storeImage(decoded, forKey: cacheKey)
        return decoded
    }

    public func cachedThumbnailUIImage(
        for ref: MediaReference,
        in collectionID: UUID,
        preferOriginal: Bool,
        maxPixelDimension: CGFloat? = 320
    ) -> UIImage? {
        let isLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        if isLocked, vaultKeyManager.unlockedSymmetricKey == nil {
            return nil
        }
        let key = MobileImageMemoryCache.cacheKey(
            sha256: ref.sha256,
            collectionID: collectionID,
            preferOriginal: preferOriginal,
            maxPixelDimension: maxPixelDimension
        )
        return MobileImageMemoryCache.cachedImage(forKey: key)
    }

    public func loadUIImageAsync(
        for ref: MediaReference,
        in collectionID: UUID,
        preferOriginal: Bool,
        maxPixelDimension: CGFloat? = 320
    ) async -> UIImage? {
        let isLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? false
        let key = isLocked ? vaultKeyManager.unlockedSymmetricKey : nil
        if isLocked && key == nil {
            return nil
        }
        let cacheKey = MobileImageMemoryCache.cacheKey(
            sha256: ref.sha256,
            collectionID: collectionID,
            preferOriginal: preferOriginal,
            maxPixelDimension: maxPixelDimension
        )
        if let cached = MobileImageMemoryCache.cachedImage(forKey: cacheKey) {
            return cached
        }

        let vault = mediaVault
        let decoded: UIImage? = await Task.detached(priority: .utility) {
            guard !Task.isCancelled,
                  let bytes = try? vault.loadImageData(
                      for: ref,
                      preferOriginal: preferOriginal,
                      isLockedDomain: isLocked,
                      decryptionKey: key
                  ),
                  !Task.isCancelled,
                  let rawImage = UIImage(data: bytes) else {
                return nil
            }
            if let maxDim = maxPixelDimension, maxDim > 0 {
                let w = max(1, rawImage.size.width * rawImage.scale)
                let h = max(1, rawImage.size.height * rawImage.scale)
                let longest = max(w, h)
                if longest > maxDim {
                    let ratio = maxDim / longest
                    let targetPx = CGSize(width: max(1, (w * ratio).rounded()), height: max(1, (h * ratio).rounded()))
                    if let thumb = await rawImage.byPreparingThumbnail(ofSize: targetPx) {
                        return thumb
                    }
                }
            }
            return await rawImage.byPreparingForDisplay() ?? rawImage
        }.value

        guard !Task.isCancelled, let decoded else {
            return nil
        }
        // Never populate decrypted thumbnails into NSCache if the vault locked while decoding in the background.
        if isLocked {
            let stillLocked = collections.first(where: { $0.id == collectionID })?.isLocked ?? true
            guard !stillLocked || vaultKeyManager.unlockedSymmetricKey != nil else {
                return nil
            }
        }
        MobileImageMemoryCache.storeImage(decoded, forKey: cacheKey)
        return decoded
    }

    // MARK: - Scene Lifecycle, Biometric Unlock & Expiring Clipboard

    public func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isSceneActive = true
            backgroundAutoLockTask?.cancel()
            backgroundAutoLockTask = nil
            if let bgAt = backgroundEnteredAt {
                let elapsed = Date().timeIntervalSince1970 - bgAt
                let timeout = CurioPrivacyPolicy.shared.autoLockTimeoutSeconds
                if timeout > 0 && (timeout <= 1 || elapsed >= TimeInterval(timeout)) {
                    lockAllProtectedCollections()
                    if CurioPrivacyPolicy.shared.isAppLockEnabled {
                        isAppLocked = true
                    }
                } else if timeout == 0 && CurioPrivacyPolicy.shared.isAppLockEnabled && elapsed >= 1 {
                    isAppLocked = true
                }
                backgroundEnteredAt = nil
            }
            checkPendingExternalLockOnResume()
            ingestPendingShareItems(silent: false)
            if CurioSyncSettings.shared.isLocalPeerSyncEnabled &&
                syncKeyring.hasPersistedIdentityOrPeers &&
                !syncKeyring.trustedPeers.isEmpty {
                localPeerSync.startListening()
            }
            scheduleAutomaticSyncIfEnabled()
            if isAppLocked && !isAppUnlockInProgress {
                if suppressNextAutoUnlockOnActive {
                    suppressNextAutoUnlockOnActive = false
                } else {
                    Task { @MainActor [weak self] in
                        _ = await self?.unlockAppWithBiometrics()
                    }
                }
            }
        case .inactive:
            isSceneActive = false
        case .background:
            isSceneActive = false
            backgroundEnteredAt = Date().timeIntervalSince1970
            suppressNextAutoUnlockOnActive = false
            flushDebouncedWorkOnBackground()
            let timeout = CurioPrivacyPolicy.shared.autoLockTimeoutSeconds
            if CurioPrivacyPolicy.shared.isAppLockEnabled && (timeout <= 1) {
                isAppLocked = true
            }
            guard timeout > 0 else { return }
            if timeout <= 1 {
                lockAllProtectedCollections()
            } else {
                backgroundAutoLockTask?.cancel()
                backgroundAutoLockTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout) * 1_000_000_000)
                    guard !Task.isCancelled else { return }
                    self?.lockAllProtectedCollections()
                    if CurioPrivacyPolicy.shared.isAppLockEnabled {
                        self?.isAppLocked = true
                    }
                }
            }
        @unknown default:
            break
        }
    }

    public func checkPendingExternalLockOnResume() {
        let appLockShouldRespond = CurioPrivacyPolicy.shared.isAppLockEnabled && !isAppLocked
        guard appLockShouldRespond || !unlockedCollectionIDs.isEmpty || vaultKeyManager.isVaultKeyAvailable else { return }
        let applyExternalLock: () -> Void = {
            if CurioPrivacyPolicy.shared.isAppLockEnabled {
                self.lockAppNow()
            } else {
                self.lockAllProtectedCollections()
            }
        }
        let recordedLockAt = CurioWidgetSnapshot.lastRequestedVaultLockTimestamp(fallbackDirectoryURL: storageRootURL)
        if appLockShouldRespond && recordedLockAt > lastAppUnlockTimestamp {
            applyExternalLock()
            return
        }
        if (!unlockedCollectionIDs.isEmpty || vaultKeyManager.isVaultKeyAvailable) && recordedLockAt > lastVaultUnlockTimestamp {
            applyExternalLock()
            return
        }
        let candidateKeys = [
            "curio.widget.lastRequestedVaultLockTimestamp",
            "curio.vault.lastRequestedVaultLockTimestamp",
            "lastRequestedVaultLockTimestamp",
            "curio.lockVaults.lastRequestedAt",
            "curio.widget.lastLockRequestedAt"
        ]
        var latestLockRequestedAt: TimeInterval = 0
        if let sharedDefaults = UserDefaults(suiteName: CurioWidgetSnapshot.platformAppGroupIdentifier) {
            for key in candidateKeys {
                latestLockRequestedAt = max(latestLockRequestedAt, sharedDefaults.double(forKey: key))
            }
        }
        for key in candidateKeys {
            latestLockRequestedAt = max(latestLockRequestedAt, UserDefaults.standard.double(forKey: key))
        }
        if latestLockRequestedAt > 0
            && ((appLockShouldRespond && latestLockRequestedAt > lastAppUnlockTimestamp)
                || ((!unlockedCollectionIDs.isEmpty || vaultKeyManager.isVaultKeyAvailable) && latestLockRequestedAt > lastVaultUnlockTimestamp)) {
            applyExternalLock()
            return
        }
        let unlockedProtectedCountInMemory = collections.filter {
            $0.isLocked && unlockedCollectionIDs.contains($0.id)
        }.count
        if unlockedProtectedCountInMemory > 0,
           lastVaultUnlockTimestamp > 0,
           let snapshot = CurioWidgetSnapshot.load(fallbackDirectoryURL: storageRootURL),
           snapshot.unlockedProtectedCount == 0,
           snapshot.generatedAt.timeIntervalSince1970 >= lastVaultUnlockTimestamp {
            applyExternalLock()
        }
    }

    private func flushDebouncedWorkOnBackground() {
        if widgetSnapshotDebounceTask != nil {
            widgetSnapshotDebounceTask?.cancel()
            widgetSnapshotDebounceTask = nil
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                refreshWidgetSnapshotNow()
            }
        }
        if debouncedSyncTask != nil {
            debouncedSyncTask?.cancel()
            debouncedSyncTask = nil
            Task { @MainActor [weak self] in
                await self?.synchronizeLinkedDevicesNow(silentToast: true)
            }
        }
    }

    public func authenticateBiometricsOrPasscode(reason: String) async -> Bool {
        switch await BiometricGate.authenticateWithStatus(reason: reason) {
        case .authenticated:
            return true
        case .cancelled:
            return false
        case .unavailable(let message):
            showToast(message)
            return false
        }
    }

    internal func dismissTransientSheetsForAppLock() {
        pendingURLDraftDocument = nil
        pendingQuickNewDocRequest = nil
        inlineEditingDocumentID = nil
        showGlobalBarcodeScannerSheet = false
        pendingBarcodeTargetCollectionID = nil
        barcodeStudioRequest = nil
        isGlobalSearchPresented = false
        showPassphraseUnlockSheet = false
        pendingUnlockCollectionID = nil
        pendingFirstTimeDecryptionKey = nil
        showExternalRestoreDecryptAlert = false
        pendingExternalRestoreData = nil
        pendingConfirmationPrompt = nil
        showOfflineAutoFillConsentSheet = false
        showProPaywallSheet = false
        showSyncHubSheet = false
        showSettingsSheet = false
        pendingOpenChartsCollectionID = nil
        pendingOpenMapCollectionID = nil
    }

    public func performAfterAppUnlockIfNeeded(_ action: @escaping @MainActor () -> Void) {
        guard isAppLocked else {
            action()
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let unlocked = await self.unlockAppWithBiometrics()
            if unlocked && !self.isAppLocked {
                action()
            }
        }
    }

    public func lockAppNow() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        dismissTransientSheetsForAppLock()
        lockAllProtectedCollections()
        appLockStatusMessage = nil
        suppressNextAutoUnlockOnActive = true
        isAppLocked = true
        privacyRefreshRevision &+= 1
    }

    public func triggerAutoAppUnlockOnOverlayAppearIfEligible() {
        guard isSceneActive, isAppLocked, !isAppUnlockInProgress else { return }
        if suppressNextAutoUnlockOnActive {
            suppressNextAutoUnlockOnActive = false
            return
        }
        Task { @MainActor [weak self] in
            _ = await self?.unlockAppWithBiometrics()
        }
    }

    @discardableResult
    public func unlockAppWithBiometrics() async -> Bool {
        guard !isAppUnlockInProgress else { return false }
        isAppUnlockInProgress = true
        defer { isAppUnlockInProgress = false }
        let bioName = BiometricGate.biometricDisplayName
        switch await BiometricGate.authenticateWithStatus(reason: "Unlock Curio with \(bioName)") {
        case .authenticated:
            appLockStatusMessage = nil
            backgroundEnteredAt = nil
            isAppLocked = false
            privacyRefreshRevision &+= 1
            replayDeferredIncomingURLAfterUnlock()
            return true
        case .cancelled:
            return false
        case .unavailable(let message):
            appLockStatusMessage = message
            return false
        }
    }

    public func unlockAppWithFallbackSecret(_ secret: String) -> Bool {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        do {
            try vaultKeyManager.unlockWithPassphraseOrRecoveryKey(trimmed)
            appLockStatusMessage = nil
            backgroundEnteredAt = nil
            isAppLocked = false
            privacyRefreshRevision &+= 1
            replayDeferredIncomingURLAfterUnlock()
            return true
        } catch {
            passphraseFailureRevision &+= 1
            CurioSymbolMicroMotion.fireErrorFeedback()
            return false
        }
    }

    @discardableResult
    public func setAppLockEnabled(_ enabled: Bool) async -> Bool {
        let bioName = BiometricGate.biometricDisplayName
        let reason = enabled ? "Enable \(bioName) App Lock for Curio" : "Turn off \(bioName) App Lock"
        switch await BiometricGate.authenticateWithStatus(reason: reason) {
        case .authenticated:
            CurioPrivacyPolicy.shared.isAppLockEnabled = enabled
            if enabled {
                if CurioPrivacyPolicy.shared.autoLockTimeoutSeconds == 0 {
                    CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = 1
                }
                if !vaultKeyManager.isRAMOnlyPassphraseMode {
                    let key = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey()
                    if !CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup,
                       let key, !key.isEmpty {
                        pendingFirstTimeDecryptionKey = key
                    }
                }
                showToast("Enabled \(bioName) App Lock")
            } else {
                isAppLocked = false
                appLockStatusMessage = nil
                showToast("Turned off \(bioName) App Lock")
            }
            refreshWidgetSnapshotNow()
            privacyRefreshRevision &+= 1
            return true
        case .cancelled:
            privacyRefreshRevision &+= 1
            return false
        case .unavailable(let message):
            privacyRefreshRevision &+= 1
            showToast(message)
            return false
        }
    }

    public func configureAutoLockTimeout(_ seconds: Int) async {
        CurioPrivacyPolicy.shared.autoLockTimeoutSeconds = seconds
        privacyRefreshRevision &+= 1
        guard !CurioPrivacyPolicy.shared.hasAcknowledgedDecryptionKeyBackup,
              !vaultKeyManager.isRAMOnlyPassphraseMode else {
            return
        }
        if vaultKeyManager.hasKeychainProvisionedKey {
            let status = await BiometricGate.authenticateWithStatus(
                reason: "View your 28-character Decryption Key for Auto-Lock"
            )
            if case .cancelled = status {
                return
            }
        }
        if let key = try? vaultKeyManager.ensureProvisionedAndReadRecoveryKey(), !key.isEmpty {
            pendingFirstTimeDecryptionKey = key
        }
    }

    public func requestUnlockCollection(_ collection: CollectionSchema) {
        if vaultKeyManager.isRAMOnlyPassphraseMode && !vaultKeyManager.isVaultKeyAvailable {
            pendingUnlockCollectionID = collection.id
            showPassphraseUnlockSheet = true
            return
        }
        Task {
            let ok = await authenticateBiometricsOrPasscode(reason: "Unlock \"\(collection.name)\"")
            guard ok else { return }
            do {
                _ = try vaultKeyManager.resolveOrCreateActiveKey()
                unlockedCollectionIDs.insert(collection.id)
                lastVaultUnlockTimestamp = Date().timeIntervalSince1970
                try reloadFromDatabase()
            } catch {
                pendingUnlockCollectionID = collection.id
                showPassphraseUnlockSheet = true
            }
        }
    }

    public func completePassphraseUnlock(_ secret: String) -> Bool {
        do {
            try coreStore.unlockVaultWithPassphraseOrKey(secret, targetCollectionID: pendingUnlockCollectionID)
            lastVaultUnlockTimestamp = Date().timeIntervalSince1970
            pendingUnlockCollectionID = nil
            showPassphraseUnlockSheet = false
            return true
        } catch {
            passphraseFailureRevision &+= 1
            CurioSymbolMicroMotion.fireErrorFeedback()
            return false
        }
    }

    public func lockAllProtectedCollections() {
        pendingFirstTimeDecryptionKey = nil
        syncKeyring.cancelAllActivePairingSessions()
        let lockedColIDs = Set(collections.filter(\.isLocked).map(\.id))
        let hadUnlocked = coreStore.lockAllProtectedCollections()
        if hadUnlocked {
            if let inlineID = inlineEditingDocumentID,
               let doc = documentsByID[inlineID],
               lockedColIDs.contains(doc.collectionID) {
                inlineEditingDocumentID = nil
            }
            if let selDocID = selectedDocumentID,
               let doc = documentsByID[selDocID],
               lockedColIDs.contains(doc.collectionID) {
                selectedDocumentID = nil
            }
            if let draft = pendingURLDraftDocument, lockedColIDs.contains(draft.collectionID) {
                pendingURLDraftDocument = nil
            }
            if let req = pendingQuickNewDocRequest, lockedColIDs.contains(req.collectionID) {
                pendingQuickNewDocRequest = nil
            }
            scrubAllNavigationPaths { route in
                switch route {
                case .collection(let cid):
                    return !lockedColIDs.contains(cid)
                case .document(let did):
                    if let doc = documentsByID[did] {
                        return !lockedColIDs.contains(doc.collectionID)
                    }
                    return true
                default:
                    return true
                }
            }
        }
        privacyRefreshRevision &+= 1
        refreshWidgetSnapshotImmediatelyAfterLock()
    }

    public func lockCollectionSession(_ collectionID: UUID) {
        coreStore.lockCollectionSession(collectionID)
        if let inlineID = inlineEditingDocumentID,
           documentsByID[inlineID]?.collectionID == collectionID {
            inlineEditingDocumentID = nil
        }
        if let selDocID = selectedDocumentID,
           documentsByID[selDocID]?.collectionID == collectionID {
            selectedDocumentID = nil
        }
        if pendingURLDraftDocument?.collectionID == collectionID {
            pendingURLDraftDocument = nil
        }
        if pendingQuickNewDocRequest?.collectionID == collectionID {
            pendingQuickNewDocRequest = nil
        }
        scrubAllNavigationPaths { route in
            switch route {
            case .collection(let cid):
                return cid != collectionID
            case .document(let did):
                return documentsByID[did]?.collectionID != collectionID
            default:
                return true
            }
        }
        privacyRefreshRevision &+= 1
        refreshWidgetSnapshotImmediatelyAfterLock()
    }

    private func refreshWidgetSnapshotImmediatelyAfterLock() {
        widgetSnapshotDebounceTask?.cancel()
        widgetSnapshotDebounceTask = nil
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            refreshWidgetSnapshotNow()
        } else {
            let snapshot = coreStore.buildWidgetSnapshot(useBlindAliases: CurioPrivacyPolicy.shared.useBlindShortcutAliases)
            try? snapshot.save(fallbackDirectoryURL: storageRootURL)
            snapshot.syncWidgetThumbnails(from: coreStore.mediaVault, fallbackDirectoryURL: storageRootURL)
        }
    }

    public func copySensitiveSecret(_ secret: String, expireAfterSeconds: TimeInterval = 45) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: secret]],
            options: [
                .localOnly: true,
                .expirationDate: Date().addingTimeInterval(expireAfterSeconds)
            ]
        )
        showToast("Copied (local only — clears in \(Int(expireAfterSeconds))s)")
    }

    public func applyBackupExclusionPolicy() {
        coreStore.applyBackupExclusionPolicy()
        privacyRefreshRevision &+= 1
    }

    // MARK: - Collection, Lists, Schema & Incremental `<2ms` Document Mutations

    @discardableResult
    public func createCollection(
        blueprint: CollectionTemplateBlueprint?,
        name: String,
        iconName: String,
        accentHex: String,
        parentID: UUID?,
        isLocked: Bool,
        localOnly: Bool,
        autoFillEnabled: Bool,
        catalogCategory: CatalogCategory,
        customCatalogConfig: CustomRESTCatalogConfig? = nil,
        groupingMode: CollectionGroupingMode,
        shortcutsPolicy: CollectionShortcutsPolicy = .allowed,
        itemSingularName: String? = nil,
        itemPluralName: String? = nil,
        browsingMode: CollectionBrowsingMode? = nil,
        galleryCardStyle: GalleryCardStyle = .framed
    ) -> CollectionSchema? {
        do {
            var created: CollectionSchema
            if let blueprint {
                created = try coreStore.createCollectionFromTemplate(
                    blueprint,
                    customName: name,
                    iconName: iconName,
                    accentHex: accentHex,
                    parentID: parentID,
                    isLocked: isLocked,
                    localOnly: localOnly,
                    groupingMode: groupingMode,
                    shortcutsPolicy: shortcutsPolicy,
                    itemSingularName: itemSingularName,
                    itemPluralName: itemPluralName,
                    browsingMode: browsingMode,
                    galleryCardStyle: galleryCardStyle
                )
            } else {
                created = try coreStore.createBlankCollection(
                    name: name,
                    iconName: iconName,
                    accentHex: accentHex,
                    parentID: parentID,
                    isLocked: isLocked,
                    localOnly: localOnly,
                    autoFillEnabled: autoFillEnabled,
                    catalogCategory: catalogCategory,
                    groupingMode: groupingMode,
                    shortcutsPolicy: shortcutsPolicy,
                    itemSingularName: itemSingularName,
                    itemPluralName: itemPluralName,
                    browsingMode: browsingMode ?? .list,
                    galleryCardStyle: galleryCardStyle
                )
            }
            if customCatalogConfig != nil || created.autoFillEnabled != autoFillEnabled || created.catalogCategory != catalogCategory {
                created.autoFillEnabled = autoFillEnabled
                created.catalogCategory = catalogCategory
                created.customCatalogConfig = customCatalogConfig
                try coreStore.updateCollection(created)
            }
            selectedCollectionID = created.id
            handleOnboardingWorkspaceEvent(.collectionCreated(collectionID: created.id, name: created.name))
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                CurioShortcutsProvider.updateAppShortcutParameters()
            }
            return created
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSDatabase", code: "CREATE_COL", summary: error.localizedDescription)
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func updateCollection(_ updated: CollectionSchema) {
        let wasLocked = collections.first(where: { $0.id == updated.id })?.isLocked ?? false
        let sessionUnlocked = unlockedCollectionIDs.contains(updated.id)
        if wasLocked && !updated.isLocked && (!sessionUnlocked || !vaultKeyManager.isVaultKeyAvailable) {
            showToast(CurioSecurityError.vaultLocked.localizedDescription)
            return
        }
        do {
            try coreStore.updateCollection(updated)
            notifyTutorialCollectionUpdated(updated)
            if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
                CurioShortcutsProvider.updateAppShortcutParameters()
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func inlineMode(for collectionID: UUID?) -> MobileWorkspaceInlineMode {
        guard let collectionID else { return .list }
        if let explicit = inlineModeByCollectionID[collectionID] {
            return explicit
        }
        if let col = collections.first(where: { $0.id == collectionID }) {
            return col.browsingMode == .gallery ? .gallery : .list
        }
        return .list
    }

    public func setInlineMode(_ mode: MobileWorkspaceInlineMode, for collectionID: UUID) {
        inlineModeByCollectionID[collectionID] = mode
        if !isApplyingTutorialStepTransition {
            handleOnboardingWorkspaceEvent(.inlineViewSwitched(viewName: mode.displayName))
            if mode == .dashboard {
                notifyTutorialChartsSheetVisibilityChanged(isOpen: true)
            }
        }
        if (mode == .list || mode == .gallery),
           var col = collections.first(where: { $0.id == collectionID }) {
            let nextBrowsing: CollectionBrowsingMode = (mode == .gallery) ? .gallery : .list
            if col.browsingMode != nextBrowsing {
                col.browsingMode = nextBrowsing
                col.defaultLayout = (nextBrowsing == .gallery) ? .grid : .table
                updateCollection(col)
            }
        }
    }

    public func toggleCollectionBrowsingMode(_ collection: CollectionSchema) {
        let live = collections.first(where: { $0.id == collection.id }) ?? collection
        let nextMode: MobileWorkspaceInlineMode = (live.browsingMode == .gallery) ? .list : .gallery
        setInlineMode(nextMode, for: live.id)
    }

    public func setCollectionGalleryCardStyle(_ collection: CollectionSchema, style: GalleryCardStyle) {
        var copy = collections.first(where: { $0.id == collection.id }) ?? collection
        guard copy.galleryCardStyle != style else { return }
        copy.galleryCardStyle = style
        updateCollection(copy)
    }

    public func setDocumentCardPreviewMode(
        _ mode: CollectionCardPreviewMode?,
        fieldID: UUID? = nil,
        for docID: UUID
    ) {
        do {
            try coreStore.setDocumentCardPreviewMode(mode, fieldID: fieldID, for: docID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func setDocumentCardStyle(_ style: GalleryCardStyle?, for docID: UUID) {
        do {
            try coreStore.setDocumentCardStyle(style, for: docID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func setCollectionCardPreviewMode(
        _ mode: CollectionCardPreviewMode,
        fieldID: UUID? = nil,
        for collectionID: UUID
    ) {
        do {
            try coreStore.setCollectionCardPreviewMode(mode, fieldID: fieldID, for: collectionID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func setDocumentCoverBanner(_ media: MediaReference?, for docID: UUID) {
        do {
            try coreStore.setDocumentCoverBanner(media, for: docID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func attachDocumentCoverImageData(_ data: Data, filename: String, to docID: UUID) {
        do {
            try coreStore.attachDocumentCoverImageData(data, filename: filename, to: docID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func requestDeleteCollectionConfirmation(_ id: UUID) {
        pendingConfirmationPrompt = CurioDestructiveImpact.collectionDeletionPrompt(
            collectionID: id,
            in: coreStore
        ) { [weak self] in
            self?.deleteCollection(id)
        }
    }

    public func requestInstallExampleCollectionsConfirmation() {
        let existingCount = CurioDestructiveImpact.existingExampleCollectionCount(in: coreStore)
        let executeInstall: () -> Void = { [weak self] in
            guard let self else { return }
            do {
                let count = try self.installExampleCollections(overwriteExisting: true)
                UserDefaults.standard.set(true, forKey: CurioExampleShowcase.seedDefaultsKey)
                self.showToast("Loaded \(count) example collections")
            } catch {
                self.showToast(error.localizedDescription)
            }
        }
        if existingCount > 0 {
            pendingConfirmationPrompt = CurioDestructiveImpact.exampleOverwritePrompt(
                existingCount: existingCount,
                onConfirm: executeInstall
            )
        } else {
            executeInstall()
        }
    }

    public func deleteCollection(_ id: UUID) {
        let wasSelected = (selectedCollectionID == id)
        let deletedDocIDs = Set(documentsByID.values.filter { $0.collectionID == id }.map(\.id))

        scrubAllNavigationPaths { route in
            switch route {
            case .collection(let cid):
                return cid != id
            case .document(let did):
                return !deletedDocIDs.contains(did)
            case .allPinned:
                return true
            }
        }
        if let editingID = inlineEditingDocumentID, (wasSelected || deletedDocIDs.contains(editingID)) {
            inlineEditingDocumentID = nil
        }
        if let selDoc = selectedDocumentID, (wasSelected || deletedDocIDs.contains(selDoc)) {
            selectedDocumentID = nil
        }
        activeSavedViewByCollectionID.removeValue(forKey: id)
        activeIndexFilterByCollectionID.removeValue(forKey: id)
        activePinnedOnlyCollectionIDs.remove(id)
        inlineModeByCollectionID.removeValue(forKey: id)

        do {
            try coreStore.deleteCollection(id)
            if wasSelected {
                let fallbackID = rootCollections.first?.id ?? quickNotesCollection?.id
                selectedCollectionID = fallbackID
                if let fallbackID {
                    selectedDocumentID = documents(in: fallbackID).first?.id
                }
            }
            privacyRefreshRevision &+= 1
            scheduleWidgetSnapshotRefresh()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func savePicklist(_ list: PicklistDefinition) {
        do {
            try coreStore.savePicklist(list)
        } catch { showToast(error.localizedDescription) }
    }

    public func deletePicklist(_ id: UUID) {
        do { try coreStore.deletePicklist(id) } catch { showToast(error.localizedDescription) }
    }

    public func saveField(_ field: FieldDefinition) {
        do {
            try coreStore.saveField(field)
            if field.kind == .date { reconcileLocalDateNotifications(requestPermissionIfNeeded: field.configuration.dateAlertEnabled) }
            notifyTutorialFieldSaved(field)
            if field.kind == .image || (field.kind == .group && field.configuration.groupItemKind == .image) {
                promptOrHydrateImportedImagesIfNeeded(in: field.collectionID)
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func reorderFields(in collectionID: UUID, orderedFields: [FieldDefinition]) {
        do { try coreStore.reorderFields(in: collectionID, orderedFields: orderedFields) } catch { showToast(error.localizedDescription) }
    }

    public func createReciprocalInverseFieldIfNeeded(
        sourceCollectionID: UUID,
        sourceField: FieldDefinition,
        customInverseName: String? = nil
    ) {
        let resolvedCustom: String? = {
            if let customInverseName, !customInverseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return customInverseName
            }
            if sourceField.configuration.targetCollectionID == sourceCollectionID {
                return "Referenced By (\(sourceField.name))"
            }
            return nil
        }()
        do {
            try coreStore.createReciprocalInverseFieldIfNeeded(
                sourceCollectionID: sourceCollectionID,
                sourceField: sourceField,
                customInverseName: resolvedCustom
            )
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func deleteField(_ id: UUID) {
        do { try coreStore.deleteField(id) } catch { showToast(error.localizedDescription) }
    }

    @discardableResult
    public func quickCreateLinkedDocument(in targetCollectionID: UUID, title: String) -> DocumentRecord? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let col = collections.first(where: { $0.id == targetCollectionID }),
              isCollectionAccessible(col) else { return nil }
        do {
            return try coreStore.createDocument(
                in: targetCollectionID,
                defaultTitle: trimmed,
                autoSelectFirstOption: false
            )
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func saveDocument(_ draft: DocumentRecord, isNew: Bool) -> Bool {
        guard let col = collections.first(where: { $0.id == draft.collectionID }) else { return false }
        if isNew && documentsByID[draft.id] == nil {
            guard proStore.canInsertDocuments(currentCountInCollection: coreStore.totalDocumentCount(in: col.id), adding: 1) else {
                showProPaywallSheet = true
                return false
            }
        }
        var doc = draft
        doc.updatedAt = Date()
        do {
            _ = try coreStore.upsertDocument(doc)
            notifyTutorialDocumentCommitted(doc, isNewDocument: isNew)
            return true
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSDatabase", code: "SAVE_DOC", summary: error.localizedDescription)
            showToast(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    public func duplicateDocument(_ docID: UUID) -> DocumentRecord? {
        do {
            guard let copy = try coreStore.duplicateDocument(docID: docID) else { return nil }
            showToast("Duplicated document")
            return copy
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func moveDocument(_ docID: UUID, toCollectionID targetColID: UUID) -> DocumentRecord? {
        guard let targetCol = collections.first(where: { $0.id == targetColID }) else { return nil }
        do {
            guard let moved = try coreStore.moveDocument(
                docID,
                toCollectionID: targetColID,
                appendUnmappedToMultilineField: true
            ) else { return nil }
            if selectedDocumentID == moved.id {
                selectedCollectionID = targetCol.id
            }
            showToast("Moved to \"\(targetCol.name)\"")
            return moved
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    public func regenerateShortID(for docID: UUID) {
        do {
            try coreStore.regenerateShortID(docID: docID)
            showToast("Generated new Short ID")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func formattedDocumentSummaryText(for doc: DocumentRecord) -> String {
        coreStore.formattedDocumentSummaryText(for: doc, includeDividerLine: false)
    }

    public func documentJSONString(for doc: DocumentRecord) -> String {
        coreStore.documentJSONString(for: doc)
    }

    public func updateDocumentField(_ docID: UUID, fieldID: UUID, value: FieldValue) {
        do {
            try coreStore.updateDocumentValue(docID: docID, fieldID: fieldID, value: value)
            CurioTipKitCoordinator.markAddItemUsed()
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSDatabase", code: "UPDATE_FIELD", summary: error.localizedDescription)
            showToast(error.localizedDescription)
        }
    }

    public func toggleFavorite(_ docID: UUID) {
        try? coreStore.toggleFavorite(docID: docID)
    }

    public func updateDocumentPageBody(_ markdown: String?, for docID: UUID, scheduleSync: Bool = true) {
        do {
            _ = try coreStore.updateDocumentPageBody(markdown, for: docID, scheduleSync: scheduleSync)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func toggleDocumentPageBodyChecklist(lineIndex: Int, for docID: UUID) {
        do {
            _ = try coreStore.toggleDocumentPageBodyChecklist(lineIndex: lineIndex, for: docID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func deleteDocument(_ docID: UUID) {
        do {
            try coreStore.deleteDocuments(ids: [docID])
            if inlineEditingDocumentID == docID {
                inlineEditingDocumentID = nil
            }
            if selectedDocumentID == docID {
                selectedDocumentID = nil
            }
            showUndoToast("Deleted document")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func undoLastDelete() {
        do {
            let restored = try coreStore.undoLastDelete()
            if let first = restored.first {
                selectedDocumentID = first.id
                showToast("Restored deleted document")
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Spreadsheets, CSV / TSV Import & Export

    public func exportCollectionTable(
        collectionID: UUID,
        format: SpreadsheetExportFormat,
        documentsOverride: [DocumentRecord]? = nil
    ) -> (filename: String, mimeType: String, content: String)? {
        coreStore.exportCollectionTable(
            collectionID: collectionID,
            format: format,
            documentsOverride: documentsOverride
        )
    }

    public func copyCollectionAsTSVToClipboard(_ collectionID: UUID) {
        guard let col = collections.first(where: { $0.id == collectionID }),
              let payload = exportCollectionTable(collectionID: collectionID, format: .tsv) else {
            showToast("Select an unlocked collection first")
            return
        }
        UIPasteboard.general.string = payload.content
        showToast("Copied \"\(col.name)\" table")
    }

    public func pasteSpreadsheetRowsFromClipboard(into collectionID: UUID) {
        guard let col = collections.first(where: { $0.id == collectionID }), isCollectionAccessible(col) else {
            showToast("Unlock collection before pasting")
            return
        }
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("Clipboard has no spreadsheet rows")
            return
        }
        do {
            let plan = try upsertSpreadsheetData(Data(text.utf8), into: col.id, addNewColumns: true)
            showToast("Synced \(plan.insertedDocuments.count) new, \(plan.updatedDocuments.count) updated")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func syncSpreadsheetFile(from url: URL, into collectionID: UUID) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let plan = try upsertSpreadsheetData(data, into: collectionID, addNewColumns: true)
            showToast("Synced \(plan.insertedDocuments.count) added, \(plan.updatedDocuments.count) updated")
            promptOrHydrateImportedImagesIfNeeded(in: collectionID)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    @discardableResult
    public func importCSVFile(from url: URL) -> CollectionSchema? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let name = url.deletingPathExtension().lastPathComponent
            let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
            let result = try coreStore.importCSVDataAsCollection(data, suggestedName: name, freeTierCapPerCollection: cap)
            selectedCollectionID = result.collection.id
            if result.didCapRows {
                showToast("Imported first \(CurioProStore.freeDocumentCapPerCollection) documents on Free Tier")
            } else {
                showToast("Imported \"\(result.collection.name)\"")
            }
            promptOrHydrateImportedImagesIfNeeded(in: result.collection.id)
            return result.collection
        } catch {
            showToast(error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    public func upsertSpreadsheetData(
        _ data: Data,
        into collectionID: UUID,
        addNewColumns: Bool = true
    ) throws -> SpreadsheetUpsertPlan {
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        return try coreStore.upsertSpreadsheetData(data, into: collectionID, addNewColumns: addNewColumns, freeTierCapPerCollection: cap)
    }

    // MARK: - Sync, Encrypted Backups, URL Deep Links & Diagnostics

    public func saveBlindMailboxFolderURL(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        if let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            CurioSyncSettings.shared.blindMailboxBookmarkData = bookmark
        }
        CurioSyncSettings.shared.blindMailboxDirectoryPath = url.path
        syncStatusRevision &+= 1
        showToast("Selected sync folder: \(url.lastPathComponent)")
        scheduleAutomaticSyncIfEnabled()
    }

    public func configureiCloudRelayFolderURL(_ url: URL) {
        do {
            let target = try ZeroKnowledgeiCloudRelay.configureRelayDirectoryBookmark(from: url, settings: .shared)
            CurioSyncSettings.shared.isEncryptediCloudRelayEnabled = true
            syncStatusRevision &+= 1
            showToast("Configured \(target.lastPathComponent)")
            scheduleAutomaticSyncIfEnabled()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func scheduleAutomaticSyncIfEnabled() {
        guard !syncKeyring.trustedPeers.isEmpty
            || !pendingOfflineRotations.isEmpty
            || canRunSameAppleIDCloudAutoSync else { return }
        let settings = CurioSyncSettings.shared
        let policy = CurioPrivacyPolicy.shared
        let iCloudActive = settings.isEncryptediCloudRelayEnabled
            && !policy.isOfflineModeEnabled
            && iCloudRelay.isReadyWithoutFolderPrompt
        let localP2PActive = settings.isLocalPeerSyncEnabled
        let mailboxActive = (settings.blindMailboxDirectoryPath?.isEmpty == false)
            || (settings.blindMailboxBookmarkData != nil)
        guard iCloudActive || localP2PActive || mailboxActive else { return }

        debouncedSyncTask?.cancel()
        debouncedSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.synchronizeLinkedDevicesNow(silentToast: true)
        }
    }

    public func synchronizeLinkedDevicesNow(
        pendingRotations: [EpochRotationEnvelope] = [],
        silentToast: Bool = false
    ) async {
        for rot in pendingRotations where !pendingOfflineRotations.contains(where: {
            $0.newEpochNumber == rot.newEpochNumber
                && $0.recipientDeviceID == rot.recipientDeviceID
                && $0.revokedDeviceID == rot.revokedDeviceID
        }) {
            pendingOfflineRotations.append(rot)
        }
        let rotationsToSend = pendingOfflineRotations

        let allowCloudBootstrap = canRunSameAppleIDCloudAutoSync
            || (!silentToast && CurioSyncSettings.shared.isEncryptediCloudRelayEnabled && CurioSyncSettings.shared.isSameAppleIDAutoSyncEnabled && !CurioPrivacyPolicy.shared.isOfflineModeEnabled)
        guard !syncKeyring.trustedPeers.isEmpty || !rotationsToSend.isEmpty || allowCloudBootstrap else {
            if !silentToast {
                lastSyncSummary = "Turn on Encrypted iCloud Relay or link a device via QR."
                syncStatusRevision &+= 1
            }
            return
        }
        if isSynchronizingInFlight {
            guard !pendingRotations.isEmpty || !pendingOfflineRotations.isEmpty else { return }
            while isSynchronizingInFlight {
                await withCheckedContinuation { cont in
                    syncWaiters.append(cont)
                }
            }
            if pendingOfflineRotations.isEmpty && pendingRotations.isEmpty {
                return
            }
        }
        isSynchronizingInFlight = true
        defer {
            isSynchronizingInFlight = false
            let waiters = syncWaiters
            syncWaiters.removeAll()
            for waiter in waiters {
                waiter.resume()
            }
        }

        let activeRotations = pendingOfflineRotations
        var didDeliverRotations = false
        var parts: [String] = []
        var totalPulled = 0
        do {
            if CurioSyncSettings.shared.isEncryptediCloudRelayEnabled
                && !CurioPrivacyPolicy.shared.isOfflineModeEnabled
                && iCloudRelay.isReadyWithoutFolderPrompt {
                let icloudRes = try await iCloudRelay.synchronize(using: syncCoordinator, pendingRotations: activeRotations)
                totalPulled += icloudRes.pulled
                didDeliverRotations = true
                parts.append("iCloud: ↑\(icloudRes.pushed) ↓\(icloudRes.pulled)")
            }

            var resolvedFolderURL: URL?
            var scopedActive = false
            if let bData = CurioSyncSettings.shared.blindMailboxBookmarkData {
                var stale = false
                if let bookmarked = try? URL(resolvingBookmarkData: bData, bookmarkDataIsStale: &stale) {
                    scopedActive = bookmarked.startAccessingSecurityScopedResource()
                    resolvedFolderURL = bookmarked
                    if stale, let refreshed = try? bookmarked.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                        CurioSyncSettings.shared.blindMailboxBookmarkData = refreshed
                    }
                    if CurioSyncSettings.shared.blindMailboxDirectoryPath != bookmarked.path {
                        CurioSyncSettings.shared.blindMailboxDirectoryPath = bookmarked.path
                    }
                }
            }
            if resolvedFolderURL == nil,
               let path = CurioSyncSettings.shared.blindMailboxDirectoryPath,
               !path.isEmpty {
                resolvedFolderURL = URL(fileURLWithPath: path, isDirectory: true)
            }
            defer {
                if scopedActive, let u = resolvedFolderURL {
                    u.stopAccessingSecurityScopedResource()
                }
            }

            if let folder = resolvedFolderURL {
                let res = try blindMailboxRelay.synchronize(using: syncCoordinator, directoryURL: folder, pendingRotations: activeRotations)
                totalPulled += res.pulled
                didDeliverRotations = true
                parts.append("Mailbox: ↑\(res.pushed) ↓\(res.pulled)")
            }

            if CurioSyncSettings.shared.isLocalPeerSyncEnabled {
                let peers = try await localPeerSync.syncWithDiscoveredBonjourPeers()
                if peers > 0 { parts.append("Local P2P: \(peers) peer(s)") }
            }

            if didDeliverRotations && !activeRotations.isEmpty {
                pendingOfflineRotations.removeAll { candidate in
                    activeRotations.contains {
                        $0.newEpochNumber == candidate.newEpochNumber
                            && $0.recipientDeviceID == candidate.recipientDeviceID
                            && $0.revokedDeviceID == candidate.revokedDeviceID
                    }
                }
            }

            try reloadFromDatabase()
            let summaryText = parts.isEmpty ? "Up to date" : parts.joined(separator: ", ")
            if !parts.isEmpty {
                ZeroTelemetryDiagnostics.shared.record(
                    severity: .info,
                    subsystem: "iOSSync",
                    code: "SYNC_OK",
                    summary: summaryText
                )
            }
            lastSyncErrorMessage = nil
            lastSyncSummary = summaryText
            syncStatusRevision &+= 1
            CurioTipKitCoordinator.markSyncServiceUsed()
            if !silentToast {
                showToast(lastSyncSummary ?? "Synced")
            } else if totalPulled > 0 {
                showToast("Synced with linked device")
            }
        } catch {
            ZeroTelemetryDiagnostics.shared.record(subsystem: "iOSSync", code: "SYNC_ERR", summary: error.localizedDescription)
            lastSyncErrorMessage = error.localizedDescription
            lastSyncSummary = error.localizedDescription
            syncStatusRevision &+= 1
            CurioTipKitCoordinator.markSyncServiceUsed()
            if !silentToast { showToast(error.localizedDescription) }
        }
    }

    public func pairWithScannedQRURI(_ uri: String) async throws {
        do {
            try await localPeerSync.pairOverLocalNetwork(qrURI: uri)
        } catch {
            guard CurioSyncSettings.shared.isEncryptediCloudRelayEnabled,
                  !CurioPrivacyPolicy.shared.isOfflineModeEnabled,
                  iCloudRelay.isReadyWithoutFolderPrompt else {
                lastSyncErrorMessage = error.localizedDescription
                syncStatusRevision &+= 1
                throw error
            }
            let descriptor = try QRPairingSessionDescriptor.parse(qrURI: uri)
            try await iCloudRelay.depositPairingRequest(descriptor: descriptor, using: syncCoordinator)
            var granted = false
            for _ in 0..<14 {
                try await Task.sleep(nanoseconds: 1_200_000_000)
                if try await iCloudRelay.pollPairingGrant(descriptor: descriptor, using: syncCoordinator) {
                    granted = true
                    break
                }
            }
            if !granted {
                lastSyncErrorMessage = error.localizedDescription
                syncStatusRevision &+= 1
                throw error
            }
        }
        if CurioSyncSettings.shared.isLocalPeerSyncEnabled {
            localPeerSync.startListening()
        }
        try reloadFromDatabase()
        lastSyncErrorMessage = nil
        syncStatusRevision &+= 1
        lastSyncSummary = "Paired & synced over post-quantum encrypted channel"
        CurioTipKitCoordinator.markSyncServiceUsed()
        showToast("Paired & synced")
    }

    public func unlinkPeerDevice(_ deviceID: UUID) {
        do {
            let rotations = try syncKeyring.unlinkPeerDevice(deviceID)
            iCloudRelay.notifyPeerUnlinked(deviceID, using: syncCoordinator)
            for rot in rotations where !pendingOfflineRotations.contains(where: {
                $0.newEpochNumber == rot.newEpochNumber
                    && $0.recipientDeviceID == rot.recipientDeviceID
                    && $0.revokedDeviceID == rot.revokedDeviceID
            }) {
                pendingOfflineRotations.append(rot)
            }
            syncStatusRevision &+= 1
            Task { await synchronizeLinkedDevicesNow(pendingRotations: rotations) }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func makeWorkspaceArchiveSnapshot(includeEncryptedVaultKey: Bool = false) throws -> CurioWorkspaceArchive {
        if includeEncryptedVaultKey {
            return try coreStore.makeEncryptedArchiveSnapshot()
        }
        let rawBytes = try coreStore.exportPlaintextArchiveData()
        return try CSVAndJSONCodec.decodeWorkspaceArchive(rawBytes)
    }

    public func restoreWorkspaceArchive(_ archive: CurioWorkspaceArchive) throws {
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        _ = try coreStore.bulkImportArchive(archive, freeTierCapPerCollection: cap)
    }

    @discardableResult
    public func ensureURLAutomationToken() -> String {
        coreStore.ensureURLAutomationToken()
    }

    @discardableResult
    public func rotateURLAutomationToken() -> String {
        coreStore.rotateURLAutomationToken()
    }

    public var pendingExternalRestoreData: Data? = nil
    public var showExternalRestoreDecryptAlert: Bool = false

    internal static func isDocumentsInboxURL(_ url: URL) -> Bool {
        let standardized = url.standardizedFileURL.path
        return standardized.contains("/Documents/Inbox/")
            || url.deletingLastPathComponent().lastPathComponent == "Inbox"
    }

    public func handleIncomingURL(_ url: URL) {
        if deferIncomingURLIfAppLocked(url) { return }
        if url.isFileURL {
            let ext = url.pathExtension.lowercased()
            let isInboxCopy = Self.isDocumentsInboxURL(url)
            defer {
                if isInboxCopy {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            switch ext {
            case "curioarchive":
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    if CSVAndJSONCodec.isEncryptedWorkspaceArchive(data) {
                        pendingExternalRestoreData = data
                        showExternalRestoreDecryptAlert = true
                    } else {
                        let plain = try CSVAndJSONCodec.decodeWorkspaceArchive(data)
                        try restoreWorkspaceArchive(plain)
                        showToast("Restored workspace backup")
                    }
                } catch {
                    showToast(error.localizedDescription)
                }
                return
            case "json", "curiojson":
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    if let plain = try? CSVAndJSONCodec.decodeWorkspaceArchive(data) {
                        try restoreWorkspaceArchive(plain)
                        showToast("Restored workspace backup")
                    } else if let targetCol = activeCollection, isCollectionAccessible(targetCol) {
                        let plan = try upsertSpreadsheetData(data, into: targetCol.id, addNewColumns: true)
                        showToast("Imported \(plan.insertedDocuments.count) new, \(plan.updatedDocuments.count) updated")
                    } else {
                        _ = importCSVFile(from: url)
                    }
                } catch {
                    showToast(error.localizedDescription)
                }
                return
            case "csv", "tsv":
                if let col = importCSVFile(from: url) {
                    openCollectionInUI(col.id, openCharts: false)
                }
                return
            default:
                return
            }
        }
        let scheme = url.scheme?.lowercased() ?? ""
        guard CurioPrivacyPolicy.shared.allowExternalURLScheme,
              (scheme == "curio" || scheme == CurioRuntimeProfile.primaryURLScheme) else { return }

        let host = url.host?.lowercased() ?? ""
        if host != "add" && host != "new" && host != "new-sheet" {
            pendingURLDraftDocument = nil
            pendingQuickNewDocRequest = nil
        }
        switch host {
        case "home":
            vaultSessionOpenWorkspaceHome()
        case "collections":
            if isCompactHorizontalLayout {
                openCollectionsTabOnPhone()
            } else {
                showingPadWorkspaceHome = false
                selectedTab = CurioMobileTab.home
                homeNavPath = []
            }
        case "notes":
            if isCompactHorizontalLayout {
                openNotesTabOnPhone()
            } else if let qn = quickNotesCollection {
                showingPadWorkspaceHome = false
                openNoteContainerOnPad(qn)
            }
        case "barcodes", "barcode":
            if isCompactHorizontalLayout {
                openBarcodesTabOnPhone()
            } else {
                openBarcodeStudio(tab: .saved)
            }
        case "sync":
            if isCompactHorizontalLayout {
                selectedTab = CurioMobileTab.home
                openSyncHubModal()
            } else {
                selectedTab = CurioMobileTab.padSync
            }
        case "settings":
            if isCompactHorizontalLayout {
                selectedTab = CurioMobileTab.home
                openSettingsModal()
            } else {
                selectedTab = CurioMobileTab.padSettings
            }
        case "pro":
            showProPaywallSheet = true
        default:
            let result = coreStore.routeIncomingCurioURL(url, fallbackCollectionID: activeCollection?.id)
            if case .addedHeadlessDocument = result {
                showToast("Added document via curio:// link")
            }
        }
    }

    public func generateInspectableDiagnosticReport() -> String {
        coreStore.generateInspectableDiagnosticReport(
            extraMailboxBookmarkPresent: CurioSyncSettings.shared.blindMailboxBookmarkData != nil
        )
    }

    // MARK: - Deep-Link Navigation, Quick Recipes & `CurioShortcutsHostStore`

    public func openCollectionInUI(_ collectionID: UUID, openCharts: Bool = false) {
        guard let col = collections.first(where: { $0.id == collectionID }) else { return }
        showingPadWorkspaceHome = false
        selectedTab = 0
        selectedCollectionID = collectionID
        selectedDocumentID = documents(in: collectionID).first?.id
        collectionsNavPath = [.collection(collectionID)]
        if openCharts {
            if !isCompactHorizontalLayout && col.containerKind == .collection {
                setInlineMode(.dashboard, for: collectionID)
            } else {
                pendingOpenChartsCollectionID = collectionID
            }
        }
    }

    public func openDocumentInUI(_ documentID: UUID) {
        guard let doc = documentsByID[documentID] else { return }
        showingPadWorkspaceHome = false
        selectedTab = 0
        selectedCollectionID = doc.collectionID
        selectedDocumentID = doc.id
        collectionsNavPath = [.collection(doc.collectionID), .document(doc.id)]
    }

    @discardableResult
    public func runSubscriptionQuickAddRecipe(_ rawInput: String, in collectionID: UUID) -> DocumentRecord? {
        guard let (doc, serviceName) = try? coreStore.applySubscriptionQuickRecipe(rawInput, in: collectionID),
              let doc else { return nil }
        showToast("Added \"\(serviceName)\"")
        return doc
    }

    @discardableResult
    public func runURLBookmarkRecipe(_ rawInput: String, in collectionID: UUID) -> DocumentRecord? {
        guard let result = try? coreStore.applyURLBookmarkQuickRecipe(rawInput, in: collectionID),
              let doc = result.document else {
            showToast("Enter a valid URL or Markdown link")
            return nil
        }
        showToast("Saved \"\(result.suggestedTitle)\"")
        return doc
    }

    @discardableResult
    public func runStructuredClipboardRecipe(_ rawInput: String, into collectionID: UUID) -> [DocumentRecord] {
        let cap = proStore.isProUnlocked ? nil : CurioProStore.freeDocumentCapPerCollection
        guard let created = try? coreStore.applyClipboardBatchQuickRecipe(rawInput, in: collectionID, freeTierCapPerCollection: cap) else {
            return []
        }
        if created.isEmpty {
            if !showProPaywallSheet {
                showToast("No structured fields or rows found")
            }
        } else {
            showToast("Added \(created.count) \(created.count == 1 ? "document" : "documents")")
            promptOrHydrateImportedImagesIfNeeded(in: collectionID)
        }
        return created
    }

    public var shortcutsCoreVaultStore: CurioVaultSessionStore? { coreStore }

    public func shortcutsOpenSavedView(id: UUID) {
        guard let view = savedViews.first(where: { $0.id == id }) else { return }
        activeSavedViewByCollectionID[view.collectionID] = view.id
        pendingExplorerLayout = view.layout
        openCollectionInUI(view.collectionID, openCharts: view.layout == .charts)
    }

    public func reconcileAfterExternalCoreMutation(deletedCollectionID: UUID? = nil) {
        let validColIDs = Set(collections.map(\.id))
        let validDocIDs = Set(documentsByID.keys)
        if let deletedID = deletedCollectionID {
            activeSavedViewByCollectionID.removeValue(forKey: deletedID)
            activeIndexFilterByCollectionID.removeValue(forKey: deletedID)
            activePinnedOnlyCollectionIDs.remove(deletedID)
            inlineModeByCollectionID.removeValue(forKey: deletedID)
        }
        scrubAllNavigationPaths { route in
            switch route {
            case .collection(let cid):
                return validColIDs.contains(cid)
            case .document(let did):
                return validDocIDs.contains(did)
            case .allPinned:
                return true
            }
        }
        if let inlineID = inlineEditingDocumentID, !validDocIDs.contains(inlineID) {
            inlineEditingDocumentID = nil
        }
        if let selDocID = selectedDocumentID, !validDocIDs.contains(selDocID) {
            selectedDocumentID = selectedCollectionID.flatMap { documents(in: $0).first?.id }
        }
        if let selColID = selectedCollectionID, !validColIDs.contains(selColID) {
            selectedCollectionID = rootCollections.first?.id ?? collections.first?.id
            selectedDocumentID = selectedCollectionID.flatMap { documents(in: $0).first?.id }
        }
        scheduleWidgetSnapshotRefresh()
        scheduleAutomaticSyncIfEnabled()
    }

    public func shortcutsOpenCollectionMap(id: UUID) {
        openCollectionInUI(id, openCharts: false)
        pendingOpenMapCollectionID = id
    }

    public func shortcutsOpenNewDocumentForm(
        collectionID: UUID,
        prefilledTitle: String?,
        namedFields: [String: String]
    ) {
        let hasPrefill = !namedFields.isEmpty
            || !(prefilledTitle?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if hasPrefill {
            let draft = coreStore.buildPrefilledDraftDocument(
                in: collectionID,
                primaryTitle: prefilledTitle,
                namedFields: namedFields,
                isPinned: false
            )
            vaultSessionPresentURLDraft(collectionID: collectionID, draftDocument: draft)
        } else {
            vaultSessionPresentNewDocumentSheet(collectionID: collectionID)
        }
    }

    public func shortcutsCollections() -> [CollectionSchema] { coreStore.shortcutsCollections() }
    public func shortcutsFields(for collectionID: UUID) -> [FieldDefinition] { coreStore.shortcutsFields(for: collectionID) }
    public func shortcutsDocuments(in collectionID: UUID) -> [DocumentRecord] { coreStore.shortcutsDocuments(in: collectionID) }
    public func shortcutsFormulaContext() -> FormulaEvaluationContext { coreStore.shortcutsFormulaContext() }
    public func shortcutsIsCollectionUnlocked(_ collection: CollectionSchema) -> Bool { coreStore.shortcutsIsCollectionUnlocked(collection) }
    public func shortcutsAuthenticateBiometrics(reason: String) async -> Bool { await coreStore.shortcutsAuthenticateBiometrics(reason: reason) }
    public func shortcutsAuthenticateBiometrics(for collection: CollectionSchema, reason: String) async -> Bool {
        await coreStore.shortcutsAuthenticateBiometrics(for: collection, reason: reason)
    }

    @discardableResult
    public func shortcutsCreateDocument(in collectionID: UUID, primaryTitle: String?, namedFields: [String: String], isPinned: Bool) throws -> DocumentRecord {
        try coreStore.shortcutsCreateDocument(in: collectionID, primaryTitle: primaryTitle, namedFields: namedFields, isPinned: isPinned)
    }

    @discardableResult
    public func shortcutsAutoFillDocument(in collectionID: UUID, query: String) async throws -> DocumentRecord {
        try await coreStore.shortcutsAutoFillDocument(in: collectionID, query: query)
    }

    @discardableResult
    public func shortcutsUpdateDocument(id: UUID, namedFields: [String: String], isPinned: Bool?) throws -> DocumentRecord {
        try coreStore.shortcutsUpdateDocument(id: id, namedFields: namedFields, isPinned: isPinned)
    }

    public func shortcutsDeleteDocument(id: UUID) throws {
        try coreStore.shortcutsDeleteDocument(id: id)
        if selectedDocumentID == id {
            selectedDocumentID = nil
        }
    }

    @discardableResult
    public func shortcutsCreateCollection(name: String, templateID: String?) throws -> CollectionSchema {
        let created = try coreStore.shortcutsCreateCollection(name: name, templateID: templateID)
        selectedCollectionID = created.id
        return created
    }

    public func shortcutsOpenCollection(id: UUID, openCharts: Bool) {
        openCollectionInUI(id, openCharts: openCharts)
    }

    public func shortcutsOpenDocument(id: UUID) {
        openDocumentInUI(id)
    }

    public func shortcutsExportSpreadsheet(collectionID: UUID, format: SpreadsheetExportFormat) throws -> (filename: String, mimeType: String, content: String) {
        try coreStore.shortcutsExportSpreadsheet(collectionID: collectionID, format: format)
    }

    @discardableResult
    public func shortcutsUpsertSpreadsheet(data: Data, into collectionID: UUID, addNewColumns: Bool) throws -> SpreadsheetUpsertPlan {
        try upsertSpreadsheetData(data, into: collectionID, addNewColumns: addNewColumns)
    }

    public func showToast(_ text: String) {
        showUndoDeleteToast = false
        toastMessage = text
        UIAccessibility.post(notification: .announcement, argument: text)
        let delayNanos: UInt64 = UIAccessibility.isVoiceOverRunning ? 6_000_000_000 : 2_800_000_000
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            if self?.toastMessage == text {
                self?.toastMessage = nil
            }
        }
    }

    public func showUndoToast(_ text: String) {
        showUndoDeleteToast = true
        toastMessage = text
        UIAccessibility.post(notification: .announcement, argument: text)
        let delayNanos: UInt64 = UIAccessibility.isVoiceOverRunning ? 8_500_000_000 : 4_500_000_000
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delayNanos)
            if self?.toastMessage == text {
                self?.showUndoDeleteToast = false
                self?.toastMessage = nil
            }
        }
    }
}


// MARK: - Isolated Transient Feedback & Sync State

@MainActor
@Observable
public final class MobileTransientFeedbackState {
    public var toastMessage: String?
    public var showUndoDeleteToast: Bool = false
    public var centerGlassNotice: MobileCenterGlassNotice?
    public var syncStatusRevision: Int = 0
    public var lastSyncSummary: String?
    public var lastSyncErrorMessage: String?

    public init() {}
}
