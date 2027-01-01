import Foundation
import Testing
@testable import CurioCore

private actor MockLocalNotificationCenter: CurioLocalNotificationCenterProtocol {
    var authorizationGranted: Bool
    var pendingIdentifiers: Set<String>
    var scheduledNotifications: [CurioPlannedDateNotification] = []
    var removedBatches: [[String]] = []

    init(authorizationGranted: Bool = true, initialPending: [String] = []) {
        self.authorizationGranted = authorizationGranted
        self.pendingIdentifiers = Set(initialPending)
    }

    func requestAlertAuthorizationIfNeeded() async -> Bool {
        authorizationGranted
    }

    func pendingCurioDateAlertIdentifiers() async -> [String] {
        Array(pendingIdentifiers).sorted()
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) async {
        removedBatches.append(identifiers)
        for id in identifiers {
            pendingIdentifiers.remove(id)
        }
    }

    func schedule(_ notification: CurioPlannedDateNotification) async throws {
        pendingIdentifiers.insert(notification.identifier)
        scheduledNotifications.append(notification)
    }
}

@Suite("Date Intelligence, Calendar/Timeline & On-Device Alerts (#3.3)")
struct DateIntelligenceAndNotificationsTests {
    private static var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = 1 // Sunday
        return cal
    }

    private static func makeUTCDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        return fixedCalendar.date(from: comps)!
    }

    @Test("Legacy FieldConfiguration JSON decodes dateAlert defaults cleanly")
    func legacyFieldConfigurationDecodesDateDefaults() throws {
        let legacyJSON = Data(#"{"currencyCode":"USD"}"#.utf8)
        let decoded = try JSONDecoder().decode(FieldConfiguration.self, from: legacyJSON)
        #expect(decoded.dateAlertEnabled == false)
        #expect(decoded.dateAlertLeadOffset == .sameDay)
        #expect(decoded.dateAlertRepeatRule == .none)

        var configured = decoded
        configured.dateAlertEnabled = true
        configured.dateAlertLeadOffset = .threeDaysBefore
        configured.dateAlertRepeatRule = .yearly
        let roundTrip = try JSONDecoder().decode(
            FieldConfiguration.self,
            from: JSONEncoder().encode(configured)
        )
        #expect(roundTrip.dateAlertEnabled == true)
        #expect(roundTrip.dateAlertLeadOffset == .threeDaysBefore)
        #expect(roundTrip.dateAlertRepeatRule == .yearly)
    }

    @Test("Calendar month grid (42 cells) and Timeline buckets classify Overdue, Today, Next 7 Days, and Yearly projections")
    func calendarMonthGridAndTimelineBuckets() {
        let cal = Self.fixedCalendar
        let now = Self.makeUTCDate(2026, 5, 10, hour: 8)
        let col = CollectionSchema(name: "Appliances & Warranties")

        let titleField = FieldDefinition(
            collectionID: col.id,
            name: "Item",
            kind: .text,
            sortOrder: 0,
            isPrimaryTitle: true
        )
        let purchaseField = FieldDefinition(
            collectionID: col.id,
            name: "Purchased",
            kind: .date,
            sortOrder: 1
        )
        var expiryConfig = FieldConfiguration()
        expiryConfig.dateAlertEnabled = true
        expiryConfig.dateAlertLeadOffset = .oneWeekBefore
        let expiryField = FieldDefinition(
            collectionID: col.id,
            name: "Warranty Expires",
            kind: .date,
            sortOrder: 2,
            configuration: expiryConfig
        )
        let fields = [titleField, purchaseField, expiryField]

        // Smart default picks alert-enabled Warranty Expires over Purchased
        let preferred = CurioDateIntelligenceEngine.preferredDateField(in: fields)
        #expect(preferred?.id == expiryField.id)

        let overdueDoc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("Espresso Machine"),
                expiryField.id: .date(Self.makeUTCDate(2026, 5, 7))
            ]
        )
        let todayDoc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("MacBook AppleCare+"),
                expiryField.id: .date(Self.makeUTCDate(2026, 5, 10))
            ]
        )
        let soonDoc = DocumentRecord(
            collectionID: col.id,
            values: [
                titleField.id: .text("Home Insurance Renewal"),
                expiryField.id: .date(Self.makeUTCDate(2026, 5, 14))
            ]
        )

        let events = CurioDateIntelligenceEngine.resolveEvents(
            documents: [soonDoc, overdueDoc, todayDoc],
            collection: col,
            fields: fields,
            referenceDate: now,
            calendar: cal
        )
        #expect(events.count == 3)
        #expect(events.map { $0.urgency } == [CurioDateUrgency.overdue, .today, .upcomingSoon])
        #expect(events[0].relativeBadgeText == "3d overdue")
        #expect(events[1].relativeBadgeText == "Today")
        #expect(events[2].relativeBadgeText == "In 4d")

        let grid = CurioDateIntelligenceEngine.buildMonthGrid(
            monthAnchor: now,
            events: events,
            referenceDate: now,
            calendar: cal
        )
        #expect(grid.count == 42)
        #expect(grid.filter { $0.isToday }.count == 1)
        #expect(grid.first(where: { $0.isToday })?.events.first?.documentTitle == "MacBook AppleCare+")

        let sections = CurioDateIntelligenceEngine.buildTimelineSections(
            events: events,
            referenceDate: now,
            calendar: cal
        )
        #expect(sections.map { $0.id } == ["overdue", "today", "next7"])
    }

    @Test("On-device notification reconciler schedules lead-offset alerts and enforces SEC-20 zero-leak exclusion for encrypted collections")
    func notificationReconcilerAndEncryptedExclusion() async throws {
        let cal = Self.fixedCalendar
        let now = Self.makeUTCDate(2026, 5, 10, hour: 10, minute: 0)

        let openCol = CollectionSchema(name: "Subscriptions", isLocked: false)
        let lockedCol = CollectionSchema(name: "Private Medical Vault", isLocked: true)

        var alertCfg = FieldConfiguration()
        alertCfg.dateAlertEnabled = true
        alertCfg.dateAlertLeadOffset = .threeDaysBefore

        let openTitle = FieldDefinition(collectionID: openCol.id, name: "Service", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let openDate = FieldDefinition(collectionID: openCol.id, name: "Renewal Date", kind: .date, sortOrder: 1, configuration: alertCfg)

        let lockedTitle = FieldDefinition(collectionID: lockedCol.id, name: "Secret Record", kind: .text, sortOrder: 0, isPrimaryTitle: true)
        let lockedDate = FieldDefinition(collectionID: lockedCol.id, name: "Follow-up Date", kind: .date, sortOrder: 1, configuration: alertCfg)

        let openDoc = DocumentRecord(
            collectionID: openCol.id,
            values: [
                openTitle.id: .text("Domain Renewal"),
                openDate.id: .date(Self.makeUTCDate(2026, 5, 20))
            ]
        )
        let secretDoc = DocumentRecord(
            collectionID: lockedCol.id,
            values: [
                lockedTitle.id: .text("Ultra Confidential"),
                lockedDate.id: .date(Self.makeUTCDate(2026, 5, 18))
            ]
        )

        let mockCenter = MockLocalNotificationCenter(
            authorizationGranted: true,
            initialPending: ["curio.dateAlert.stale.old.item"]
        )

        let count = await CurioLocalDateNotificationManager.reconcile(
            collections: [openCol, lockedCol],
            fieldsByCollection: [
                openCol.id: [openTitle, openDate],
                lockedCol.id: [lockedTitle, lockedDate]
            ],
            documentsByCollection: [
                openCol.id: [openDoc],
                lockedCol.id: [secretDoc]
            ],
            center: mockCenter,
            requestPermissionIfNeeded: true,
            referenceDate: now,
            calendar: cal
        )

        #expect(count == 1)
        let scheduled = await mockCenter.scheduledNotifications
        #expect(scheduled.count == 1)
        #expect(scheduled[0].collectionID == openCol.id)
        #expect(scheduled[0].triggerComponents.year == 2026)
        #expect(scheduled[0].triggerComponents.month == 5)
        #expect(scheduled[0].triggerComponents.day == 17) // 3 days before May 20 at 09:00
        #expect(scheduled[0].triggerComponents.hour == 9)
        #expect(scheduled[0].deepLinkURLString == "curio://open-document?id=\(openDoc.id.uuidString)")
        #expect(!scheduled[0].body.contains("Ultra Confidential"))

        // SEC-20: Apple Reminders exporter also blocks encrypted vault collections
        let secretEvent = CurioCalendarEventItem(
            documentID: secretDoc.id,
            collectionID: lockedCol.id,
            collectionName: lockedCol.name,
            documentTitle: "Ultra Confidential",
            documentSubtitle: nil,
            fieldID: lockedDate.id,
            fieldName: lockedDate.name,
            targetDate: Self.makeUTCDate(2026, 5, 18),
            isSyntheticTimestamp: false,
            alertEnabled: true,
            leadOffset: .threeDaysBefore,
            repeatRule: .yearly,
            urgency: .upcomingSoon,
            dayDeltaFromToday: 8,
            relativeBadgeText: "In 8d"
        )
        await #expect(throws: CurioRemindersExportError.encryptedCollectionProtected) { () async throws -> Void in
            _ = try await CurioAppleRemindersExporter.addReminder(
                for: secretEvent,
                isCollectionEncrypted: true,
                calendar: cal
            )
        }

        // RFC 5545 .ics export verification
        let openEvent = CurioCalendarEventItem(
            documentID: openDoc.id,
            collectionID: openCol.id,
            collectionName: openCol.name,
            documentTitle: "Domain Renewal",
            documentSubtitle: "curiodb.com",
            fieldID: openDate.id,
            fieldName: openDate.name,
            targetDate: Self.makeUTCDate(2026, 5, 20),
            isSyntheticTimestamp: false,
            alertEnabled: true,
            leadOffset: .threeDaysBefore,
            repeatRule: .yearly,
            urgency: .scheduled,
            dayDeltaFromToday: 10,
            relativeBadgeText: "In 10d"
        )
        let ics = CurioAppleRemindersExporter.makeICSString(
            events: [openEvent],
            calendarName: "Subscriptions",
            generatedAt: now
        )
        #expect(ics.contains("BEGIN:VCALENDAR"))
        #expect(ics.contains("SUMMARY:Renewal Date: Domain Renewal"))
        #expect(ics.contains("RRULE:FREQ=YEARLY"))
        #expect(ics.contains("BEGIN:VALARM"))
        #expect(ics.contains("curio://open-document?id=\(openDoc.id.uuidString)"))
    }
}
