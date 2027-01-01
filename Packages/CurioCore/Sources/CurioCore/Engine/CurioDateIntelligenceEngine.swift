import Foundation
#if canImport(UserNotifications)
@preconcurrency import UserNotifications
#endif
#if canImport(EventKit)
@preconcurrency import EventKit
#endif

// MARK: - Submode & Urgency Classification

/// Submode inside a Collection's `.calendar` inline view (`Month` grid vs chronological `Timeline` agenda).
public enum CurioCalendarSubmode: String, Codable, CaseIterable, Sendable, Identifiable {
    case monthGrid
    case timeline

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .monthGrid: return "Month"
        case .timeline: return "Timeline"
        }
    }

    public var symbolName: String {
        switch self {
        case .monthGrid: return "calendar"
        case .timeline: return "list.bullet.below.rectangle"
        }
    }
}

/// Urgency tier for an item date relative to a reference `now` date.
public enum CurioDateUrgency: String, Codable, CaseIterable, Sendable, Identifiable {
    case overdue
    case today
    case upcomingSoon
    case scheduled
    case past

    public var id: String { rawValue }

    public var sectionTitle: String {
        switch self {
        case .overdue: return "Overdue"
        case .today: return "Today"
        case .upcomingSoon: return "Next 7 Days"
        case .scheduled: return "Upcoming"
        case .past: return "Earlier"
        }
    }

    public var accentHex: String {
        switch self {
        case .overdue: return "#FF3B30"
        case .today: return "#FF9500"
        case .upcomingSoon: return "#007AFF"
        case .scheduled: return "#34C759"
        case .past: return "#8E8E93"
        }
    }

    public var symbolName: String {
        switch self {
        case .overdue: return "exclamationmark.circle.fill"
        case .today: return "sun.max.fill"
        case .upcomingSoon: return "clock.badge.exclamationmark"
        case .scheduled: return "calendar.badge.clock"
        case .past: return "clock.arrow.circlepath"
        }
    }
}

// MARK: - Resolved Calendar & Timeline Event Models

/// Synthetic fallback field UUID used when a collection has no custom `.date` fields yet (`Created Date`).
public enum CurioDateFieldSentinel {
    public static let createdAtFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DA7E000001")!
    public static let updatedAtFieldID = UUID(uuidString: "00000000-0000-0000-0000-C0DA7E000002")!
}

/// A resolved date occurrence for a document inside Calendar / Timeline view or notification scheduling.
public struct CurioCalendarEventItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let documentID: UUID
    public let collectionID: UUID
    public let collectionName: String
    public let documentTitle: String
    public let documentSubtitle: String?
    public let fieldID: UUID
    public let fieldName: String
    public let targetDate: Date
    public let isSyntheticTimestamp: Bool
    public let alertEnabled: Bool
    public let leadOffset: DateAlertLeadOffset
    public let repeatRule: DateAlertRepeatRule
    public let urgency: CurioDateUrgency
    public let dayDeltaFromToday: Int
    public let relativeBadgeText: String

    public init(
        documentID: UUID,
        collectionID: UUID,
        collectionName: String,
        documentTitle: String,
        documentSubtitle: String?,
        fieldID: UUID,
        fieldName: String,
        targetDate: Date,
        isSyntheticTimestamp: Bool,
        alertEnabled: Bool,
        leadOffset: DateAlertLeadOffset,
        repeatRule: DateAlertRepeatRule,
        urgency: CurioDateUrgency,
        dayDeltaFromToday: Int,
        relativeBadgeText: String
    ) {
        self.id = "\(collectionID.uuidString).\(documentID.uuidString).\(fieldID.uuidString)"
        self.documentID = documentID
        self.collectionID = collectionID
        self.collectionName = collectionName
        self.documentTitle = documentTitle
        self.documentSubtitle = documentSubtitle
        self.fieldID = fieldID
        self.fieldName = fieldName
        self.targetDate = targetDate
        self.isSyntheticTimestamp = isSyntheticTimestamp
        self.alertEnabled = alertEnabled
        self.leadOffset = leadOffset
        self.repeatRule = repeatRule
        self.urgency = urgency
        self.dayDeltaFromToday = dayDeltaFromToday
        self.relativeBadgeText = relativeBadgeText
    }

    public var deepLinkURL: URL {
        URL(string: "curio://open-document?id=\(documentID.uuidString)")!
    }

    public var reminderTitle: String {
        "\(fieldName): \(documentTitle)"
    }
}

/// One cell in a 6x7 (42-day) Calendar month grid.
public struct CurioCalendarDayCell: Identifiable, Hashable, Sendable {
    public let id: String
    public let date: Date
    public let dayNumber: Int
    public let isCurrentMonth: Bool
    public let isToday: Bool
    public let events: [CurioCalendarEventItem]

    public init(
        id: String,
        date: Date,
        dayNumber: Int,
        isCurrentMonth: Bool,
        isToday: Bool,
        events: [CurioCalendarEventItem]
    ) {
        self.id = id
        self.date = date
        self.dayNumber = dayNumber
        self.isCurrentMonth = isCurrentMonth
        self.isToday = isToday
        self.events = events
    }
}

/// Chronological bucket in Timeline / Agenda submode.
public struct CurioTimelineSection: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let symbolName: String
    public let accentHex: String
    public let events: [CurioCalendarEventItem]

    public init(
        id: String,
        title: String,
        symbolName: String,
        accentHex: String,
        events: [CurioCalendarEventItem]
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.events = events
    }
}

// MARK: - Pure Date Intelligence Engine

public enum CurioDateIntelligenceEngine {
    private static let deadlineKeywords: [String] = [
        "expir", "warranty", "renew", "due", "deadline", "return", "remind", "next", "bill"
    ]

    /// All custom `.date` fields defined on a collection, sorted by `sortOrder`.
    public static func customDateFields(in fields: [FieldDefinition]) -> [FieldDefinition] {
        fields
            .filter { $0.kind == .date }
            .sorted {
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
    }

    /// Smart default `.date` field for a collection (`overrideFieldID` -> alert-enabled field -> deadline keyword -> first `.date` field -> `nil`).
    public static func preferredDateField(
        in fields: [FieldDefinition],
        overrideFieldID: UUID? = nil
    ) -> FieldDefinition? {
        let dateFields = customDateFields(in: fields)
        if let overrideFieldID, let match = dateFields.first(where: { $0.id == overrideFieldID }) {
            return match
        }
        if let alerted = dateFields.first(where: { $0.configuration.dateAlertEnabled }) {
            return alerted
        }
        if let deadlineField = dateFields.first(where: { field in
            let lower = field.name.lowercased()
            return deadlineKeywords.contains(where: { lower.contains($0) })
        }) {
            return deadlineField
        }
        return dateFields.first
    }

    /// Computes urgency and human-readable badge text for a date relative to `referenceDate`.
    public static func classifyDate(
        _ targetDate: Date,
        isDeadlineOrAlertField: Bool,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (urgency: CurioDateUrgency, dayDelta: Int, badgeText: String) {
        let startToday = calendar.startOfDay(for: referenceDate)
        let startTarget = calendar.startOfDay(for: targetDate)
        let delta = calendar.dateComponents([.day], from: startToday, to: startTarget).day ?? 0

        if delta == 0 {
            return (.today, 0, "Today")
        } else if delta < 0 {
            let daysAgo = abs(delta)
            if isDeadlineOrAlertField {
                let text = daysAgo == 1 ? "1d overdue" : "\(daysAgo)d overdue"
                return (.overdue, delta, text)
            } else {
                let text = daysAgo == 1 ? "Yesterday" : "\(daysAgo)d ago"
                return (.past, delta, text)
            }
        } else if delta <= 7 {
            let text = delta == 1 ? "Tomorrow" : "In \(delta)d"
            return (.upcomingSoon, delta, text)
        } else {
            let text = delta <= 60 ? "In \(delta)d" : formattedShortDate(targetDate, calendar: calendar)
            return (.scheduled, delta, text)
        }
    }

    /// Projects a repeating date (`.monthly` or `.yearly`) forward so its effective occurrence is on or after `referenceDate`'s start of day.
    public static func effectiveProjectedDate(
        baseDate: Date,
        repeatRule: DateAlertRepeatRule,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        guard repeatRule != .none else { return baseDate }
        let startToday = calendar.startOfDay(for: referenceDate)
        var candidate = baseDate
        var guardCounter = 0
        while calendar.startOfDay(for: candidate) < startToday && guardCounter < 240 {
            guardCounter += 1
            let component: Calendar.Component = (repeatRule == .monthly) ? .month : .year
            guard let advanced = calendar.date(byAdding: component, value: 1, to: candidate) else {
                break
            }
            candidate = advanced
        }
        return candidate
    }

    /// Resolves `CurioCalendarEventItem`s for a collection's visible documents.
    /// When `selectedFieldID == nil` and `includeAllDateFields == true`, emits occurrences for every `.date` field on each item;
    /// when a collection has zero custom `.date` fields, falls back gracefully to `createdAt` (or `updatedAt` when `selectedFieldID == updatedAtFieldID`).
    public static func resolveEvents(
        documents: [DocumentRecord],
        collection: CollectionSchema,
        fields: [FieldDefinition],
        selectedFieldID: UUID? = nil,
        includeAllDateFields: Bool = false,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [CurioCalendarEventItem] {
        let titleField = fields.first(where: { $0.isPrimaryTitle })
            ?? fields.first(where: { $0.kind == .text })
        let subtitleField = fields.first(where: { $0.isSubtitle && $0.id != titleField?.id })
        let dateFields = customDateFields(in: fields)

        let activeDateFields: [FieldDefinition]
        if let selectedFieldID,
           selectedFieldID != CurioDateFieldSentinel.createdAtFieldID,
           selectedFieldID != CurioDateFieldSentinel.updatedAtFieldID,
           let matched = dateFields.first(where: { $0.id == selectedFieldID }) {
            activeDateFields = [matched]
        } else if includeAllDateFields && !dateFields.isEmpty {
            activeDateFields = dateFields
        } else if let pref = preferredDateField(in: fields) {
            activeDateFields = [pref]
        } else {
            activeDateFields = []
        }

        let useUpdatedFallback = (selectedFieldID == CurioDateFieldSentinel.updatedAtFieldID)
        let useCreatedFallback = activeDateFields.isEmpty || (selectedFieldID == CurioDateFieldSentinel.createdAtFieldID)

        var items: [CurioCalendarEventItem] = []
        items.reserveCapacity(documents.count)

        for doc in documents {
            let docTitle = resolvedDocumentTitle(doc, titleField: titleField)
            let docSubtitle = resolvedDocumentSubtitle(doc, subtitleField: subtitleField)

            if useUpdatedFallback || (useCreatedFallback && activeDateFields.isEmpty) {
                let rawDate = useUpdatedFallback ? doc.updatedAt : doc.createdAt
                let fID = useUpdatedFallback ? CurioDateFieldSentinel.updatedAtFieldID : CurioDateFieldSentinel.createdAtFieldID
                let fName = useUpdatedFallback ? "Updated" : "Created"
                let cls = classifyDate(rawDate, isDeadlineOrAlertField: false, referenceDate: referenceDate, calendar: calendar)
                items.append(
                    CurioCalendarEventItem(
                        documentID: doc.id,
                        collectionID: collection.id,
                        collectionName: collection.name,
                        documentTitle: docTitle,
                        documentSubtitle: docSubtitle,
                        fieldID: fID,
                        fieldName: fName,
                        targetDate: rawDate,
                        isSyntheticTimestamp: true,
                        alertEnabled: false,
                        leadOffset: .sameDay,
                        repeatRule: .none,
                        urgency: cls.urgency,
                        dayDeltaFromToday: cls.dayDelta,
                        relativeBadgeText: cls.badgeText
                    )
                )
                continue
            }

            for field in activeDateFields {
                guard let val = doc.values[field.id], case .date(let rawDate) = val else {
                    continue
                }
                let projected = effectiveProjectedDate(
                    baseDate: rawDate,
                    repeatRule: field.configuration.dateAlertRepeatRule,
                    referenceDate: referenceDate,
                    calendar: calendar
                )
                let lowerName = field.name.lowercased()
                let isDeadline = field.configuration.dateAlertEnabled
                    || deadlineKeywords.contains(where: { lowerName.contains($0) })
                let cls = classifyDate(
                    projected,
                    isDeadlineOrAlertField: isDeadline,
                    referenceDate: referenceDate,
                    calendar: calendar
                )
                items.append(
                    CurioCalendarEventItem(
                        documentID: doc.id,
                        collectionID: collection.id,
                        collectionName: collection.name,
                        documentTitle: docTitle,
                        documentSubtitle: docSubtitle,
                        fieldID: field.id,
                        fieldName: field.name,
                        targetDate: projected,
                        isSyntheticTimestamp: false,
                        alertEnabled: field.configuration.dateAlertEnabled,
                        leadOffset: field.configuration.dateAlertLeadOffset,
                        repeatRule: field.configuration.dateAlertRepeatRule,
                        urgency: cls.urgency,
                        dayDeltaFromToday: cls.dayDelta,
                        relativeBadgeText: cls.badgeText
                    )
                )
            }
        }

        return items.sorted {
            if $0.targetDate != $1.targetDate { return $0.targetDate < $1.targetDate }
            return $0.documentTitle.localizedCaseInsensitiveCompare($1.documentTitle) == .orderedAscending
        }
    }

    /// Builds a 42-cell (6-week x 7-day) Calendar month matrix aligned to `calendar.firstWeekday`.
    public static func buildMonthGrid(
        monthAnchor: Date,
        events: [CurioCalendarEventItem],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [CurioCalendarDayCell] {
        let comps = calendar.dateComponents([.year, .month], from: monthAnchor)
        let firstOfMonth = calendar.date(from: comps) ?? calendar.startOfDay(for: monthAnchor)
        let weekdayOfFirst = calendar.component(.weekday, from: firstOfMonth)
        let leadingOffset = (weekdayOfFirst - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -leadingOffset, to: firstOfMonth) ?? firstOfMonth
        let anchorMonth = calendar.component(.month, from: firstOfMonth)
        let anchorYear = calendar.component(.year, from: firstOfMonth)
        let todayStart = calendar.startOfDay(for: referenceDate)

        var eventsByDayKey: [String: [CurioCalendarEventItem]] = [:]
        for event in events {
            let key = dayStorageKey(for: event.targetDate, calendar: calendar)
            eventsByDayKey[key, default: []].append(event)
        }

        var cells: [CurioCalendarDayCell] = []
        cells.reserveCapacity(42)

        for offset in 0..<42 {
            let cellDate = calendar.date(byAdding: .day, value: offset, to: gridStart) ?? gridStart
            let dayStart = calendar.startOfDay(for: cellDate)
            let dayNum = calendar.component(.day, from: dayStart)
            let cellMonth = calendar.component(.month, from: dayStart)
            let cellYear = calendar.component(.year, from: dayStart)
            let key = dayStorageKey(for: dayStart, calendar: calendar)
            cells.append(
                CurioCalendarDayCell(
                    id: key,
                    date: dayStart,
                    dayNumber: dayNum,
                    isCurrentMonth: cellMonth == anchorMonth && cellYear == anchorYear,
                    isToday: dayStart == todayStart,
                    events: eventsByDayKey[key] ?? []
                )
            )
        }

        return cells
    }

    /// Locale-respecting ordered weekday short headers (`Sun`, `Mon`, ... or `Mon`, `Tue`, ...).
    public static func orderedWeekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"] }
        let startIndex = max(0, min(6, calendar.firstWeekday - 1))
        return Array(symbols[startIndex...]) + Array(symbols[..<startIndex])
    }

    /// Groups resolved events into clean chronological Timeline / Agenda sections.
    public static func buildTimelineSections(
        events: [CurioCalendarEventItem],
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> [CurioTimelineSection] {
        var overdue: [CurioCalendarEventItem] = []
        var today: [CurioCalendarEventItem] = []
        var next7: [CurioCalendarEventItem] = []
        var next30: [CurioCalendarEventItem] = []
        var later: [CurioCalendarEventItem] = []
        var past: [CurioCalendarEventItem] = []

        for event in events {
            switch event.urgency {
            case .overdue:
                overdue.append(event)
            case .today:
                today.append(event)
            case .upcomingSoon:
                next7.append(event)
            case .scheduled:
                if event.dayDeltaFromToday <= 30 {
                    next30.append(event)
                } else {
                    later.append(event)
                }
            case .past:
                past.append(event)
            }
        }

        var sections: [CurioTimelineSection] = []
        if !overdue.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "overdue",
                    title: "Overdue",
                    symbolName: CurioDateUrgency.overdue.symbolName,
                    accentHex: CurioDateUrgency.overdue.accentHex,
                    events: overdue.sorted { $0.targetDate < $1.targetDate }
                )
            )
        }
        if !today.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "today",
                    title: "Today",
                    symbolName: CurioDateUrgency.today.symbolName,
                    accentHex: CurioDateUrgency.today.accentHex,
                    events: today
                )
            )
        }
        if !next7.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "next7",
                    title: "Next 7 Days",
                    symbolName: CurioDateUrgency.upcomingSoon.symbolName,
                    accentHex: CurioDateUrgency.upcomingSoon.accentHex,
                    events: next7
                )
            )
        }
        if !next30.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "next30",
                    title: "Next 30 Days",
                    symbolName: "calendar",
                    accentHex: "#5856D6",
                    events: next30
                )
            )
        }
        if !later.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "later",
                    title: "Later",
                    symbolName: CurioDateUrgency.scheduled.symbolName,
                    accentHex: CurioDateUrgency.scheduled.accentHex,
                    events: later
                )
            )
        }
        if !past.isEmpty {
            sections.append(
                CurioTimelineSection(
                    id: "earlier",
                    title: "Earlier",
                    symbolName: CurioDateUrgency.past.symbolName,
                    accentHex: CurioDateUrgency.past.accentHex,
                    events: past.sorted { $0.targetDate > $1.targetDate }
                )
            )
        }
        return sections
    }

    public static func dayStorageKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    fileprivate static let dateFormatterLock = NSLock()
    private static let mediumDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
    fileprivate static let icsUTCFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f
    }()
    fileprivate static let icsDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private static func formattedShortDate(_ date: Date, calendar: Calendar) -> String {
        dateFormatterLock.lock()
        defer { dateFormatterLock.unlock() }
        if mediumDateFormatter.calendar != calendar {
            mediumDateFormatter.calendar = calendar
        }
        return mediumDateFormatter.string(from: date)
    }

    private static func resolvedDocumentTitle(_ doc: DocumentRecord, titleField: FieldDefinition?) -> String {
        if let tf = titleField, let val = doc.values[tf.id] {
            let text = val.formatted(for: tf).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        for (_, val) in doc.values {
            if case .text(let s) = val {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return "Untitled"
    }

    private static func resolvedDocumentSubtitle(_ doc: DocumentRecord, subtitleField: FieldDefinition?) -> String? {
        guard let sf = subtitleField, let val = doc.values[sf.id] else { return nil }
        let trimmed = val.formatted(for: sf).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 100% On-Device Local Date Notification Reconciler (`UNUserNotificationCenter`)

/// Value-type blueprint for an on-device local notification (`SEC-20`: never scheduled for encrypted collections).
public struct CurioPlannedDateNotification: Identifiable, Equatable, Sendable {
    public let identifier: String
    public let collectionID: UUID
    public let documentID: UUID
    public let fieldID: UUID
    public let title: String
    public let body: String
    public let fireDate: Date
    public let triggerComponents: DateComponents
    public let repeats: Bool
    public let deepLinkURLString: String

    public var id: String { identifier }
}

/// Testable abstraction over `UNUserNotificationCenter` so tests verify exact schedules without OS dialogs.
public protocol CurioLocalNotificationCenterProtocol: Sendable {
    func requestAlertAuthorizationIfNeeded() async -> Bool
    func pendingCurioDateAlertIdentifiers() async -> [String]
    func removePendingRequests(withIdentifiers identifiers: [String]) async
    func schedule(_ notification: CurioPlannedDateNotification) async throws
}

#if canImport(UserNotifications)
public struct SystemCurioLocalNotificationCenter: CurioLocalNotificationCenterProtocol {
    public init() {}

    private var availableCenter: UNUserNotificationCenter? {
        // Avoid crashing in `swift test` / xctest CLI runners that lack a `.app` bundle identifier
        guard Bundle.main.bundleIdentifier != nil,
              Bundle.main.bundlePath.hasSuffix(".app") else {
            return nil
        }
        return UNUserNotificationCenter.current()
    }

    public func requestAlertAuthorizationIfNeeded() async -> Bool {
        guard let center = availableCenter else { return false }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    public func pendingCurioDateAlertIdentifiers() async -> [String] {
        guard let center = availableCenter else { return [] }
        let pending = await center.pendingNotificationRequests()
        return pending
            .map(\.identifier)
            .filter { $0.hasPrefix(CurioLocalDateNotificationManager.identifierPrefix) }
    }

    public func removePendingRequests(withIdentifiers identifiers: [String]) async {
        guard !identifiers.isEmpty, let center = availableCenter else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    public func schedule(_ notification: CurioPlannedDateNotification) async throws {
        guard let center = availableCenter else { return }
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.userInfo = [
            "curioDeepLink": notification.deepLinkURLString,
            "collectionID": notification.collectionID.uuidString,
            "documentID": notification.documentID.uuidString,
            "fieldID": notification.fieldID.uuidString
        ]
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: notification.triggerComponents,
            repeats: notification.repeats
        )
        let request = UNNotificationRequest(
            identifier: notification.identifier,
            content: content,
            trigger: trigger
        )
        try await center.add(request)
    }
}
#endif

public enum CurioLocalDateNotificationManager {
    public static let identifierPrefix = "curio.dateAlert."
    /// Capped cleanly below Apple's 64-pending-local-notification per-app limit.
    public static let maxPendingNotifications = 48

    /// Computes deterministic, priority-ordered on-device notifications across unlocked, non-encrypted collections.
    /// `SEC-20` invariant: Encrypted/biometric-protected collections (`collection.isLocked`) are strictly excluded so OS Notification Center never leaks protected titles or dates.
    public static func planNotifications(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]],
        referenceDate: Date = Date(),
        defaultAlertHour: Int = 9,
        defaultAlertMinute: Int = 0,
        calendar: Calendar = .current
    ) -> [CurioPlannedDateNotification] {
        var candidates: [CurioPlannedDateNotification] = []

        for collection in collections {
            // SEC-20: Never schedule OS Notification Center banners for encrypted / locked vault collections.
            guard !collection.isLocked, !collection.containerKind.isNoteContainer else {
                continue
            }
            let colFields = fieldsByCollection[collection.id] ?? []
            let alertDateFields = colFields.filter {
                $0.kind == .date && $0.configuration.dateAlertEnabled
            }
            guard !alertDateFields.isEmpty else { continue }

            let docs = documentsByCollection[collection.id] ?? []
            let titleField = colFields.first(where: { $0.isPrimaryTitle })
                ?? colFields.first(where: { $0.kind == .text })

            for doc in docs {
                let docTitle: String = {
                    if let tf = titleField, let val = doc.values[tf.id] {
                        let s = val.formatted(for: tf).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !s.isEmpty { return s }
                    }
                    return "Untitled"
                }()

                for field in alertDateFields {
                    guard let val = doc.values[field.id], case .date(let rawDate) = val else {
                        continue
                    }
                    let repeatRule = field.configuration.dateAlertRepeatRule
                    let leadOffset = field.configuration.dateAlertLeadOffset

                    let projectedTarget = CurioDateIntelligenceEngine.effectiveProjectedDate(
                        baseDate: rawDate,
                        repeatRule: repeatRule,
                        referenceDate: referenceDate,
                        calendar: calendar
                    )
                    let shiftedDay = calendar.date(
                        byAdding: .day,
                        value: leadOffset.dayOffset,
                        to: calendar.startOfDay(for: projectedTarget)
                    ) ?? projectedTarget

                    var fireComps = calendar.dateComponents([.year, .month, .day], from: shiftedDay)
                    fireComps.hour = defaultAlertHour
                    fireComps.minute = defaultAlertMinute
                    fireComps.second = 0

                    guard var fireDate = calendar.date(from: fireComps) else { continue }

                    // If lead-offset fire time is already in the past for a repeating rule, advance one cycle
                    if fireDate <= referenceDate && repeatRule != .none {
                        let comp: Calendar.Component = (repeatRule == .monthly) ? .month : .year
                        if let nextTarget = calendar.date(byAdding: comp, value: 1, to: projectedTarget),
                           let nextShifted = calendar.date(byAdding: .day, value: leadOffset.dayOffset, to: calendar.startOfDay(for: nextTarget)) {
                            var nextComps = calendar.dateComponents([.year, .month, .day], from: nextShifted)
                            nextComps.hour = defaultAlertHour
                            nextComps.minute = defaultAlertMinute
                            nextComps.second = 0
                            if let nextFire = calendar.date(from: nextComps) {
                                fireDate = nextFire
                                fireComps = nextComps
                            }
                        }
                    }

                    guard fireDate > referenceDate else { continue }

                    let triggerComponents: DateComponents
                    let repeats: Bool
                    switch repeatRule {
                    case .none:
                        triggerComponents = fireComps
                        repeats = false
                    case .monthly:
                        var c = DateComponents()
                        c.day = fireComps.day
                        c.hour = defaultAlertHour
                        c.minute = defaultAlertMinute
                        triggerComponents = c
                        repeats = true
                    case .yearly:
                        var c = DateComponents()
                        c.month = fireComps.month
                        c.day = fireComps.day
                        c.hour = defaultAlertHour
                        c.minute = defaultAlertMinute
                        triggerComponents = c
                        repeats = true
                    }

                    let dateFormatter = DateFormatter()
                    dateFormatter.calendar = calendar
                    dateFormatter.dateStyle = .medium
                    dateFormatter.timeStyle = .none
                    let formattedTarget = dateFormatter.string(from: projectedTarget)

                    let bodyText: String
                    if leadOffset == .sameDay {
                        bodyText = "\(docTitle) — \(field.name) is today (\(formattedTarget))."
                    } else {
                        bodyText = "\(docTitle) — \(field.name) on \(formattedTarget) (\(leadOffset.displayName.lowercased()))."
                    }

                    let identifier = "\(identifierPrefix)\(collection.id.uuidString).\(doc.id.uuidString).\(field.id.uuidString)"
                    candidates.append(
                        CurioPlannedDateNotification(
                            identifier: identifier,
                            collectionID: collection.id,
                            documentID: doc.id,
                            fieldID: field.id,
                            title: "\(collection.name): \(field.name)",
                            body: bodyText,
                            fireDate: fireDate,
                            triggerComponents: triggerComponents,
                            repeats: repeats,
                            deepLinkURLString: "curio://open-document?id=\(doc.id.uuidString)"
                        )
                    )
                }
            }
        }

        candidates.sort {
            if $0.fireDate != $1.fireDate { return $0.fireDate < $1.fireDate }
            return $0.identifier < $1.identifier
        }
        return Array(candidates.prefix(maxPendingNotifications))
    }

    /// Reconciles pending `curio.dateAlert.*` notifications on-device: removes stale/locked ones and schedules active ones.
    @discardableResult
    public static func reconcile(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]],
        center: any CurioLocalNotificationCenterProtocol,
        requestPermissionIfNeeded: Bool = true,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) async -> Int {
        let planned = planNotifications(
            collections: collections,
            fieldsByCollection: fieldsByCollection,
            documentsByCollection: documentsByCollection,
            referenceDate: referenceDate,
            calendar: calendar
        )
        let existingIDs = await center.pendingCurioDateAlertIdentifiers()

        if planned.isEmpty {
            if !existingIDs.isEmpty {
                await center.removePendingRequests(withIdentifiers: existingIDs)
            }
            return 0
        }

        if requestPermissionIfNeeded {
            let granted = await center.requestAlertAuthorizationIfNeeded()
            guard granted else {
                if !existingIDs.isEmpty {
                    await center.removePendingRequests(withIdentifiers: existingIDs)
                }
                return 0
            }
        }

        // Remove all previous Curio date alerts and write fresh deterministic top-48 set
        if !existingIDs.isEmpty {
            await center.removePendingRequests(withIdentifiers: existingIDs)
        }

        var scheduledCount = 0
        for item in planned {
            if (try? await center.schedule(item)) != nil {
                scheduledCount += 1
            }
        }
        return scheduledCount
    }
}

// MARK: - Opt-In Apple Reminders (`EventKit`) & `.ics` Calendar Export

public enum CurioRemindersExportError: LocalizedError, Sendable, Equatable {
    case encryptedCollectionProtected
    case permissionDenied
    case noDefaultRemindersList
    case eventKitUnavailable
    case saveFailed(String)

    public var errorDescription: String? {
        switch self {
        case .encryptedCollectionProtected:
            return "Protected vault collections cannot export unencrypted titles to Apple Reminders."
        case .permissionDenied:
            return "Reminders access was not granted. Enable Reminders access for Curio in System Settings > Privacy & Security > Reminders."
        case .noDefaultRemindersList:
            return "No default Apple Reminders list is configured on this device."
        case .eventKitUnavailable:
            return "Apple Reminders integration is unavailable in this environment."
        case .saveFailed(let detail):
            return "Could not save reminder: \(detail)"
        }
    }
}

public enum CurioAppleRemindersExporter {
    /// Creates an `EKReminder` in the user's default Apple Reminders list with a 9:00 AM alarm + `curio://open-document` deep link.
    public static func addReminder(
        for event: CurioCalendarEventItem,
        isCollectionEncrypted: Bool,
        calendar: Calendar = .current
    ) async throws -> String {
        guard !isCollectionEncrypted else {
            throw CurioRemindersExportError.encryptedCollectionProtected
        }
        #if canImport(EventKit)
        let store = EKEventStore()
        let granted: Bool
        do {
            granted = try await store.requestFullAccessToReminders()
        } catch {
            throw CurioRemindersExportError.permissionDenied
        }
        guard granted else {
            throw CurioRemindersExportError.permissionDenied
        }
        guard let targetList = store.defaultCalendarForNewReminders() ?? store.calendars(for: .reminder).first else {
            throw CurioRemindersExportError.noDefaultRemindersList
        }

        let reminder = EKReminder(eventStore: store)
        reminder.calendar = targetList
        reminder.title = event.reminderTitle

        var dueComps = calendar.dateComponents([.year, .month, .day], from: event.targetDate)
        dueComps.hour = 9
        dueComps.minute = 0
        dueComps.timeZone = calendar.timeZone
        reminder.dueDateComponents = dueComps

        let alarmBase = calendar.date(from: dueComps) ?? event.targetDate
        let alarmDate = calendar.date(byAdding: .day, value: event.leadOffset.dayOffset, to: alarmBase) ?? alarmBase
        reminder.addAlarm(EKAlarm(absoluteDate: alarmDate))
        reminder.url = event.deepLinkURL

        var noteLines: [String] = [
            "Collection: \(event.collectionName)",
            "Field: \(event.fieldName)"
        ]
        if let sub = event.documentSubtitle, !sub.isEmpty {
            noteLines.append(sub)
        }
        noteLines.append("Open in Curio: \(event.deepLinkURL.absoluteString)")
        reminder.notes = noteLines.joined(separator: "\n")

        do {
            try store.save(reminder, commit: true)
            return reminder.title ?? event.reminderTitle
        } catch {
            throw CurioRemindersExportError.saveFailed(error.localizedDescription)
        }
        #else
        throw CurioRemindersExportError.eventKitUnavailable
        #endif
    }

    /// Generates an RFC 5545 `.ics` calendar file (with `VALARM` reminders and `curio://open-document` URLs) for 1-click Calendar import or offline backup.
    public static func makeICSString(
        events: [CurioCalendarEventItem],
        calendarName: String,
        generatedAt: Date = Date()
    ) -> String {
        CurioDateIntelligenceEngine.dateFormatterLock.lock()
        defer { CurioDateIntelligenceEngine.dateFormatterLock.unlock() }
        let utcFmt = CurioDateIntelligenceEngine.icsUTCFormatter
        let dayFmt = CurioDateIntelligenceEngine.icsDayFormatter
        if dayFmt.timeZone != Calendar.current.timeZone {
            dayFmt.timeZone = Calendar.current.timeZone
        }
        let stamp = utcFmt.string(from: generatedAt)
        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Curio//Date Intelligence 1.0//EN",
            "CALSCALE:GREGORIAN",
            "X-WR-CALNAME:\(escapeICSText(calendarName))"
        ]

        for event in events {
            let startDay = dayFmt.string(from: event.targetDate)
            let nextDate = Calendar.current.date(byAdding: .day, value: 1, to: event.targetDate) ?? event.targetDate
            let endDay = dayFmt.string(from: nextDate)
            let desc = "Collection: \(event.collectionName)\\nOpen in Curio: \(event.deepLinkURL.absoluteString)"

            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(event.id)@curio.local")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART;VALUE=DATE:\(startDay)")
            lines.append("DTEND;VALUE=DATE:\(endDay)")
            lines.append("SUMMARY:\(escapeICSText(event.reminderTitle))")
            lines.append("DESCRIPTION:\(desc)")
            lines.append("URL:\(event.deepLinkURL.absoluteString)")
            if event.repeatRule == .monthly {
                lines.append("RRULE:FREQ=MONTHLY")
            } else if event.repeatRule == .yearly {
                lines.append("RRULE:FREQ=YEARLY")
            }
            let triggerDays = abs(event.leadOffset.dayOffset)
            let triggerSpec = triggerDays == 0 ? "PT9H" : "-P\(triggerDays)DT15H"
            lines.append("BEGIN:VALARM")
            lines.append("ACTION:DISPLAY")
            lines.append("DESCRIPTION:\(escapeICSText(event.reminderTitle))")
            lines.append("TRIGGER:\(triggerSpec)")
            lines.append("END:VALARM")
            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func escapeICSText(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }
}
