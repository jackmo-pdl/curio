import CurioCore
import SwiftUI
import UIKit
import UserNotifications

// MARK: - MobileWorkspaceStore Date Intelligence, Local Alerts & Apple Reminders Support

extension MobileWorkspaceStore {
    public func reconcileLocalDateNotifications(requestPermissionIfNeeded: Bool = false) {
        let cols = collections
        var fieldsMap: [UUID: [FieldDefinition]] = [:]
        var docsMap: [UUID: [DocumentRecord]] = [:]
        for col in cols {
            fieldsMap[col.id] = fields(for: col.id)
            docsMap[col.id] = documents(in: col.id)
        }
        Task {
            _ = await CurioLocalDateNotificationManager.reconcile(
                collections: cols,
                fieldsByCollection: fieldsMap,
                documentsByCollection: docsMap,
                center: SystemCurioLocalNotificationCenter(),
                requestPermissionIfNeeded: requestPermissionIfNeeded
            )
        }
    }

    public func toggleDateFieldLocalAlerts(_ field: FieldDefinition) {
        var updated = field
        updated.configuration.dateAlertEnabled.toggle()
        saveField(updated)
        reconcileLocalDateNotifications(requestPermissionIfNeeded: updated.configuration.dateAlertEnabled)
        showToast(
            updated.configuration.dateAlertEnabled
                ? "Local alerts enabled for “\(updated.name)”"
                : "Local alerts turned off for “\(updated.name)”"
        )
    }

    public func addCalendarEventToAppleReminders(_ event: CurioCalendarEventItem, in collection: CollectionSchema) {
        Task { @MainActor in
            do {
                let createdTitle = try await CurioAppleRemindersExporter.addReminder(
                    for: event,
                    isCollectionEncrypted: collection.isLocked
                )
                showToast("Added “\(createdTitle)” to Apple Reminders")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    public func writeTemporaryCalendarICSFile(events: [CurioCalendarEventItem], collectionName: String) -> URL? {
        guard !events.isEmpty else { return nil }
        let safeName = collectionName
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fileName = "\(safeName.isEmpty ? "Curio-Calendar" : safeName).ics"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        let ics = CurioAppleRemindersExporter.makeICSString(
            events: events,
            calendarName: collectionName
        )
        do {
            try ics.write(to: tempURL, atomically: true, encoding: .utf8)
            return tempURL
        } catch {
            return nil
        }
    }
}

// MARK: - iOS / iPadOS Inline Collection Calendar & Timeline View (`#3.3`)

private final class MobileCalendarMemoBox {
    var eventsKey: String = ""
    var events: [CurioCalendarEventItem] = []
    var monthKey: String = ""
    var monthCells: [CurioCalendarDayCell] = []
    var timelineKey: String = ""
    var timelineSections: [CurioTimelineSection] = []
}

public struct MobileInlineCalendarView: View {
    @Bindable var store: MobileWorkspaceStore
    let collection: CollectionSchema
    let docs: [DocumentRecord]
    let fields: [FieldDefinition]
    let isSplitViewContentColumn: Bool
    var onOpenFieldsSheet: () -> Void
    var onShareICSFile: (URL) -> Void

    @State private var submode: CurioCalendarSubmode = .monthGrid
    @State private var selectedDateFieldID: UUID? = nil
    @State private var showAllDateFields: Bool = false
    @State private var monthAnchor: Date = Date()
    @State private var selectedDayKey: String? = nil
    @State private var calendarMemo = MobileCalendarMemoBox()

    @Environment(\.colorScheme) private var colorScheme

    private var customDateFields: [FieldDefinition] {
        CurioDateIntelligenceEngine.customDateFields(in: fields)
    }

    private var activeDateField: FieldDefinition? {
        guard !showAllDateFields else { return nil }
        if selectedDateFieldID == CurioDateFieldSentinel.createdAtFieldID
            || selectedDateFieldID == CurioDateFieldSentinel.updatedAtFieldID {
            return nil
        }
        return CurioDateIntelligenceEngine.preferredDateField(
            in: fields,
            overrideFieldID: selectedDateFieldID
        )
    }

    private var resolvedEvents: [CurioCalendarEventItem] {
        let effectiveFieldID = showAllDateFields ? nil : (selectedDateFieldID ?? activeDateField?.id)
        let key = "\(collection.id.uuidString):\(store.coreStore.dataRevision):\(docs.count):\(docs.first?.id.uuidString ?? ""):\(docs.last?.id.uuidString ?? ""):\(showAllDateFields):\(effectiveFieldID?.uuidString ?? "all")"
        if calendarMemo.eventsKey == key {
            return calendarMemo.events
        }
        let resolved = CurioDateIntelligenceEngine.resolveEvents(
            documents: docs,
            collection: collection,
            fields: fields,
            selectedFieldID: effectiveFieldID,
            includeAllDateFields: showAllDateFields
        )
        calendarMemo.eventsKey = key
        calendarMemo.events = resolved
        return resolved
    }

    private var monthCells: [CurioCalendarDayCell] {
        let events = resolvedEvents
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: monthAnchor)
        let key = "\(calendarMemo.eventsKey):\(comps.year ?? 0)-\(comps.month ?? 0)"
        if calendarMemo.monthKey == key {
            return calendarMemo.monthCells
        }
        let built = CurioDateIntelligenceEngine.buildMonthGrid(
            monthAnchor: monthAnchor,
            events: events
        )
        calendarMemo.monthKey = key
        calendarMemo.monthCells = built
        return built
    }

    private var timelineSections: [CurioTimelineSection] {
        let events = resolvedEvents
        let key = calendarMemo.eventsKey
        if calendarMemo.timelineKey == key {
            return calendarMemo.timelineSections
        }
        let built = CurioDateIntelligenceEngine.buildTimelineSections(events: events)
        calendarMemo.timelineKey = key
        calendarMemo.timelineSections = built
        return built
    }

    private var monthTitleText: String {
        monthAnchor.formatted(.dateTime.month(.wide).year())
    }

    private var selectedDayCell: CurioCalendarDayCell? {
        if let key = selectedDayKey, let matched = monthCells.first(where: { $0.id == key }) {
            return matched
        }
        return monthCells.first(where: { $0.isToday }) ?? monthCells.first(where: { !$0.events.isEmpty })
    }

    private var activeFieldSelectorTitle: String {
        if showAllDateFields { return "All Date Fields" }
        if selectedDateFieldID == CurioDateFieldSentinel.updatedAtFieldID { return "Last Updated" }
        if selectedDateFieldID == CurioDateFieldSentinel.createdAtFieldID { return "Date Created" }
        if let f = activeDateField { return f.name }
        return "Date Created"
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerControls
                .padding(.horizontal, 14)
                .padding(.vertical, 8)

            Divider().opacity(0.4)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 14) {
                    if customDateFields.isEmpty {
                        noCustomDateFieldBanner
                    }

                    switch submode {
                    case .monthGrid:
                        monthGridSection
                    case .timeline:
                        timelineSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private var headerControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Picker("Calendar Mode", selection: $submode) {
                    ForEach(CurioCalendarSubmode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)

                Spacer(minLength: 6)

                dateFieldMenu

                if let field = activeDateField, !collection.isLocked {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.toggleDateFieldLocalAlerts(field)
                    } label: {
                        Image(systemName: field.configuration.dateAlertEnabled ? "bell.badge.fill" : "bell")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(field.configuration.dateAlertEnabled ? Color.orange : Color.primary)
                            .padding(7)
                            .background(
                                Circle()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(field.configuration.dateAlertEnabled ? "Disable local alerts" : "Enable local alerts")
                }

                if !collection.isLocked && !resolvedEvents.isEmpty {
                    Button {
                        if let url = store.writeTemporaryCalendarICSFile(
                            events: resolvedEvents,
                            collectionName: collection.name
                        ) {
                            onShareICSFile(url)
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .padding(7)
                            .background(
                                Circle()
                                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Export .ics Calendar")
                }
            }

            if submode == .monthGrid {
                HStack(spacing: 10) {
                    Button {
                        if let prev = Calendar.current.date(byAdding: .month, value: -1, to: monthAnchor) {
                            monthAnchor = prev
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .padding(6)
                    }

                    Text(monthTitleText)
                        .font(.headline)

                    Button {
                        if let next = Calendar.current.date(byAdding: .month, value: 1, to: monthAnchor) {
                            monthAnchor = next
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .padding(6)
                    }

                    Spacer()

                    Button("Today") {
                        monthAnchor = Date()
                        selectedDayKey = CurioDateIntelligenceEngine.dayStorageKey(for: Date())
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
        }
    }

    private var dateFieldMenu: some View {
        Menu {
            if !customDateFields.isEmpty {
                Section("Date Fields") {
                    ForEach(customDateFields) { field in
                        Button {
                            showAllDateFields = false
                            selectedDateFieldID = field.id
                        } label: {
                            Label(
                                field.name,
                                systemImage: (!showAllDateFields && activeDateField?.id == field.id) ? "checkmark" : "calendar"
                            )
                        }
                    }

                    if customDateFields.count > 1 {
                        Button {
                            showAllDateFields = true
                            selectedDateFieldID = nil
                        } label: {
                            Label(
                                "All Date Fields",
                                systemImage: showAllDateFields ? "checkmark" : "calendar.badge.clock"
                            )
                        }
                    }
                }
            }

            Section("System Timestamps") {
                Button {
                    showAllDateFields = false
                    selectedDateFieldID = CurioDateFieldSentinel.createdAtFieldID
                } label: {
                    Label(
                        "Date Created",
                        systemImage: (!showAllDateFields && selectedDateFieldID == CurioDateFieldSentinel.createdAtFieldID) ? "checkmark" : "clock"
                    )
                }

                Button {
                    showAllDateFields = false
                    selectedDateFieldID = CurioDateFieldSentinel.updatedAtFieldID
                } label: {
                    Label(
                        "Last Updated",
                        systemImage: (!showAllDateFields && selectedDateFieldID == CurioDateFieldSentinel.updatedAtFieldID) ? "checkmark" : "clock.arrow.circlepath"
                    )
                }
            }

            Divider()

            Button {
                onOpenFieldsSheet()
            } label: {
                Label("Configure Date Fields…", systemImage: "slider.horizontal.3")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.caption.weight(.semibold))
                Text(activeFieldSelectorTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.06))
            )
        }
    }

    private var noCustomDateFieldBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.plus")
                    .font(.headline)
                    .foregroundStyle(Color(hex: collection.accentHex))
                Text("Add a Date Field for Alerts & Reminders")
                    .font(.subheadline.weight(.semibold))
            }
            Text("Showing item creation dates. Add a Date field (like Warranty Expires or Renewal Date) to schedule local expiry notifications and Apple Reminders.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button {
                let nextOrder = (fields.map(\.sortOrder).max() ?? -1) + 1
                var config = FieldConfiguration()
                config.dateAlertEnabled = true
                config.dateAlertLeadOffset = .threeDaysBefore
                let newField = FieldDefinition(
                    collectionID: collection.id,
                    name: "Due / Expiry Date",
                    kind: .date,
                    sortOrder: nextOrder,
                    configuration: config
                )
                store.saveField(newField)
                selectedDateFieldID = newField.id
                store.reconcileLocalDateNotifications(requestPermissionIfNeeded: true)
            } label: {
                Label("Add Date Field", systemImage: "plus")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.05))
        )
    }

    private var monthGridSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            let weekdays = CurioDateIntelligenceEngine.orderedWeekdaySymbols()
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { sym in
                    Text(sym.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            let cols = Array(repeating: GridItem(.flexible(minimum: 38), spacing: 4), count: 7)
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(monthCells) { cell in
                    mobileDayCell(cell)
                }
            }

            if let dayCell = selectedDayCell {
                selectedDayEventsSection(dayCell)
            }
        }
    }

    private func mobileDayCell(_ cell: CurioCalendarDayCell) -> some View {
        let isSelected = (selectedDayCell?.id == cell.id)
        return Button {
            selectedDayKey = cell.id
        } label: {
            VStack(spacing: 4) {
                Text("\(cell.dayNumber)")
                    .font(.subheadline.weight(cell.isToday || isSelected ? .bold : .regular))
                    .foregroundStyle(
                        cell.isToday
                            ? Color.white
                            : (cell.isCurrentMonth ? Color.primary : Color.secondary.opacity(0.4))
                    )
                    .frame(width: 28, height: 28)
                    .background {
                        if cell.isToday {
                            Circle().fill(Color(hex: "#FF3B30"))
                        } else if isSelected {
                            Circle().fill(Color(hex: collection.accentHex).opacity(0.22))
                        }
                    }

                HStack(spacing: 3) {
                    ForEach(Array(cell.events.prefix(3))) { ev in
                        Circle()
                            .fill(Color(hex: ev.urgency.accentHex))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        isSelected
                            ? Color(hex: collection.accentHex).opacity(colorScheme == .dark ? 0.16 : 0.09)
                            : Color.primary.opacity(cell.isCurrentMonth ? 0.035 : 0.012)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private static let fullDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .full
        f.timeStyle = .none
        return f
    }()

    private static let mediumDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    private func selectedDayEventsSection(_ cell: CurioCalendarDayCell) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(Self.fullDayFormatter.string(from: cell.date))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            if cell.events.isEmpty {
                Text("No items scheduled on this day.")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 6)
            } else {
                ForEach(cell.events) { event in
                    mobileEventRow(event)
                }
            }
        }
        .padding(.top, 4)
    }

    private var timelineSection: some View {
        Group {
            if timelineSections.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No Dated Items Yet")
                        .font(.headline)
                    Text("Set a date on any item in \(collection.name) to track expirations, warranties, and renewals.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(timelineSections) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: section.symbolName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color(hex: section.accentHex))
                                Text(section.title)
                                    .font(.headline)
                                Text("\(section.events.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                            }

                            ForEach(section.events) { event in
                                mobileEventRow(event)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func mobileEventRow(_ event: CurioCalendarEventItem) -> some View {
        let rowBody = mobileEventCardContent(event)
        if isSplitViewContentColumn {
            Button {
                store.selectedDocumentID = event.documentID
            } label: {
                rowBody
            }
            .buttonStyle(.plain)
            .contextMenu {
                mobileEventContextMenu(event)
            }
        } else {
            NavigationLink(value: MobileNavigationRoute.document(event.documentID)) {
                rowBody
            }
            .buttonStyle(.plain)
            .contextMenu {
                mobileEventContextMenu(event)
            }
        }
    }

    private func mobileEventCardContent(_ event: CurioCalendarEventItem) -> some View {
        let formattedDate = Self.mediumDateFormatter.string(from: event.targetDate)

        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color(hex: event.urgency.accentHex))
                .frame(width: 4, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(event.documentTitle)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if event.alertEnabled {
                        Image(systemName: "bell.badge.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }

                Text("\(event.fieldName) · \(formattedDate)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(event.relativeBadgeText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(hex: event.urgency.accentHex))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(hex: event.urgency.accentHex).opacity(colorScheme == .dark ? 0.22 : 0.13))
                )

            if !collection.isLocked && !event.isSyntheticTimestamp {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    store.addCalendarEventToAppleReminders(event, in: collection)
                } label: {
                    Image(systemName: "checklist")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: "#007AFF"))
                        .padding(6)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add to Apple Reminders")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04))
        )
    }

    @ViewBuilder
    private func mobileEventContextMenu(_ event: CurioCalendarEventItem) -> some View {
        if !collection.isLocked && !event.isSyntheticTimestamp {
            Button {
                store.addCalendarEventToAppleReminders(event, in: collection)
            } label: {
                Label("Add to Apple Reminders", systemImage: "checklist")
            }
        }
    }
}
