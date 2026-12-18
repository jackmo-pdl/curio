import CoreLocation
import CurioCore
import MapKit
import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - Offline-Respecting Address Geocoder Cache (`MKLocalSearch`)

@MainActor
public final class CurioAddressGeocoderCache {
    public static let shared = CurioAddressGeocoderCache()

    public struct ResolvedCoordinate: Sendable, Equatable {
        public let latitude: Double
        public let longitude: Double

        public var clCoordinate: CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
    }

    private enum GeocodeAttemptOutcome {
        case resolved(ResolvedCoordinate)
        case definitiveNoMatch
        case transientFailure
    }

    private var resolvedByQuery: [String: ResolvedCoordinate] = [:]
    private var failedQueries: Set<String> = []
    private var transientCooldownUntilByQuery: [String: Date] = [:]
    private var inFlightTasks: [String: Task<ResolvedCoordinate?, Never>] = [:]
    private var activeNetworkSearches: Int = 0
    private var pendingSlotWaiters: [CheckedContinuation<Void, Never>] = []
    private var lastSearchStartedAt: Date = .distantPast
    private let maxConcurrentSearches: Int = 2
    private let minSearchIntervalSeconds: TimeInterval = 0.14
    private let transientCooldownSeconds: TimeInterval = 12.0
    private let maxEntries = 500

    private init() {}

    public func normalizedKey(for rawQuery: String) -> String {
        rawQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public func cachedCoordinate(for rawQuery: String) -> ResolvedCoordinate? {
        let key = normalizedKey(for: rawQuery)
        guard !key.isEmpty else { return nil }
        if let direct = AddressFieldValue.parseCoordinates(from: rawQuery) {
            return ResolvedCoordinate(latitude: direct.latitude, longitude: direct.longitude)
        }
        return resolvedByQuery[key]
    }

    public func didFailPreviously(_ rawQuery: String) -> Bool {
        let key = normalizedKey(for: rawQuery)
        guard !key.isEmpty else { return false }
        if failedQueries.contains(key) {
            return true
        }
        if let cooldownUntil = transientCooldownUntilByQuery[key] {
            if Date() < cooldownUntil {
                return true
            }
            transientCooldownUntilByQuery.removeValue(forKey: key)
        }
        return false
    }

    public func clearFailure(for rawQuery: String) {
        let key = normalizedKey(for: rawQuery)
        failedQueries.remove(key)
        transientCooldownUntilByQuery.removeValue(forKey: key)
    }

    private func acquireSearchSlot() async {
        while activeNetworkSearches >= maxConcurrentSearches {
            await withCheckedContinuation { continuation in
                pendingSlotWaiters.append(continuation)
            }
        }
        activeNetworkSearches += 1
        let elapsed = Date().timeIntervalSince(lastSearchStartedAt)
        if elapsed < minSearchIntervalSeconds {
            let waitNs = UInt64(max(0, (minSearchIntervalSeconds - elapsed) * 1_000_000_000))
            if waitNs > 0 {
                try? await Task.sleep(nanoseconds: waitNs)
            }
        }
        lastSearchStartedAt = Date()
    }

    private func releaseSearchSlot() {
        activeNetworkSearches = max(0, activeNetworkSearches - 1)
        if !pendingSlotWaiters.isEmpty {
            let next = pendingSlotWaiters.removeFirst()
            next.resume()
        }
    }

    private static func isDefinitiveNoMatchError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == MKErrorDomain,
           let code = MKError.Code(rawValue: UInt(max(0, nsError.code))) {
            return code == .placemarkNotFound || code == .directionsNotFound
        }
        return false
    }

    private static func isThrottledError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == MKErrorDomain,
           let code = MKError.Code(rawValue: UInt(max(0, nsError.code))) {
            return code == .loadingThrottled
        }
        return false
    }

    /// Resolves a natural-language street address or place query via Apple `MKLocalSearch`.
    /// Strictly fails closed (`nil`, `0` network packets) whenever `CurioPrivacyPolicy.shared.isOfflineModeEnabled` is active.
    public func geocode(
        _ rawQuery: String,
        policy: CurioPrivacyPolicy = .shared
    ) async -> ResolvedCoordinate? {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Pure offline check for explicit "lat, lon" coordinate strings
        if let direct = AddressFieldValue.parseCoordinates(from: trimmed) {
            return ResolvedCoordinate(latitude: direct.latitude, longitude: direct.longitude)
        }

        let key = normalizedKey(for: trimmed)
        guard !key.isEmpty else { return nil }

        if let hit = resolvedByQuery[key] {
            return hit
        }

        // 2. Hard Offline Mode air-gap gate: zero outbound network or DNS packets while Offline Mode is enabled!
        if policy.isOfflineModeEnabled {
            policy.recordOutboundAttempt(
                host: "maps.apple.com",
                method: "GEOCODE",
                outcome: "Blocked (Offline Mode)",
                wasBlocked: true
            )
            return nil
        }

        if let cooldownUntil = transientCooldownUntilByQuery[key], Date() < cooldownUntil {
            return nil
        }

        if let existingTask = inFlightTasks[key] {
            return await existingTask.value
        }

        var recordedOutcome: GeocodeAttemptOutcome = .transientFailure

        let task = Task<ResolvedCoordinate?, Never> { @MainActor in
            await self.acquireSearchSlot()
            defer { self.releaseSearchSlot() }

            if Task.isCancelled || policy.isOfflineModeEnabled {
                recordedOutcome = .transientFailure
                return nil
            }

            for attempt in 0..<2 {
                if Task.isCancelled || policy.isOfflineModeEnabled {
                    recordedOutcome = .transientFailure
                    return nil
                }
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = trimmed
                let search = MKLocalSearch(request: request)
                do {
                    let response = try await search.start()
                    if let item = response.mapItems.first {
                        let coord = item.placemark.coordinate
                        if coord.latitude.isFinite,
                           coord.longitude.isFinite,
                           (-90.0...90.0).contains(coord.latitude),
                           (-180.0...180.0).contains(coord.longitude) {
                            policy.recordOutboundAttempt(
                                host: "maps.apple.com",
                                method: "GEOCODE",
                                outcome: "200 Resolved",
                                wasBlocked: false
                            )
                            let resolved = ResolvedCoordinate(latitude: coord.latitude, longitude: coord.longitude)
                            recordedOutcome = .resolved(resolved)
                            return resolved
                        }
                    }
                    policy.recordOutboundAttempt(
                        host: "maps.apple.com",
                        method: "GEOCODE",
                        outcome: "No Match",
                        wasBlocked: false
                    )
                    recordedOutcome = .definitiveNoMatch
                    return nil
                } catch is CancellationError {
                    recordedOutcome = .transientFailure
                    return nil
                } catch {
                    if Self.isThrottledError(error) && attempt == 0 {
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        continue
                    }
                    if Self.isDefinitiveNoMatchError(error) {
                        policy.recordOutboundAttempt(
                            host: "maps.apple.com",
                            method: "GEOCODE",
                            outcome: "No Match",
                            wasBlocked: false
                        )
                        recordedOutcome = .definitiveNoMatch
                    } else {
                        policy.recordOutboundAttempt(
                            host: "maps.apple.com",
                            method: "GEOCODE",
                            outcome: Self.isThrottledError(error) ? "Throttled (Cooldown)" : "Transient Failure",
                            wasBlocked: false
                        )
                        recordedOutcome = .transientFailure
                    }
                    return nil
                }
            }
            return nil
        }

        inFlightTasks[key] = task
        let result = await task.value
        inFlightTasks.removeValue(forKey: key)

        switch recordedOutcome {
        case .resolved(let coord):
            if resolvedByQuery.count >= maxEntries, let firstKey = resolvedByQuery.keys.first {
                resolvedByQuery.removeValue(forKey: firstKey)
            }
            resolvedByQuery[key] = coord
            failedQueries.remove(key)
            transientCooldownUntilByQuery.removeValue(forKey: key)
        case .definitiveNoMatch:
            if !policy.isOfflineModeEnabled {
                failedQueries.insert(key)
            }
        case .transientFailure:
            if !policy.isOfflineModeEnabled && !Task.isCancelled {
                transientCooldownUntilByQuery[key] = Date().addingTimeInterval(transientCooldownSeconds)
            }
        }
        return result
    }
}

// MARK: - Platform Clipboard, Semantic Typography & URL Opener Helpers

@MainActor
public enum CurioAddressPlatformBridge {
    public static func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }

    public static func openExternalURL(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #elseif canImport(UIKit)
        UIApplication.shared.open(url)
        #endif
    }
}

private enum CurioAddressTypography {
    static var primaryTitle: Font {
        #if os(macOS)
        .system(size: 14, weight: .semibold)
        #else
        .subheadline.weight(.semibold)
        #endif
    }

    static func body(emphasized: Bool = false) -> Font {
        #if os(macOS)
        .system(size: 13.5, weight: emphasized ? .medium : .regular)
        #else
        emphasized ? .subheadline.weight(.medium) : .subheadline
        #endif
    }

    static var editorInput: Font {
        #if os(macOS)
        .system(size: 13.5)
        #else
        .body
        #endif
    }

    static var caption: Font {
        #if os(macOS)
        .system(size: 12)
        #else
        .footnote
        #endif
    }

    static var captionSemibold: Font {
        #if os(macOS)
        .system(size: 12, weight: .semibold)
        #else
        .footnote.weight(.semibold)
        #endif
    }

    static var monospacedCaption: Font {
        #if os(macOS)
        .system(size: 11, weight: .medium, design: .monospaced)
        #else
        .system(.caption, design: .monospaced).weight(.medium)
        #endif
    }
}

// MARK: - Collection Pin Discovery Helper

public struct CurioCollectionPinEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let documentID: UUID
    public let fieldID: UUID
    public let fieldName: String
    public let documentTitle: String
    public let documentSubtitle: String
    public let addressValue: AddressFieldValue

    public init(
        documentID: UUID,
        fieldID: UUID,
        fieldName: String,
        documentTitle: String,
        documentSubtitle: String,
        addressValue: AddressFieldValue
    ) {
        self.id = "\(documentID.uuidString):\(fieldID.uuidString)"
        self.documentID = documentID
        self.fieldID = fieldID
        self.fieldName = fieldName
        self.documentTitle = documentTitle
        self.documentSubtitle = documentSubtitle
        self.addressValue = addressValue
    }
}

public enum CurioCollectionMapResolver {
    public static func primaryCollectionMapField(in fields: [FieldDefinition]) -> FieldDefinition? {
        fields.first(where: { $0.kind == .address && $0.configuration.collectionMapDisplay != .none })
    }

    public static func anyAddressFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields.filter {
            $0.kind == .address || ($0.kind == .group && $0.configuration.groupItemKind == .address)
        }
    }

    public static func collectPinEntries(
        documents: [DocumentRecord],
        fields: [FieldDefinition]
    ) -> [CurioCollectionPinEntry] {
        let addrFields = anyAddressFields(in: fields)
        guard !addrFields.isEmpty else { return [] }
        var out: [CurioCollectionPinEntry] = []
        for doc in documents {
            let title = doc.primaryTitle(fields: fields)
            let sub = doc.subtitle(fields: fields)
            for f in addrFields {
                if f.kind == .address {
                    let addr = AddressFieldValue.from(doc.values[f.id])
                    if !addr.isEmpty {
                        out.append(
                            CurioCollectionPinEntry(
                                documentID: doc.id,
                                fieldID: f.id,
                                fieldName: f.name,
                                documentTitle: title,
                                documentSubtitle: sub,
                                addressValue: addr
                            )
                        )
                    }
                } else if f.kind == .group, f.configuration.groupItemKind == .address {
                    let items = f.normalizedGroupItems(from: doc.values[f.id])
                    for (idx, item) in items.enumerated() {
                        let addr = AddressFieldValue.from(item)
                        if !addr.isEmpty {
                            out.append(
                                CurioCollectionPinEntry(
                                    documentID: doc.id,
                                    fieldID: f.id,
                                    fieldName: "\(f.name) #\(idx + 1)",
                                    documentTitle: title,
                                    documentSubtitle: sub,
                                    addressValue: addr
                                )
                            )
                        }
                    }
                }
            }
        }
        var seen = Set<String>()
        return out.enumerated().map { idx, entry in
            if seen.insert(entry.id).inserted {
                return entry
            }
            return CurioCollectionPinEntry(
                documentID: entry.documentID,
                fieldID: UUID(),
                fieldName: "\(entry.fieldName) (\(idx + 1))",
                documentTitle: entry.documentTitle,
                documentSubtitle: entry.documentSubtitle,
                addressValue: entry.addressValue
            )
        }
    }

    public static func regionFitting(_ coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        guard let first = coordinates.first else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
                span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
            )
        }
        if coordinates.count == 1 {
            return MKCoordinateRegion(
                center: first,
                span: MKCoordinateSpan(latitudeDelta: 0.014, longitudeDelta: 0.014)
            )
        }
        var minLat = first.latitude
        var maxLat = first.latitude
        var minLon = first.longitude
        var maxLon = first.longitude
        for c in coordinates.dropFirst() {
            minLat = min(minLat, c.latitude)
            maxLat = max(maxLat, c.latitude)
            minLon = min(minLon, c.longitude)
            maxLon = max(maxLon, c.longitude)
        }
        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2.0,
            longitude: (minLon + maxLon) / 2.0
        )
        let latSpan = max(0.018, min(140.0, (maxLat - minLat) * 1.45))
        let lonSpan = max(0.018, min(300.0, (maxLon - minLon) * 1.45))
        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan)
        )
    }
}

// MARK: - 1. Document Detail Address & Optional Small / Large Map View (Apple Contacts / Maps HIG)

public struct CurioDocumentAddressMapCardView: View {
    public let addressValue: AddressFieldValue
    public let fieldDefaultMapDisplay: AddressMapDisplaySize
    public var accentHex: String
    public var onUpdateAddressValue: ((AddressFieldValue) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOfflineMode: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled
    @State private var resolvedCoord: CurioAddressGeocoderCache.ResolvedCoordinate?
    @State private var isGeocoding: Bool = false
    @State private var geocodeFailed: Bool = false
    @State private var didCopy: Bool = false
    @State private var showOfflineUnlockAlert: Bool = false
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var selectedDocPinTag: String?

    public init(
        addressValue: AddressFieldValue,
        fieldDefaultMapDisplay: AddressMapDisplaySize = .small,
        accentHex: String = "#007AFF",
        onUpdateAddressValue: ((AddressFieldValue) -> Void)? = nil
    ) {
        self.addressValue = addressValue
        self.fieldDefaultMapDisplay = fieldDefaultMapDisplay
        self.accentHex = accentHex
        self.onUpdateAddressValue = onUpdateAddressValue
    }

    private var effectiveMapSize: AddressMapDisplaySize {
        addressValue.resolvedMapDisplay(fieldDefault: fieldDefaultMapDisplay)
    }

    private var activeCoordinate: CLLocationCoordinate2D? {
        if addressValue.hasValidCoordinates,
           let lat = addressValue.latitude,
           let lon = addressValue.longitude {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return resolvedCoord?.clCoordinate
    }

    private var mapHeight: CGFloat {
        switch effectiveMapSize {
        case .none: return 0
        case .small: return 144
        case .large: return 248
        }
    }

    private var mapDisplaySelectionBinding: Binding<String> {
        Binding<String>(
            get: { addressValue.mapDisplayOverride?.rawValue ?? "default" },
            set: { raw in
                guard let onUpdateAddressValue else { return }
                var updated = addressValue
                updated.mapDisplayOverride = AddressMapDisplaySize(rawValue: raw)
                onUpdateAddressValue(updated)
            }
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Content-first HIG Address Header + Compact Trailing Action Controls
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    if let label = addressValue.label, !label.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: "mappin.circle.fill")
                                .font(CurioAddressTypography.body(emphasized: true))
                                .foregroundStyle(Color(hex: accentHex))
                            Text(label)
                                .font(CurioAddressTypography.primaryTitle)
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                    }

                    if !addressValue.displayAddressBody.isEmpty {
                        Text(addressValue.displayAddressBody)
                            .font(CurioAddressTypography.body(emphasized: addressValue.label == nil))
                            .foregroundStyle(addressValue.label == nil ? .primary : .secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let coordText = formattedActiveCoordinates {
                        Text(coordText)
                            .font(CurioAddressTypography.monospacedCaption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Subtle HIG Trailing Action Cluster: Direct Directions + Compact More Menu
                HStack(spacing: 6) {
                    if let dirURL = addressValue.appleMapsDirectionsURL {
                        Button {
                            CurioAddressPlatformBridge.openExternalURL(dirURL)
                        } label: {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color(hex: accentHex))
                                .frame(width: 28, height: 28)
                                .background(
                                    Color(hex: accentHex).opacity(colorScheme == .dark ? 0.18 : 0.11),
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Directions in Apple Maps")
                        .accessibilityLabel("Get directions in Apple Maps")
                    }

                    Button {
                        copyAddressSummary()
                    } label: {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(didCopy ? Color.green : Color.secondary)
                            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            .frame(width: 28, height: 28)
                            .background(
                                Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                    .help(didCopy ? "Copied" : "Copy Address")
                    .accessibilityLabel(didCopy ? "Copied address" : "Copy address")

                    #if os(macOS)
                    CurioCardEllipsisMenu(
                        size: 28,
                        iconSize: 12,
                        showsRestingBackground: true,
                        accessibilityTitle: "Address and map options",
                        helpText: "Address & Map Options"
                    ) {
                        addressMenuContent
                    }
                    #else
                    Menu {
                        addressMenuContent
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(
                                Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.055),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Address & Map Options")
                    .accessibilityLabel("Address and map options")
                    #endif
                }
            }

            // Optional Embedded Small or Large Map Stage
            if effectiveMapSize != .none {
                mapPreviewStage
            }
        }
        .contextMenu {
            addressMenuContent
        }
        .onReceive(NotificationCenter.default.publisher(for: .curioOfflineModeDidChange)) { _ in
            isOfflineMode = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        }
        .task(id: "\(addressValue.geocodingQueryString)|\(addressValue.hasValidCoordinates)|\(effectiveMapSize.rawValue)|\(isOfflineMode)") {
            await resolveCoordinateIfNeeded()
        }
        .onChange(of: activeCoordinate?.latitude) { _, _ in
            syncCameraRegion()
        }
        .alert("Offline Mode Is On", isPresented: $showOfflineUnlockAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Turn Off Offline Mode & Load Map") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                isOfflineMode = false
            }
        } message: {
            Text("Loading embedded Apple Maps tiles and geocoding street addresses connects to Apple Maps servers. Turn off Offline Mode to display live maps?")
        }
    }

    @ViewBuilder
    private var addressMenuContent: some View {
        Section {
            if let mapsURL = addressValue.appleMapsURL {
                Button {
                    CurioAddressPlatformBridge.openExternalURL(mapsURL)
                } label: {
                    Label("Open in Apple Maps", systemImage: "map")
                }
            }

            if let dirURL = addressValue.appleMapsDirectionsURL {
                Button {
                    CurioAddressPlatformBridge.openExternalURL(dirURL)
                } label: {
                    Label("Get Directions", systemImage: "arrow.triangle.turn.up.right.diamond")
                }
            }
        }

        Section {
            Button {
                copyAddressSummary()
            } label: {
                Label("Copy Address", systemImage: "doc.on.doc")
            }

            if let coordText = formattedActiveCoordinates {
                Button {
                    CurioAddressPlatformBridge.copyToClipboard(coordText)
                } label: {
                    Label("Copy Coordinates", systemImage: "location")
                }
            }
        }

        if onUpdateAddressValue != nil {
            Section("Map Size") {
                Picker("Map Size", selection: mapDisplaySelectionBinding) {
                    Text("Field Default (\(fieldDefaultMapDisplay.shortName))").tag("default")
                    Divider()
                    ForEach(AddressMapDisplaySize.allCases) { size in
                        Label(size.displayName, systemImage: size.symbolName).tag(size.rawValue)
                    }
                }
            }
        }
    }

    private func copyAddressSummary() {
        CurioAddressPlatformBridge.copyToClipboard(addressValue.singleLineSummary)
        didCopy = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            didCopy = false
        }
    }

    private var formattedActiveCoordinates: String? {
        if let coord = activeCoordinate {
            return String(format: "%.5f, %.5f", coord.latitude, coord.longitude)
        }
        return nil
    }

    @ViewBuilder
    private var mapPreviewStage: some View {
        let cornerRadius: CGFloat = 12
        let borderOpacity: Double = colorScheme == .dark ? 0.14 : 0.08

        if isOfflineMode {
            HStack(spacing: 12) {
                Image(systemName: "map")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(hex: accentHex))
                    .frame(width: 34, height: 34)
                    .background(Color(hex: accentHex).opacity(0.14), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Map Paused in Offline Mode")
                        .font(CurioAddressTypography.captionSemibold)
                        .foregroundStyle(.primary)
                    Text("Zero network requests are sent while Offline Mode is enabled.")
                        .font(CurioAddressTypography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 6)

                Button("Load Map") {
                    showOfflineUnlockAlert = true
                }
                .font(CurioAddressTypography.captionSemibold)
                .buttonStyle(.bordered)
                .tint(Color(hex: accentHex))
                .controlSize(.small)
                .accessibilityLabel("Turn off Offline Mode and load map")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, effectiveMapSize == .large ? 16 : 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 1)
            )
        } else if let coord = activeCoordinate {
            let markerTitle = addressValue.label ?? (addressValue.displayAddressBody.isEmpty ? "Pinned Location" : addressValue.displayAddressBody)
            ZStack(alignment: .bottomTrailing) {
                Map(
                    position: $cameraPosition,
                    interactionModes: effectiveMapSize == .large ? .all : [.pan, .zoom],
                    selection: $selectedDocPinTag
                ) {
                    Annotation(markerTitle, coordinate: coord) {
                        Button {
                            if let mapsURL = addressValue.appleMapsURL {
                                CurioAddressPlatformBridge.openExternalURL(mapsURL)
                            }
                        } label: {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color(hex: accentHex), Color.white)
                                .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open \(markerTitle) in Apple Maps")
                    }
                    .tag("documentPin")
                }
                .mapStyle(.standard(elevation: .realistic))
                .frame(height: mapHeight)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 1)
                )
                .onChange(of: selectedDocPinTag) { _, nextTag in
                    guard nextTag == "documentPin" else { return }
                    selectedDocPinTag = nil
                    if let mapsURL = addressValue.appleMapsURL {
                        CurioAddressPlatformBridge.openExternalURL(mapsURL)
                    }
                }

                if let mapsURL = addressValue.appleMapsURL {
                    Button {
                        CurioAddressPlatformBridge.openExternalURL(mapsURL)
                    } label: {
                        Label("Maps", systemImage: "arrow.up.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .help("Open in Apple Maps")
                    .accessibilityLabel("Open in Apple Maps")
                }
            }
            .onAppear {
                syncCameraRegion()
            }
        } else if isGeocoding {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Locating on Apple Maps…")
                    .font(CurioAddressTypography.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        } else if geocodeFailed {
            HStack(spacing: 8) {
                Image(systemName: "mappin.slash")
                    .font(CurioAddressTypography.captionSemibold)
                    .foregroundStyle(.secondary)
                Text("Could not locate exact pin on map.")
                    .font(CurioAddressTypography.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Retry") {
                    CurioAddressGeocoderCache.shared.clearFailure(for: addressValue.geocodingQueryString)
                    Task { await resolveCoordinateIfNeeded() }
                }
                .font(CurioAddressTypography.captionSemibold)
                .buttonStyle(.plain)
                .foregroundStyle(Color(hex: accentHex))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.05 : 0.03),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        }
    }

    private func syncCameraRegion() {
        guard let coord = activeCoordinate else { return }
        let spanDelta = effectiveMapSize == .large ? 0.012 : 0.018
        cameraPosition = .region(
            MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta)
            )
        )
    }

    private func resolveCoordinateIfNeeded() async {
        guard effectiveMapSize != .none else { return }
        if addressValue.hasValidCoordinates {
            geocodeFailed = false
            syncCameraRegion()
            return
        }
        let query = addressValue.geocodingQueryString
        guard !query.isEmpty, !isOfflineMode else { return }
        if let cached = CurioAddressGeocoderCache.shared.cachedCoordinate(for: query) {
            resolvedCoord = cached
            geocodeFailed = false
            syncCameraRegion()
            persistCoordinatesIfSupported(cached)
            return
        }
        if CurioAddressGeocoderCache.shared.didFailPreviously(query) {
            geocodeFailed = true
            return
        }
        isGeocoding = true
        geocodeFailed = false
        let found = await CurioAddressGeocoderCache.shared.geocode(query)
        isGeocoding = false
        if let found {
            resolvedCoord = found
            syncCameraRegion()
            persistCoordinatesIfSupported(found)
        } else if !CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            geocodeFailed = true
        }
    }

    private func persistCoordinatesIfSupported(_ coord: CurioAddressGeocoderCache.ResolvedCoordinate) {
        guard let onUpdateAddressValue, !addressValue.hasValidCoordinates else { return }
        var updated = addressValue
        updated.latitude = coord.latitude
        updated.longitude = coord.longitude
        onUpdateAddressValue(updated)
    }
}

// MARK: - 2. Document Editor Address & Map Input Card (Apple HIG Grouped Form Rows)

public struct CurioAddressEditorCardView: View {
    public let title: String
    public let fieldDefaultMapDisplay: AddressMapDisplaySize
    @Binding public var value: FieldValue
    public var isCompactGroupItem: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOfflineMode: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled
    @State private var showAdvancedDetails: Bool = false
    @State private var latDraft: String = ""
    @State private var lonDraft: String = ""
    @State private var isLookingUp: Bool = false
    @State private var lookupStatusMessage: String?
    @State private var showOfflineLookupAlert: Bool = false
    @State private var previewCamera: MapCameraPosition = .automatic

    public init(
        title: String,
        fieldDefaultMapDisplay: AddressMapDisplaySize = .small,
        value: Binding<FieldValue>,
        isCompactGroupItem: Bool = false
    ) {
        self.title = title
        self.fieldDefaultMapDisplay = fieldDefaultMapDisplay
        self._value = value
        self.isCompactGroupItem = isCompactGroupItem
    }

    private var currentAddress: AddressFieldValue {
        AddressFieldValue.from(value)
    }

    private func commitAddress(_ updated: AddressFieldValue) {
        value = updated.isEmpty ? .empty : .address(updated)
    }

    private var coordinateValidationMessage: String? {
        let latStr = latDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let lonStr = lonDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !latStr.isEmpty || !lonStr.isEmpty else { return nil }
        guard let lat = Double(latStr), lat.isFinite, (-90.0...90.0).contains(lat) else {
            return "Latitude must be between -90 and 90."
        }
        guard let lon = Double(lonStr), lon.isFinite, (-180.0...180.0).contains(lon) else {
            return "Longitude must be between -180 and 180."
        }
        return nil
    }

    public var body: some View {
        let addr = currentAddress
        let effectiveMap = addr.resolvedMapDisplay(fieldDefault: fieldDefaultMapDisplay)

        VStack(alignment: .leading, spacing: 8) {
            if !isCompactGroupItem {
                HStack(alignment: .center, spacing: 8) {
                    Text(title)
                        .font(CurioAddressTypography.body(emphasized: true))
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    Button {
                        triggerPinLookup()
                    } label: {
                        HStack(spacing: 4) {
                            if isLookingUp {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: addr.hasValidCoordinates ? "mappin.and.ellipse" : "location.magnifyingglass")
                            }
                            Text(addr.hasValidCoordinates ? "Update Pin" : "Locate Pin")
                        }
                        .font(CurioAddressTypography.captionSemibold)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(addr.geocodingQueryString.isEmpty ? Color.secondary : Color.accentColor)
                    .disabled(addr.geocodingQueryString.isEmpty || isLookingUp)
                    .help("Resolve coordinates on Apple Maps")
                }
            }

            // Primary Street Address Input (Borderless plain style on macOS cards; Dynamic Type + FullStreetAddress on iOS)
            addressTextField(addr: addr)

            // Optional Place Name / Label Row
            if !isCompactGroupItem {
                Divider()
                    .opacity(0.45)

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Place Label")
                        .font(CurioAddressTypography.caption)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 76, alignment: .leading)

                    let labelField = TextField(
                        "",
                        text: Binding(
                            get: { addr.label ?? "" },
                            set: { newLabel in
                                var next = currentAddress
                                let cleaned = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                                next.label = cleaned.isEmpty ? nil : newLabel
                                commitAddress(next)
                            }
                        ),
                        prompt: Text("Optional (e.g. Headquarters, Home)").foregroundStyle(.secondary.opacity(0.50))
                    )
                    .font(CurioAddressTypography.body())
                    .accessibilityLabel("\(title) place label")

                    #if os(macOS)
                    labelField.textFieldStyle(.plain)
                    #else
                    labelField
                    #endif
                }
            }

            // Progressive Disclosure Row: Map Display Menu & Manual Coordinates
            Divider()
                .opacity(0.45)

            HStack(alignment: .center, spacing: 10) {
                Button {
                    syncCoordinateDraftsFromValue()
                    withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22, extraBounce: 0)) {
                        showAdvancedDetails.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: showAdvancedDetails ? "chevron.down" : "chevron.forward")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if let formatted = addr.formattedCoordinates {
                            Text(formatted)
                                .font(CurioAddressTypography.monospacedCaption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Coordinates")
                                .font(CurioAddressTypography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showAdvancedDetails ? "Hide coordinates" : "Edit coordinates")

                if addr.hasValidCoordinates {
                    Button {
                        var next = currentAddress
                        next.latitude = nil
                        next.longitude = nil
                        latDraft = ""
                        lonDraft = ""
                        commitAddress(next)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear pinned coordinates")
                    .accessibilityLabel("Clear pinned coordinates")
                }

                Spacer(minLength: 6)

                if isCompactGroupItem {
                    Button {
                        triggerPinLookup()
                    } label: {
                        Label(addr.hasValidCoordinates ? "Update Pin" : "Locate", systemImage: "location.magnifyingglass")
                            .font(CurioAddressTypography.captionSemibold)
                    }
                    .buttonStyle(.borderless)
                    .disabled(addr.geocodingQueryString.isEmpty || isLookingUp)
                } else {
                    Menu {
                        Picker(
                            "Map Size",
                            selection: Binding<String>(
                                get: { addr.mapDisplayOverride?.rawValue ?? "default" },
                                set: { raw in
                                    var next = currentAddress
                                    next.mapDisplayOverride = AddressMapDisplaySize(rawValue: raw)
                                    commitAddress(next)
                                }
                            )
                        ) {
                            Text("Field Default (\(fieldDefaultMapDisplay.shortName))").tag("default")
                            Divider()
                            ForEach(AddressMapDisplaySize.allCases) { opt in
                                Label(opt.displayName, systemImage: opt.symbolName).tag(opt.rawValue)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: effectiveMap.symbolName)
                            Text("Map: \(addr.mapDisplayOverride == nil ? "Default (\(fieldDefaultMapDisplay.shortName))" : effectiveMap.shortName)")
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .font(CurioAddressTypography.caption)
                        .foregroundStyle(.secondary)
                    }
                    #if os(macOS)
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    #endif
                    .fixedSize()
                    .accessibilityLabel("Map display size")
                }
            }

            if let msg = lookupStatusMessage {
                Text(msg)
                    .font(CurioAddressTypography.caption)
                    .foregroundStyle(.secondary)
            }

            if showAdvancedDetails {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        coordinateField(label: "Lat", prompt: "37.3349", text: $latDraft)
                        coordinateField(label: "Lon", prompt: "-122.0090", text: $lonDraft)
                    }
                    if let warning = coordinateValidationMessage {
                        Label(warning, systemImage: "exclamationmark.circle.fill")
                            .font(CurioAddressTypography.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.top, 2)
            }

            if !isOfflineMode,
               !isCompactGroupItem,
               effectiveMap != .none,
               addr.hasValidCoordinates,
               let lat = addr.latitude,
               let lon = addr.longitude {
                let coord = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                Map(position: $previewCamera, interactionModes: [.pan, .zoom]) {
                    Marker(addr.label ?? title, systemImage: "mappin", coordinate: coord)
                }
                .mapStyle(.standard(elevation: .realistic))
                .frame(height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.08), lineWidth: 1)
                )
                .onAppear {
                    updatePreviewCamera(lat: lat, lon: lon)
                }
                .onChange(of: lat) { _, newLat in
                    updatePreviewCamera(lat: newLat, lon: lon)
                }
                .onChange(of: lon) { _, newLon in
                    updatePreviewCamera(lat: lat, lon: newLon)
                }
            }
        }
        .onAppear {
            syncCoordinateDraftsFromValue()
        }
        .onReceive(NotificationCenter.default.publisher(for: .curioOfflineModeDidChange)) { _ in
            isOfflineMode = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        }
        .alert("Offline Mode Is On", isPresented: $showOfflineLookupAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Turn Off Offline Mode & Locate") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                isOfflineMode = false
                performAsyncGeocode()
            }
        } message: {
            Text("Geocoding street addresses connects to Apple Maps. You can also enter Latitude & Longitude manually while offline.")
        }
    }

    @ViewBuilder
    private func coordinateField(label: String, prompt: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(CurioAddressTypography.caption)
                .foregroundStyle(.secondary)
            let tf = TextField("", text: text, prompt: Text(prompt).foregroundStyle(.secondary.opacity(0.45)))
                .font(CurioAddressTypography.monospacedCaption)
                .onChange(of: text.wrappedValue) { _, _ in
                    applyManualCoordinatesDraft()
                }
            #if os(macOS)
            tf.textFieldStyle(.plain)
            #elseif canImport(UIKit)
            tf
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            #endif
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    @ViewBuilder
    private func addressTextField(addr: AddressFieldValue) -> some View {
        let field = TextField(
            "",
            text: Binding(
                get: {
                    if case .address(let stored) = value {
                        return stored.address
                    }
                    return value.stringValue
                },
                set: { newAddr in
                    var next = currentAddress
                    let prevTrimmed = next.address.trimmingCharacters(in: .whitespacesAndNewlines)
                    let nextTrimmed = newAddr.trimmingCharacters(in: .whitespacesAndNewlines)
                    next.address = newAddr
                    if let direct = AddressFieldValue.parseCoordinates(from: nextTrimmed) {
                        next.latitude = direct.latitude
                        next.longitude = direct.longitude
                        latDraft = String(format: "%.5f", direct.latitude)
                        lonDraft = String(format: "%.5f", direct.longitude)
                    } else if prevTrimmed != nextTrimmed && !showAdvancedDetails {
                        next.latitude = nil
                        next.longitude = nil
                    }
                    lookupStatusMessage = nil
                    value = next.isEmpty
                        ? .empty
                        : .address(
                            AddressFieldValue(
                                address: newAddr,
                                label: next.label,
                                latitude: next.latitude,
                                longitude: next.longitude,
                                mapDisplayOverride: next.mapDisplayOverride
                            )
                        )
                }
            ),
            prompt: Text("Street address, city, or lat, lon…").foregroundStyle(.secondary.opacity(0.50)),
            axis: .vertical
        )
        .lineLimit(2...4)
        .font(CurioAddressTypography.editorInput)
        .accessibilityLabel(title)

        #if os(macOS)
        field.textFieldStyle(.plain)
        #elseif canImport(UIKit)
        field.textContentType(.fullStreetAddress)
        #else
        field
        #endif
    }

    private func syncCoordinateDraftsFromValue() {
        let cur = currentAddress
        latDraft = cur.latitude.map { String(format: "%.5f", $0) } ?? ""
        lonDraft = cur.longitude.map { String(format: "%.5f", $0) } ?? ""
    }

    private func applyManualCoordinatesDraft() {
        let latStr = latDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let lonStr = lonDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        var next = currentAddress
        if latStr.isEmpty && lonStr.isEmpty {
            next.latitude = nil
            next.longitude = nil
            commitAddress(next)
        } else if let lat = Double(latStr), let lon = Double(lonStr),
                  lat.isFinite, lon.isFinite,
                  (-90.0...90.0).contains(lat),
                  (-180.0...180.0).contains(lon) {
            next.latitude = lat
            next.longitude = lon
            commitAddress(next)
            updatePreviewCamera(lat: lat, lon: lon)
        }
    }

    private func updatePreviewCamera(lat: Double, lon: Double) {
        previewCamera = .region(
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
            )
        )
    }

    private func triggerPinLookup() {
        let query = currentAddress.geocodingQueryString
        guard !query.isEmpty else { return }
        if let direct = AddressFieldValue.parseCoordinates(from: query) {
            var next = currentAddress
            next.latitude = direct.latitude
            next.longitude = direct.longitude
            latDraft = String(format: "%.5f", direct.latitude)
            lonDraft = String(format: "%.5f", direct.longitude)
            commitAddress(next)
            updatePreviewCamera(lat: direct.latitude, lon: direct.longitude)
            lookupStatusMessage = "Pinned exact coordinates."
            return
        }
        if CurioPrivacyPolicy.shared.isOfflineModeEnabled {
            showOfflineLookupAlert = true
            return
        }
        performAsyncGeocode()
    }

    private func performAsyncGeocode() {
        let query = currentAddress.geocodingQueryString
        guard !query.isEmpty else { return }
        isLookingUp = true
        lookupStatusMessage = nil
        CurioAddressGeocoderCache.shared.clearFailure(for: query)
        Task {
            let resolved = await CurioAddressGeocoderCache.shared.geocode(query)
            isLookingUp = false
            if let resolved {
                var next = currentAddress
                next.latitude = resolved.latitude
                next.longitude = resolved.longitude
                latDraft = String(format: "%.5f", resolved.latitude)
                lonDraft = String(format: "%.5f", resolved.longitude)
                commitAddress(next)
                updatePreviewCamera(lat: resolved.latitude, lon: resolved.longitude)
                lookupStatusMessage = nil
            } else {
                lookupStatusMessage = "Could not match address on Apple Maps."
            }
        }
    }
}

// MARK: - 3. Multi-Pin Collection Map Card (Small / Large)

public struct CurioCollectionMultiPinMapCardView: View {
    public let collectionName: String
    public let accentHex: String
    public let entries: [CurioCollectionPinEntry]
    public let mapDisplaySize: AddressMapDisplaySize
    public var selectedDocumentID: UUID?
    public var onSelectDocument: (UUID) -> Void
    public var onChangeMapDisplaySize: (AddressMapDisplaySize) -> Void
    public var onOpenFullMap: (() -> Void)?
    public var onPersistResolvedCoordinates: ((UUID, UUID, Double, Double) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCollapsed: Bool = false
    @State private var isOfflineMode: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled
    @State private var resolvedCoordsByEntryID: [String: CLLocationCoordinate2D] = [:]
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var mapSelectedEntryID: String?
    @State private var showOfflineUnlockAlert: Bool = false

    public init(
        collectionName: String,
        accentHex: String,
        entries: [CurioCollectionPinEntry],
        mapDisplaySize: AddressMapDisplaySize,
        selectedDocumentID: UUID? = nil,
        onSelectDocument: @escaping (UUID) -> Void,
        onChangeMapDisplaySize: @escaping (AddressMapDisplaySize) -> Void,
        onOpenFullMap: (() -> Void)? = nil,
        onPersistResolvedCoordinates: ((UUID, UUID, Double, Double) -> Void)? = nil
    ) {
        self.collectionName = collectionName
        self.accentHex = accentHex
        self.entries = entries
        self.mapDisplaySize = mapDisplaySize
        self.selectedDocumentID = selectedDocumentID
        self.onSelectDocument = onSelectDocument
        self.onChangeMapDisplaySize = onChangeMapDisplaySize
        self.onOpenFullMap = onOpenFullMap
        self.onPersistResolvedCoordinates = onPersistResolvedCoordinates
    }

    private var mapCardHeight: CGFloat {
        mapDisplaySize == .large ? 286 : 172
    }

    private var plottedEntries: [(entry: CurioCollectionPinEntry, coordinate: CLLocationCoordinate2D)] {
        entries.compactMap { entry in
            if entry.addressValue.hasValidCoordinates,
               let lat = entry.addressValue.latitude,
               let lon = entry.addressValue.longitude {
                return (entry, CLLocationCoordinate2D(latitude: lat, longitude: lon))
            }
            if let cached = resolvedCoordsByEntryID[entry.id] {
                return (entry, cached)
            }
            return nil
        }
    }

    public var body: some View {
        if mapDisplaySize != .none && !entries.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22, extraBounce: 0)) {
                            isCollapsed.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "map.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color(hex: accentHex))
                            Text("Map")
                                .font(CurioAddressTypography.captionSemibold)
                                .foregroundStyle(.secondary)
                            Text("· \(entries.count) \(entries.count == 1 ? "location" : "locations")")
                                .font(CurioAddressTypography.caption)
                                .foregroundStyle(.secondary)
                                .contentTransition(.numericText())
                            Image(systemName: isCollapsed ? "chevron.forward" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isCollapsed ? "Expand Collection Map" : "Collapse Collection Map")

                    Spacer()

                    Menu {
                        Section("Map Size") {
                            Picker(
                                "Map Size",
                                selection: Binding<AddressMapDisplaySize>(
                                    get: { mapDisplaySize },
                                    set: { onChangeMapDisplaySize($0) }
                                )
                            ) {
                                ForEach([AddressMapDisplaySize.small, AddressMapDisplaySize.large]) { sz in
                                    Label(sz.displayName, systemImage: sz.symbolName).tag(sz)
                                }
                            }
                        }

                        if let onOpenFullMap {
                            Section {
                                Button {
                                    onOpenFullMap()
                                } label: {
                                    Label("Show Full Map…", systemImage: "arrow.up.left.and.arrow.down.right")
                                }
                            }
                        }

                        Section {
                            Button {
                                onChangeMapDisplaySize(.none)
                            } label: {
                                Label("Hide Collection Map", systemImage: "eye.slash")
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(mapDisplaySize.shortName)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .font(CurioAddressTypography.captionSemibold)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                    }
                    #if os(macOS)
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    #endif
                    .buttonStyle(.plain)
                    .accessibilityLabel("Collection Map display options")
                }
                .padding(.horizontal, 4)

                if !isCollapsed {
                    collectionMapStage
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .curioOfflineModeDidChange)) { _ in
                isOfflineMode = CurioPrivacyPolicy.shared.isOfflineModeEnabled
            }
            .task(id: "\(entries.map(\.id).joined(separator: ","))|\(isOfflineMode)") {
                await geocodeUncachedEntriesIfNeeded()
            }
            .onChange(of: plottedEntries.count) { _, _ in
                fitCameraToPins()
            }
            .alert("Offline Mode Is On", isPresented: $showOfflineUnlockAlert) {
                Button("Keep Offline", role: .cancel) {}
                Button("Turn Off Offline Mode & Load Map") {
                    CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                    isOfflineMode = false
                }
            } message: {
                Text("Loading Apple Maps tiles and geocoding collection addresses connects to Apple Maps servers. Turn off Offline Mode to view the collection map?")
            }
        }
    }

    @ViewBuilder
    private var collectionMapStage: some View {
        let radius: CGFloat = 13
        let borderOpacity: Double = colorScheme == .dark ? 0.14 : 0.08

        if isOfflineMode {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    Image(systemName: "map")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(hex: accentHex))
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("\(entries.count) \(entries.count == 1 ? "Location" : "Locations") (Offline Mode)")
                            .font(CurioAddressTypography.captionSemibold)
                        Text("Turn off Offline Mode to render live collection map tiles.")
                            .font(CurioAddressTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    Button("Load Map") {
                        showOfflineUnlockAlert = true
                    }
                    .font(CurioAddressTypography.captionSemibold)
                    .buttonStyle(.bordered)
                    .tint(Color(hex: accentHex))
                    .controlSize(.small)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(entries.prefix(12)) { item in
                            Button {
                                onSelectDocument(item.documentID)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "mappin")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Color(hex: accentHex))
                                    Text(item.documentTitle)
                                        .font(CurioAddressTypography.caption)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 20)
            }
            .padding(12)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.035),
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 1)
            )
        } else {
            let plotted = plottedEntries
            ZStack(alignment: .topTrailing) {
                Map(position: $cameraPosition, interactionModes: .all, selection: $mapSelectedEntryID) {
                    ForEach(plotted, id: \.entry.id) { pair in
                        let isSelected = (pair.entry.documentID == selectedDocumentID) || (mapSelectedEntryID == pair.entry.id)
                        Annotation(pair.entry.documentTitle, coordinate: pair.coordinate) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: isSelected ? 25 : 21, weight: .bold))
                                .foregroundStyle(
                                    isSelected ? Color.orange : Color(hex: accentHex),
                                    Color.white
                                )
                                .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
                                .padding(4)
                                .contentShape(Circle())
                                .onTapGesture {
                                    mapSelectedEntryID = pair.entry.id
                                    onSelectDocument(pair.entry.documentID)
                                }
                                .accessibilityElement()
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel("Open \(pair.entry.documentTitle)")
                        }
                        .tag(pair.entry.id)
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .frame(height: mapCardHeight)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 1)
                )
                .onChange(of: mapSelectedEntryID) { _, selectedID in
                    guard let selectedID,
                          let match = plotted.first(where: { $0.entry.id == selectedID }) else { return }
                    onSelectDocument(match.entry.documentID)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        if mapSelectedEntryID == selectedID {
                            mapSelectedEntryID = nil
                        }
                    }
                }
                .onAppear {
                    fitCameraToPins()
                }

                if let onOpenFullMap {
                    Button {
                        onOpenFullMap()
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.primary)
                            .frame(width: 28, height: 28)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .help("Show Full Collection Map")
                    .accessibilityLabel("Open full collection map")
                }
            }
        }
    }

    private func fitCameraToPins() {
        let coords = plottedEntries.map(\.coordinate)
        guard !coords.isEmpty else { return }
        cameraPosition = .region(CurioCollectionMapResolver.regionFitting(coords))
    }

    private func geocodeUncachedEntriesIfNeeded() async {
        guard !isOfflineMode else { return }
        for entry in entries where !entry.addressValue.hasValidCoordinates {
            if resolvedCoordsByEntryID[entry.id] != nil { continue }
            let query = entry.addressValue.geocodingQueryString
            guard !query.isEmpty else { continue }
            if let found = await CurioAddressGeocoderCache.shared.geocode(query) {
                resolvedCoordsByEntryID[entry.id] = found.clCoordinate
                onPersistResolvedCoordinates?(entry.documentID, entry.fieldID, found.latitude, found.longitude)
            }
        }
        fitCameraToPins()
    }
}

// MARK: - 4. Expanded Full-Screen / Modal Collection Map Sheet (Native Platform Toolbar & Keyboard-Accessible Cards)

public struct CurioCollectionFullMapSheet: View {
    public let collectionName: String
    public let accentHex: String
    public let entries: [CurioCollectionPinEntry]
    public var onSelectDocument: (UUID) -> Void
    public var onPersistResolvedCoordinates: ((UUID, UUID, Double, Double) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOfflineMode: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled
    @State private var resolvedCoordsByEntryID: [String: CLLocationCoordinate2D] = [:]
    @State private var focusedEntryID: String?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var showOfflineUnlockAlert: Bool = false

    public init(
        collectionName: String,
        accentHex: String,
        entries: [CurioCollectionPinEntry],
        onSelectDocument: @escaping (UUID) -> Void,
        onPersistResolvedCoordinates: ((UUID, UUID, Double, Double) -> Void)? = nil
    ) {
        self.collectionName = collectionName
        self.accentHex = accentHex
        self.entries = entries
        self.onSelectDocument = onSelectDocument
        self.onPersistResolvedCoordinates = onPersistResolvedCoordinates
    }

    private var plottedEntries: [(entry: CurioCollectionPinEntry, coordinate: CLLocationCoordinate2D)] {
        entries.compactMap { entry in
            if entry.addressValue.hasValidCoordinates,
               let lat = entry.addressValue.latitude,
               let lon = entry.addressValue.longitude {
                return (entry, CLLocationCoordinate2D(latitude: lat, longitude: lon))
            }
            if let cached = resolvedCoordsByEntryID[entry.id] {
                return (entry, cached)
            }
            return nil
        }
    }

    public var body: some View {
        Group {
            #if os(macOS)
            VStack(spacing: 0) {
                macSheetHeader
                Divider()
                sheetMainBody
            }
            .frame(minWidth: 680, idealWidth: 760, minHeight: 500, idealHeight: 560)
            #else
            NavigationStack {
                sheetMainBody
                    .navigationTitle("\(collectionName) Map")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if !plottedEntries.isEmpty && !isOfflineMode {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Fit All") {
                                    fitAllPins()
                                }
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "xmark")
                                    .fontWeight(.semibold)
                            }
                            .accessibilityLabel("Done")
                        }
                    }
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .curioOfflineModeDidChange)) { _ in
            isOfflineMode = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        }
        .task(id: "\(entries.map(\.id).joined(separator: ","))|\(isOfflineMode)") {
            guard !isOfflineMode else { return }
            for entry in entries where !entry.addressValue.hasValidCoordinates {
                let q = entry.addressValue.geocodingQueryString
                guard !q.isEmpty else { continue }
                if let found = await CurioAddressGeocoderCache.shared.geocode(q) {
                    resolvedCoordsByEntryID[entry.id] = found.clCoordinate
                    onPersistResolvedCoordinates?(entry.documentID, entry.fieldID, found.latitude, found.longitude)
                }
            }
            fitAllPins()
        }
        .alert("Offline Mode Is On", isPresented: $showOfflineUnlockAlert) {
            Button("Keep Offline", role: .cancel) {}
            Button("Turn Off Offline Mode & Load Map") {
                CurioPrivacyPolicy.shared.isOfflineModeEnabled = false
                isOfflineMode = false
            }
        } message: {
            Text("Loading Apple Maps tiles and geocoding addresses connects to Apple Maps servers.")
        }
    }

    #if os(macOS)
    private var macSheetHeader: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.bordered)
            .clipShape(Circle())
            .help("Close")
            .accessibilityLabel("Close")
            .keyboardShortcut(.cancelAction)

            Image(systemName: "map.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(hex: accentHex))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(collectionName) Map")
                    .font(.system(size: 15, weight: .semibold))
                Text("\(entries.count) \(entries.count == 1 ? "location" : "locations")")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            Spacer()
            if !plottedEntries.isEmpty && !isOfflineMode {
                Button("Fit All") {
                    fitAllPins()
                }
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
    #endif

    @ViewBuilder
    private var sheetMainBody: some View {
        VStack(spacing: 0) {
            if entries.isEmpty {
                ContentUnavailableView(
                    "No Addresses Yet",
                    systemImage: "mappin.slash",
                    description: Text("Add values to an Address / Map field in \(collectionName) to plot them here.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isOfflineMode {
                ContentUnavailableView {
                    Label("Offline Mode Is Active", systemImage: "map")
                } description: {
                    Text("Curio pauses Apple Maps tile loading and geocoding while Offline Mode is enabled.")
                } actions: {
                    Button("Turn Off Offline Mode & Load Map") {
                        showOfflineUnlockAlert = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(hex: accentHex))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Map(position: $cameraPosition, interactionModes: .all, selection: $focusedEntryID) {
                    ForEach(plottedEntries, id: \.entry.id) { pair in
                        let isFocused = (focusedEntryID == pair.entry.id)
                        Annotation(pair.entry.documentTitle, coordinate: pair.coordinate) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: isFocused ? 28 : 22, weight: .bold))
                                .foregroundStyle(
                                    isFocused ? Color.orange : Color(hex: accentHex),
                                    Color.white
                                )
                                .shadow(color: .black.opacity(0.26), radius: 3, y: 1.5)
                                .padding(4)
                                .contentShape(Circle())
                                .onTapGesture {
                                    focusedEntryID = pair.entry.id
                                    onSelectDocument(pair.entry.documentID)
                                    dismiss()
                                }
                                .accessibilityElement()
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel("Open \(pair.entry.documentTitle)")
                        }
                        .tag(pair.entry.id)
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: focusedEntryID) { _, selectedID in
                    guard let selectedID,
                          let match = plottedEntries.first(where: { $0.entry.id == selectedID }) else { return }
                    onSelectDocument(match.entry.documentID)
                    dismiss()
                }
                .onAppear {
                    fitAllPins()
                }
            }

            if !entries.isEmpty {
                Divider()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(entries) { entry in
                            let isFocused = (focusedEntryID == entry.id)
                            HStack(alignment: .center, spacing: 8) {
                                Button {
                                    focusedEntryID = entry.id
                                    focusCamera(on: entry)
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.documentTitle)
                                            .font(CurioAddressTypography.body(emphasized: true))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(entry.addressValue.singleLineSummary)
                                            .font(CurioAddressTypography.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Focus map on \(entry.documentTitle)")

                                Button {
                                    onSelectDocument(entry.documentID)
                                    dismiss()
                                } label: {
                                    Image(systemName: "arrow.up.forward.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(Color(hex: accentHex))
                                }
                                .buttonStyle(.plain)
                                .help("Open \(entry.documentTitle)")
                                .accessibilityLabel("Open \(entry.documentTitle)")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(width: 248, alignment: .leading)
                            .background(
                                Color.primary.opacity(isFocused ? 0.12 : (colorScheme == .dark ? 0.07 : 0.045)),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        isFocused ? Color(hex: accentHex).opacity(0.6) : Color.clear,
                                        lineWidth: 1.5
                                    )
                            )
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
                .curioSmoothScrollFade(axes: .horizontal, fadeLength: 24)
            }
        }
    }

    private func fitAllPins() {
        let coords = plottedEntries.map(\.coordinate)
        guard !coords.isEmpty else { return }
        if reduceMotion {
            cameraPosition = .region(CurioCollectionMapResolver.regionFitting(coords))
        } else {
            withAnimation(.snappy(duration: 0.25, extraBounce: 0)) {
                cameraPosition = .region(CurioCollectionMapResolver.regionFitting(coords))
            }
        }
    }

    private func focusCamera(on entry: CurioCollectionPinEntry) {
        if let pair = plottedEntries.first(where: { $0.entry.id == entry.id }) {
            let region = MKCoordinateRegion(
                center: pair.coordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
            )
            if reduceMotion {
                cameraPosition = .region(region)
            } else {
                withAnimation(.snappy(duration: 0.25, extraBounce: 0)) {
                    cameraPosition = .region(region)
                }
            }
        }
    }
}

// MARK: - 5. Non-Interactive Gallery & Board Card Map Preview Stage (`CollectionCardPreviewMode.mapPreview` & Auto Fallback)

public struct CurioCardMapPreviewStage: View {
    public let addressValue: AddressFieldValue
    public let accentHex: String
    public let stageSize: CGSize
    public let reservesBottomOverlaySpace: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var isOfflineMode: Bool = CurioPrivacyPolicy.shared.isOfflineModeEnabled
    @State private var resolvedCoord: CurioAddressGeocoderCache.ResolvedCoordinate?

    public init(
        addressValue: AddressFieldValue,
        accentHex: String,
        stageSize: CGSize,
        reservesBottomOverlaySpace: Bool = false
    ) {
        self.addressValue = addressValue
        self.accentHex = accentHex
        self.stageSize = stageSize
        self.reservesBottomOverlaySpace = reservesBottomOverlaySpace
    }

    private var activeCoordinate: CLLocationCoordinate2D? {
        if addressValue.hasValidCoordinates,
           let lat = addressValue.latitude,
           let lon = addressValue.longitude {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        if let resolvedCoord {
            return resolvedCoord.clCoordinate
        }
        return CurioAddressGeocoderCache.shared.cachedCoordinate(for: addressValue.geocodingQueryString)?.clCoordinate
    }

    public var body: some View {
        let w = max(1, stageSize.width)
        let h = max(1, stageSize.height)
        let accent = Color(hex: accentHex)

        ZStack {
            if !isOfflineMode, let coord = activeCoordinate {
                let adjustedCenter = CLLocationCoordinate2D(
                    latitude: reservesBottomOverlaySpace ? (coord.latitude - 0.0022) : coord.latitude,
                    longitude: coord.longitude
                )
                let region = MKCoordinateRegion(
                    center: adjustedCenter,
                    span: MKCoordinateSpan(latitudeDelta: 0.014, longitudeDelta: 0.014)
                )
                Map(position: .constant(.region(region)), interactionModes: []) {
                    Annotation("", coordinate: coord) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(accent, Color.white)
                            .shadow(color: .black.opacity(0.24), radius: 2.5, y: 1)
                    }
                }
                .mapStyle(.standard(elevation: .flat))
                .allowsHitTesting(false)
            } else {
                LinearGradient(
                    colors: [
                        accent.opacity(colorScheme == .dark ? 0.22 : 0.14),
                        accent.opacity(colorScheme == .dark ? 0.08 : 0.05)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                VStack(spacing: 5) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(accent)

                    let summary = addressValue.label ?? addressValue.singleLineSummary
                    if !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 10)
                    }
                }
                .padding(.bottom, reservesBottomOverlaySpace ? 32 : 0)
            }
        }
        .frame(width: w, height: h)
        .clipped()
        .onReceive(NotificationCenter.default.publisher(for: .curioOfflineModeDidChange)) { _ in
            isOfflineMode = CurioPrivacyPolicy.shared.isOfflineModeEnabled
        }
        .task(id: "\(addressValue.geocodingQueryString)|\(addressValue.hasValidCoordinates)|\(isOfflineMode)") {
            guard !addressValue.hasValidCoordinates, !isOfflineMode else { return }
            let query = addressValue.geocodingQueryString
            guard !query.isEmpty else { return }
            if let cached = CurioAddressGeocoderCache.shared.cachedCoordinate(for: query) {
                resolvedCoord = cached
                return
            }
            if !CurioAddressGeocoderCache.shared.didFailPreviously(query),
               let found = await CurioAddressGeocoderCache.shared.geocode(query) {
                resolvedCoord = found
            }
        }
    }
}
