import AppKit
import CurioCore
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - WorkspaceStore Date Intelligence, Local Alerts & Apple Reminders Support

extension WorkspaceStore {
    public func reconcileLocalDateNotifications(requestPermissionIfNeeded: Bool = false) {
        let cols = collections
        var fieldsMap: [UUID: [FieldDefinition]] = [:]
        var docsMap: [UUID: [DocumentRecord]] = [:]
        for col in cols {
            fieldsMap[col.id] = coreStore.fields(for: col.id)
            docsMap[col.id] = coreStore.documents(in: col.id)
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
        alertBannerMessage = updated.configuration.dateAlertEnabled
            ? "Local alerts enabled for “\(updated.name)”"
            : "Local alerts turned off for “\(updated.name)”" 
    }

    public func addCalendarEventToAppleReminders(_ event: CurioCalendarEventItem, in collection: CollectionSchema) {
        Task { @MainActor in
            do {
                let createdTitle = try await CurioAppleRemindersExporter.addReminder(
                    for: event,
                    isCollectionEncrypted: collection.isLocked
                )
                alertBannerMessage = "Added “\(createdTitle)” to Apple Reminders"
            } catch {
                alertBannerMessage = error.localizedDescription
            }
        }
    }

    public func exportCalendarEventsAsICS(events: [CurioCalendarEventItem], collectionName: String) {
        guard !events.isEmpty else {
            alertBannerMessage = "No dated items to export"
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export Calendar (.ics)"
        let safeName = collectionName
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        panel.nameFieldStringValue = "\(safeName.isEmpty ? "Curio-Calendar" : safeName).ics"
        panel.allowedContentTypes = [UTType(filenameExtension: "ics") ?? .plainText]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let targetURL = panel.url else { return }
        let icsText = CurioAppleRemindersExporter.makeICSString(
            events: events,
            calendarName: collectionName
        )
        do {
            try icsText.write(to: targetURL, atomically: true, encoding: .utf8)
            alertBannerMessage = "Exported \(events.count) calendar \(events.count == 1 ? "event" : "events")"
        } catch {
            alertBannerMessage = error.localizedDescription
        }
    }
}

// MARK: - macOS Inline Collection Calendar & Timeline View (`#3.3`)

public struct InlineWorkspaceCalendarPane<ContextMenuContent: View>: View {
    @Bindable var store: WorkspaceStore
    let collection: CollectionSchema
    let onSelectDocument: (UUID) -> Void
    let onEditDocument: (UUID) -> Void
    @ViewBuilder let documentContextMenu: (DocumentRecord) -> ContextMenuContent

    @State private var submode: CurioCalendarSubmode = .monthGrid
    @State private var selectedDateFieldID: UUID? = nil
    @State private var showAllDateFields: Bool = false
    @State private var monthAnchor: Date = Date()
    @State private var selectedDayKey: String? = nil

    @Environment(\.colorScheme) private var colorScheme

    private var fields: [FieldDefinition] {
        store.fieldsByCollection[collection.id] ?? []
    }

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
        CurioDateIntelligenceEngine.resolveEvents(
            documents: store.visibleDocuments,
            collection: collection,
            fields: fields,
            selectedFieldID: showAllDateFields ? nil : (selectedDateFieldID ?? activeDateField?.id),
            includeAllDateFields: showAllDateFields
        )
    }

    private var monthCells: [CurioCalendarDayCell] {
        CurioDateIntelligenceEngine.buildMonthGrid(
            monthAnchor: monthAnchor,
            events: resolvedEvents
        )
    }

    private var timelineSections: [CurioTimelineSection] {
        CurioDateIntelligenceEngine.buildTimelineSections(events: resolvedEvents)
    }

    private var monthTitleText: String {
        CurioCalendarMacFormatters.monthTitle.string(from: monthAnchor)
    }

    private var selectedDayCell: CurioCalendarDayCell? {
        if let key = selectedDayKey, let matched = monthCells.first(where: { $0.id == key }) {
            return matched
        }
        return monthCells.first(where: { $0.isToday && !$0.events.isEmpty })
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            calendarToolbarHeader
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

            Divider().opacity(0.45)

            if customDateFields.isEmpty {
                noCustomDateFieldsBanner
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
            }

            switch submode {
            case .monthGrid:
                monthGridContent
            case .timeline:
                timelineContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header Toolbar

    private var calendarToolbarHeader: some View {
        HStack(spacing: 10) {
            Picker("Calendar Mode", selection: $submode) {
                ForEach(CurioCalendarSubmode.allCases) { mode in
                    Label(mode.displayName, systemImage: mode.symbolName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 190)

            if submode == .monthGrid {
                HStack(spacing: 6) {
                    Button {
                        if let prev = Calendar.current.date(byAdding: .month, value: -1, to: monthAnchor) {
                            monthAnchor = prev
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(CurioTypography.secondaryMetaMedium)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("Previous Month")

                    Text(monthTitleText)
                        .font(CurioTypography.sheetTitle)
                        .frame(minWidth: 136)

                    Button {
                        if let next = Calendar.current.date(byAdding: .month, value: 1, to: monthAnchor) {
                            monthAnchor = next
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(CurioTypography.secondaryMetaMedium)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("Next Month")

                    Button("Today") {
                        monthAnchor = Date()
                        selectedDayKey = CurioDateIntelligenceEngine.dayStorageKey(for: Date())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(Color(hex: collection.accentHex))
                    Text("\(resolvedEvents.count) dated \(resolvedEvents.count == 1 ? "entry" : "entries")")
                        .font(CurioTypography.secondaryMetaMedium)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            dateFieldSelectorMenu

            if let field = activeDateField, !collection.isLocked {
                Button {
                    store.toggleDateFieldLocalAlerts(field)
                } label: {
                    Label(
                        field.configuration.dateAlertEnabled ? "Alerts On" : "Alerts Off",
                        systemImage: field.configuration.dateAlertEnabled ? "bell.badge.fill" : "bell"
                    )
                    .font(CurioTypography.secondaryMetaMedium)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(field.configuration.dateAlertEnabled ? .orange : nil)
                .help("Toggle on-device local expiry/reminder notifications for \(field.name)")
            }

            if !collection.isLocked {
                Button {
                    store.exportCalendarEventsAsICS(
                        events: resolvedEvents,
                        collectionName: collection.name
                    )
                } label: {
                    Label("Export .ics", systemImage: "square.and.arrow.up")
                        .font(CurioTypography.secondaryMetaMedium)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(resolvedEvents.isEmpty)
                .help("Export dated items to an RFC 5545 .ics calendar file")
            }
        }
    }

    private var dateFieldSelectorMenu: some View {
        Menu {
            if !customDateFields.isEmpty {
                Section("Date Fields") {
                    ForEach(customDateFields) { field in
                        Button {
                            showAllDateFields = false
                            selectedDateFieldID = field.id
                        } label: {
                            HStack {
                                Text(field.name)
                                if !showAllDateFields && activeDateField?.id == field.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }

                    if customDateFields.count > 1 {
                        Button {
                            showAllDateFields = true
                            selectedDateFieldID = nil
                        } label: {
                            HStack {
                                Text("All Date Fields (\(customDateFields.count))")
                                if showAllDateFields {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Divider()
            }

            Section("System Timestamps") {
                Button {
                    showAllDateFields = false
                    selectedDateFieldID = CurioDateFieldSentinel.createdAtFieldID
                } label: {
                    HStack {
                        Text("Date Created")
                        if !showAllDateFields && selectedDateFieldID == CurioDateFieldSentinel.createdAtFieldID {
                            Image(systemName: "checkmark")
                        }
                    }
                }

                Button {
                    showAllDateFields = false
                    selectedDateFieldID = CurioDateFieldSentinel.updatedAtFieldID
                } label: {
                    HStack {
                        Text("Last Updated")
                        if !showAllDateFields && selectedDateFieldID == CurioDateFieldSentinel.updatedAtFieldID {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }

            Divider()

            Button {
                store.showSchemaDesignerSheet = true
            } label: {
                Label("Configure Date Fields & Alerts…", systemImage: "slider.horizontal.3")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(CurioTypography.secondaryMetaMedium)
                Text(activeFieldSelectorTitle)
                    .font(CurioTypography.secondaryMetaMedium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(CurioTypography.badge)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06))
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var activeFieldSelectorTitle: String {
        if showAllDateFields {
            return "All Date Fields"
        }
        if selectedDateFieldID == CurioDateFieldSentinel.updatedAtFieldID {
            return "Last Updated"
        }
        if selectedDateFieldID == CurioDateFieldSentinel.createdAtFieldID {
            return "Date Created"
        }
        if let f = activeDateField {
            return f.name
        }
        return "Date Created"
    }

    private var noCustomDateFieldsBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar.badge.plus")
                .font(CurioTypography.rowTitleSelected)
                .foregroundStyle(Color(hex: collection.accentHex))

            Text("Showing item creation dates. Add a custom Date field (like Warranty Expires, Renewal Date, or Due Date) to enable expiry alerts and Apple Reminders.")
                .font(CurioTypography.secondaryMeta)
                .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            Button {
                let nextOrder = (fields.map(\.sortOrder).max() ?? -1) + 1
                var config = FieldConfiguration()
                config.dateAlertEnabled = true
                config.dateAlertLeadOffset = .threeDaysBefore
                let newDateField = FieldDefinition(
                    collectionID: collection.id,
                    name: "Due / Expiry Date",
                    kind: .date,
                    sortOrder: nextOrder,
                    configuration: config
                )
                store.saveField(newDateField)
                selectedDateFieldID = newDateField.id
                store.reconcileLocalDateNotifications(requestPermissionIfNeeded: true)
            } label: {
                Label("Add Date Field", systemImage: "plus")
                    .font(CurioTypography.secondaryMetaMedium)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04))
        )
    }

    // MARK: - Month Grid View

    private var monthGridContent: some View {
        VStack(spacing: 0) {
            let weekdays = CurioDateIntelligenceEngine.orderedWeekdaySymbols()
            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { symbol in
                    Text(symbol.uppercased())
                        .font(CurioTypography.badge)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
            }
            .padding(.horizontal, 10)

            Divider().opacity(0.35)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 12) {
                    let columns = Array(repeating: GridItem(.flexible(minimum: 84), spacing: 6), count: 7)
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(monthCells) { cell in
                            calendarDayCellView(cell)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 10)

                    if let focusedCell = selectedDayCell, !focusedCell.events.isEmpty {
                        selectedDayDrawer(focusedCell)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 16)
                    }
                }
            }
        }
    }

    private func calendarDayCellView(_ cell: CurioCalendarDayCell) -> some View {
        let isSelected = (selectedDayCell?.id == cell.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("\(cell.dayNumber)")
                    .font(cell.isToday ? CurioTypography.secondaryMetaMedium : CurioTypography.secondaryMeta)
                    .foregroundStyle(
                        cell.isToday
                            ? Color.white
                            : (cell.isCurrentMonth ? Color.primary : Color.secondary.opacity(0.45))
                    )
                    .padding(.horizontal, cell.isToday ? 6 : 2)
                    .padding(.vertical, cell.isToday ? 2 : 0)
                    .background {
                        if cell.isToday {
                            Capsule(style: .continuous)
                                .fill(Color(hex: "#FF3B30"))
                        }
                    }

                Spacer(minLength: 2)

                if cell.events.count > 3 {
                    Text("+\(cell.events.count - 2)")
                        .font(CurioTypography.badge)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(Array(cell.events.prefix(cell.events.count > 3 ? 2 : 3))) { event in
                Button {
                    selectedDayKey = cell.id
                    onSelectDocument(event.documentID)
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Color(hex: event.urgency.accentHex))
                            .frame(width: 5, height: 5)
                        Text(event.documentTitle)
                            .font(CurioTypography.secondaryMetaMedium)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(hex: event.urgency.accentHex).opacity(colorScheme == .dark ? 0.22 : 0.13))
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    eventContextMenu(for: event)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(7)
        .frame(minHeight: 96, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(
                    cell.isCurrentMonth
                        ? Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03)
                        : Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.012)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isSelected
                        ? Color(hex: collection.accentHex).opacity(0.75)
                        : Color.primary.opacity(0.08),
                    lineWidth: isSelected ? 1.5 : 0.75
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedDayKey = cell.id
        }
    }

    private func selectedDayDrawer(_ cell: CurioCalendarDayCell) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(CurioCalendarMacFormatters.fullDay.string(from: cell.date), systemImage: "calendar.day.timeline.left")
                    .font(CurioTypography.rowTitleSelected)
                Spacer()
                Text("\(cell.events.count) \(cell.events.count == 1 ? "item" : "items")")
                    .font(CurioTypography.secondaryMeta)
                    .foregroundStyle(.secondary)
            }

            ForEach(cell.events) { event in
                timelineEventCard(event)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.035))
        )
    }

    // MARK: - Timeline Agenda View

    private var timelineContent: some View {
        Group {
            if timelineSections.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(CurioTypography.brandDisplay)
                        .foregroundStyle(.secondary)
                    Text("No Dated Items Yet")
                        .font(CurioTypography.sheetTitle)
                    Text("Set a date on any item in \(collection.name) to see upcoming expirations, renewals, and milestones here.")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(32)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(timelineSections) { section in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 7) {
                                    Image(systemName: section.symbolName)
                                        .font(CurioTypography.secondaryMetaMedium)
                                        .foregroundStyle(Color(hex: section.accentHex))
                                    Text(section.title)
                                        .font(CurioTypography.rowTitleSelected)
                                    Text("\(section.events.count)")
                                        .font(CurioTypography.badge)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(Color.primary.opacity(0.08))
                                        )
                                }

                                ForEach(section.events) { event in
                                    timelineEventCard(event)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func timelineEventCard(_ event: CurioCalendarEventItem) -> some View {
        let formattedDate = CurioCalendarMacFormatters.mediumDate.string(from: event.targetDate)

        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color(hex: event.urgency.accentHex))
                .frame(width: 4, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(event.documentTitle)
                        .font(CurioTypography.rowTitleSelected)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if event.alertEnabled {
                        Image(systemName: "bell.badge.fill")
                            .font(CurioTypography.badge)
                            .foregroundStyle(.orange)
                            .help("Local notification enabled (\(event.leadOffset.displayName))")
                    }

                    if event.repeatRule != .none {
                        Text(event.repeatRule.displayName)
                            .font(CurioTypography.badge)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                }

                HStack(spacing: 6) {
                    Text("\(event.fieldName) · \(formattedDate)")
                        .font(CurioTypography.secondaryMeta)
                        .foregroundStyle(.secondary)
                    if let sub = event.documentSubtitle, !sub.isEmpty {
                        Text("· \(sub)")
                            .font(CurioTypography.secondaryMeta)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            Text(event.relativeBadgeText)
                .font(CurioTypography.badge)
                .foregroundStyle(Color(hex: event.urgency.accentHex))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color(hex: event.urgency.accentHex).opacity(colorScheme == .dark ? 0.20 : 0.12))
                )

            if !collection.isLocked && !event.isSyntheticTimestamp {
                Button {
                    store.addCalendarEventToAppleReminders(event, in: collection)
                } label: {
                    Image(systemName: "checklist")
                        .font(CurioTypography.secondaryMetaMedium)
                        .padding(6)
                }
                .buttonStyle(.plain)
                .help("Add to Apple Reminders")
            }

            Button {
                onEditDocument(event.documentID)
            } label: {
                Image(systemName: "pencil")
                    .font(CurioTypography.secondaryMetaMedium)
                    .padding(6)
            }
            .buttonStyle(.plain)
            .help("Edit Item")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelectDocument(event.documentID)
        }
        .contextMenu {
            eventContextMenu(for: event)
        }
    }

    @ViewBuilder
    private func eventContextMenu(for event: CurioCalendarEventItem) -> some View {
        if !collection.isLocked && !event.isSyntheticTimestamp {
            Button {
                store.addCalendarEventToAppleReminders(event, in: collection)
            } label: {
                Label("Add to Apple Reminders", systemImage: "checklist")
            }
            Divider()
        }
        if let doc = store.visibleDocuments.first(where: { $0.id == event.documentID }) {
            documentContextMenu(doc)
        }
    }
}

@MainActor
private enum CurioCalendarMacFormatters {
    static let monthTitle: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMMM yyyy"
        return fmt
    }()

    static let fullDay: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .full
        f.timeStyle = .none
        return f
    }()

    static let mediumDate: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()
}

