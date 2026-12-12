import Foundation

// MARK: - 1. Wrist Sensor & Opt-In HealthKit Datapoint Models

/// Point-in-time or daily aggregated biometric & sensor sample captured locally on Apple Watch.
/// Never transmitted to external servers; stored strictly inside Curio's local SQLite / encrypted vault.
public struct WatchSensorStampSample: Codable, Hashable, Sendable {
    public var capturedAt: Date
    public var heartRateBPM: Double?
    public var hrvSDNNMillis: Double?
    public var sleepDurationSeconds: TimeInterval?
    public var stepCount: Int?
    public var activeEnergyKcal: Double?
    public var elevationMeters: Double?

    public init(
        capturedAt: Date = Date(),
        heartRateBPM: Double? = nil,
        hrvSDNNMillis: Double? = nil,
        sleepDurationSeconds: TimeInterval? = nil,
        stepCount: Int? = nil,
        activeEnergyKcal: Double? = nil,
        elevationMeters: Double? = nil
    ) {
        self.capturedAt = capturedAt
        self.heartRateBPM = heartRateBPM
        self.hrvSDNNMillis = hrvSDNNMillis
        self.sleepDurationSeconds = sleepDurationSeconds
        self.stepCount = stepCount
        self.activeEnergyKcal = activeEnergyKcal
        self.elevationMeters = elevationMeters
    }

    public var isEmpty: Bool {
        heartRateBPM == nil &&
        hrvSDNNMillis == nil &&
        sleepDurationSeconds == nil &&
        stepCount == nil &&
        activeEnergyKcal == nil &&
        elevationMeters == nil
    }
}

/// Strictly opt-in mapping from local Apple Watch HealthKit / Altimeter metrics into a designated Curio Collection.
public struct WatchHealthCollectionMapping: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { collectionID }
    public var collectionID: UUID
    public var isEnabled: Bool
    public var dateFieldName: String
    public var heartRateFieldName: String
    public var hrvFieldName: String
    public var sleepDurationFieldName: String
    public var stepsFieldName: String
    public var activeEnergyFieldName: String
    public var elevationFieldName: String

    public init(
        collectionID: UUID,
        isEnabled: Bool = false,
        dateFieldName: String = "Date",
        heartRateFieldName: String = "Heart Rate",
        hrvFieldName: String = "HRV",
        sleepDurationFieldName: String = "Sleep",
        stepsFieldName: String = "Steps",
        activeEnergyFieldName: String = "Active Energy",
        elevationFieldName: String = "Elevation"
    ) {
        self.collectionID = collectionID
        self.isEnabled = isEnabled
        self.dateFieldName = dateFieldName
        self.heartRateFieldName = heartRateFieldName
        self.hrvFieldName = hrvFieldName
        self.sleepDurationFieldName = sleepDurationFieldName
        self.stepsFieldName = stepsFieldName
        self.activeEnergyFieldName = activeEnergyFieldName
        self.elevationFieldName = elevationFieldName
    }
}

// MARK: - 2. 1-Tap Wrist Workflow Presets ("Curio Command Pad")

public enum WatchWorkflowActionKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case createDocument
    case incrementNumericField
    case toggleCheckboxField
    case startStopwatch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .createDocument: return "Quick Log Document"
        case .incrementNumericField: return "Adjust Numeric Counter"
        case .toggleCheckboxField: return "Toggle Habit / Checkbox"
        case .startStopwatch: return "Start Stopwatch Session"
        }
    }

    public var defaultSymbolName: String {
        switch self {
        case .createDocument: return "plus.circle.fill"
        case .incrementNumericField: return "plusminus.circle.fill"
        case .toggleCheckboxField: return "checkmark.circle.fill"
        case .startStopwatch: return "stopwatch.fill"
        }
    }
}

/// Configurable 1-tap Apple Watch button synced encrypted across Mac, iPhone, and Apple Watch.
public struct WatchWorkflowPreset: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var iconName: String
    public var accentHex: String
    public var actionKind: WatchWorkflowActionKind
    public var collectionID: UUID
    public var targetDocumentID: UUID?
    public var targetFieldName: String?
    public var numericDelta: Double
    public var defaultTitleTemplate: String
    public var fieldAssignments: [String: String]
    public var pinCreatedDocument: Bool
    public var stampSensorsOnExecute: Bool
    public var sortOrder: Int

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "",
        iconName: String? = nil,
        accentHex: String = "#007AFF",
        actionKind: WatchWorkflowActionKind = .createDocument,
        collectionID: UUID,
        targetDocumentID: UUID? = nil,
        targetFieldName: String? = nil,
        numericDelta: Double = 1.0,
        defaultTitleTemplate: String = "{DATE}",
        fieldAssignments: [String: String] = [:],
        pinCreatedDocument: Bool = false,
        stampSensorsOnExecute: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName ?? actionKind.defaultSymbolName
        self.accentHex = accentHex
        self.actionKind = actionKind
        self.collectionID = collectionID
        self.targetDocumentID = targetDocumentID
        self.targetFieldName = targetFieldName
        self.numericDelta = numericDelta
        self.defaultTitleTemplate = defaultTitleTemplate
        self.fieldAssignments = fieldAssignments
        self.pinCreatedDocument = pinCreatedDocument
        self.stampSensorsOnExecute = stampSensorsOnExecute
        self.sortOrder = sortOrder
    }

    /// Expands lightweight date/time tokens (`{DATE}`, `{TIME}`, `{NOW}`) locally on device.
    public func resolvedPrimaryTitle(at now: Date = Date()) -> String {
        let trimmed = defaultTitleTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? title : trimmed
        let dateStr = now.formatted(date: .abbreviated, time: .omitted)
        let timeStr = now.formatted(date: .omitted, time: .shortened)
        let dateTimeStr = now.formatted(date: .abbreviated, time: .shortened)
        return base
            .replacingOccurrences(of: "{DATE}", with: dateStr)
            .replacingOccurrences(of: "{TIME}", with: timeStr)
            .replacingOccurrences(of: "{NOW}", with: dateTimeStr)
    }
}

public struct WatchWorkflowExecutionOutcome: Sendable, Equatable {
    public var updatedOrCreatedDocumentID: UUID?
    public var startedStopwatch: WatchStopwatchSession?
    public var confirmationMessage: String

    public init(
        updatedOrCreatedDocumentID: UUID? = nil,
        startedStopwatch: WatchStopwatchSession? = nil,
        confirmationMessage: String
    ) {
        self.updatedOrCreatedDocumentID = updatedOrCreatedDocumentID
        self.startedStopwatch = startedStopwatch
        self.confirmationMessage = confirmationMessage
    }
}

// MARK: - 3. Crash-Safe Document-Bound `.timeInterval` Stopwatch Session

public enum WatchStopwatchCommitMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case accumulateOnDocument
    case createSessionDocument

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .accumulateOnDocument: return "Add to Existing Item"
        case .createSessionDocument: return "Log New Session Item"
        }
    }
}

/// Persistent stopwatch state surviving watchOS backgrounding and app termination.
public struct WatchStopwatchSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var collectionID: UUID
    public var targetDocumentID: UUID?
    public var durationFieldID: UUID?
    public var linkedReferenceFieldID: UUID?
    public var sessionTitle: String
    public var mode: WatchStopwatchCommitMode
    public var sessionStartedAt: Date
    public var lastResumedAt: Date?
    public var accumulatedSecondsBeforeResume: TimeInterval
    public var laps: [TimeInterval]

    public var isRunning: Bool {
        lastResumedAt != nil
    }

    public init(
        id: UUID = UUID(),
        collectionID: UUID,
        targetDocumentID: UUID? = nil,
        durationFieldID: UUID? = nil,
        linkedReferenceFieldID: UUID? = nil,
        sessionTitle: String,
        mode: WatchStopwatchCommitMode = .createSessionDocument,
        now: Date = Date()
    ) {
        self.id = id
        self.collectionID = collectionID
        self.targetDocumentID = targetDocumentID
        self.durationFieldID = durationFieldID
        self.linkedReferenceFieldID = linkedReferenceFieldID
        self.sessionTitle = sessionTitle
        self.mode = mode
        self.sessionStartedAt = now
        self.lastResumedAt = now
        self.accumulatedSecondsBeforeResume = 0
        self.laps = []
    }

    /// Exact elapsed duration at `now` regardless of whether the watchOS UI was suspended.
    public func elapsedSeconds(at now: Date = Date()) -> TimeInterval {
        if let resumed = lastResumedAt {
            return max(0, accumulatedSecondsBeforeResume + now.timeIntervalSince(resumed))
        }
        return max(0, accumulatedSecondsBeforeResume)
    }

    /// Anchor date suitable for `SwiftUI.Text(timerInterval: start...distantFuture, countsDown: false)` when running.
    public func liveTimerAnchorDate(at now: Date = Date()) -> Date {
        now.addingTimeInterval(-elapsedSeconds(at: now))
    }

    public mutating func pause(at now: Date = Date()) {
        guard lastResumedAt != nil else { return }
        accumulatedSecondsBeforeResume = elapsedSeconds(at: now)
        lastResumedAt = nil
    }

    public mutating func resume(at now: Date = Date()) {
        guard lastResumedAt == nil else { return }
        lastResumedAt = now
    }

    public mutating func recordLap(at now: Date = Date()) {
        laps.append(elapsedSeconds(at: now))
    }
}

// MARK: - 4. Deterministic Watch Action, Stopwatch & Health Engine (`WatchCompanionEngine`)

public enum WatchCompanionError: LocalizedError, Sendable, Equatable {
    case collectionNotFound
    case collectionLocked
    case fieldNotFound(String)
    case noTargetDocumentAvailable

    public var errorDescription: String? {
        switch self {
        case .collectionNotFound:
            return "Target collection was not found on this Watch."
        case .collectionLocked:
            return "Unlock this collection first before logging or modifying items."
        case .fieldNotFound(let name):
            return "Field '\(name)' was not found in this collection."
        case .noTargetDocumentAvailable:
            return "No target item available in this collection."
        }
    }
}

public enum WatchCompanionEngine {
    /// Executes a `WatchWorkflowPreset` directly against `CurioDatabase` + `CurioSyncCoordinator`,
    /// recording per-field HLC timestamps for conflict-free sync with Mac and iPhone.
    public static func executeWorkflow(
        _ preset: WatchWorkflowPreset,
        in database: CurioDatabase,
        coordinator: CurioSyncCoordinator,
        isCollectionUnlocked: Bool = true,
        sensorSample: WatchSensorStampSample? = nil,
        now: Date = Date()
    ) throws -> WatchWorkflowExecutionOutcome {
        let allCollections = try database.fetchAllCollections()
        guard let collection = allCollections.first(where: { $0.id == preset.collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        if collection.isLocked && !isCollectionUnlocked {
            throw WatchCompanionError.collectionLocked
        }

        let fields = try database.fetchAllFields()
            .filter { $0.collectionID == collection.id }
            .sorted { $0.sortOrder < $1.sortOrder }

        switch preset.actionKind {
        case .startStopwatch:
            let durationField = resolveDurationField(named: preset.targetFieldName, in: fields)
            let commitMode: WatchStopwatchCommitMode = (preset.targetDocumentID != nil)
                ? .accumulateOnDocument
                : .createSessionDocument
            let session = WatchStopwatchSession(
                collectionID: collection.id,
                targetDocumentID: preset.targetDocumentID,
                durationFieldID: durationField?.id,
                sessionTitle: preset.resolvedPrimaryTitle(at: now),
                mode: commitMode,
                now: now
            )
            return WatchWorkflowExecutionOutcome(
                startedStopwatch: session,
                confirmationMessage: "Started \(preset.title)"
            )

        case .createDocument:
            var values: [UUID: FieldValue] = [:]
            var editedFieldIDs: Set<UUID> = []

            if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
                let resolvedTitle = preset.resolvedPrimaryTitle(at: now)
                values[titleField.id] = .text(resolvedTitle)
                editedFieldIDs.insert(titleField.id)
            }
            if let dateField = fields.first(where: { $0.kind == .date && values[$0.id] == nil }) {
                values[dateField.id] = .date(now)
                editedFieldIDs.insert(dateField.id)
            }

            for (rawName, rawVal) in preset.fieldAssignments {
                guard let field = matchField(named: rawName, in: fields),
                      field.kind != .secret,
                      !field.kind.isComputed else { continue }
                let parsed = FieldValue.parseCSVCell(
                    rawVal,
                    as: field.kind,
                    groupItemKind: field.configuration.groupItemKind ?? .text
                )
                if !parsed.isEmpty {
                    values[field.id] = parsed
                    editedFieldIDs.insert(field.id)
                }
            }

            if preset.stampSensorsOnExecute, let sample = sensorSample, !sample.isEmpty {
                applySensorValues(sample, fields: fields, into: &values, editedFieldIDs: &editedFieldIDs)
            }

            let record = DocumentRecord(
                collectionID: collection.id,
                isFavorite: preset.pinCreatedDocument,
                createdAt: now,
                updatedAt: now,
                values: values
            )
            try database.upsertDocument(record, collectionFields: fields, collectionIsLocked: collection.isLocked)
            coordinator.recordLocalFieldEdits(docID: record.id, editedFieldIDs: editedFieldIDs)

            return WatchWorkflowExecutionOutcome(
                updatedOrCreatedDocumentID: record.id,
                confirmationMessage: "Logged to \(collection.name)"
            )

        case .incrementNumericField:
            let numericKinds: Set<FieldKind> = [.integer, .decimal, .currency, .rating]
            let targetField: FieldDefinition?
            if let explicitName = preset.targetFieldName, !explicitName.isEmpty {
                targetField = matchField(named: explicitName, in: fields)
            } else {
                targetField = fields.first { numericKinds.contains($0.kind) }
            }
            guard let field = targetField else {
                throw WatchCompanionError.fieldNotFound(preset.targetFieldName ?? "Numeric")
            }

            var targetDoc = try resolveTargetOrLatestDocument(
                explicitID: preset.targetDocumentID,
                in: collection,
                fields: fields,
                database: database,
                fallbackTitle: preset.resolvedPrimaryTitle(at: now),
                now: now
            )
            let current = targetDoc.values[field.id]?.numericValue ?? 0
            let updatedNumeric = current + preset.numericDelta
            let newVal: FieldValue
            switch field.kind {
            case .integer:
                newVal = .integer(Int64(updatedNumeric.rounded()))
            case .rating:
                let clamped = max(0, min(5, Int64(updatedNumeric.rounded())))
                newVal = .integer(clamped)
            default:
                newVal = .decimal(updatedNumeric)
            }
            targetDoc.values[field.id] = newVal
            targetDoc.updatedAt = now
            var edited: Set<UUID> = [field.id]
            if preset.stampSensorsOnExecute, let sample = sensorSample, !sample.isEmpty {
                applySensorValues(sample, fields: fields, into: &targetDoc.values, editedFieldIDs: &edited)
            }
            try database.upsertDocument(targetDoc, collectionFields: fields, collectionIsLocked: collection.isLocked)
            coordinator.recordLocalFieldEdits(docID: targetDoc.id, editedFieldIDs: edited)

            return WatchWorkflowExecutionOutcome(
                updatedOrCreatedDocumentID: targetDoc.id,
                confirmationMessage: "\(field.name): \(newVal.formatted(for: field))"
            )

        case .toggleCheckboxField:
            let targetField: FieldDefinition?
            if let explicitName = preset.targetFieldName, !explicitName.isEmpty {
                targetField = matchField(named: explicitName, in: fields)
            } else {
                targetField = fields.first { $0.kind == .checkbox }
            }
            guard let field = targetField else {
                throw WatchCompanionError.fieldNotFound(preset.targetFieldName ?? "Checkbox")
            }

            var targetDoc = try resolveTargetOrLatestDocument(
                explicitID: preset.targetDocumentID,
                in: collection,
                fields: fields,
                database: database,
                fallbackTitle: preset.resolvedPrimaryTitle(at: now),
                now: now
            )
            let wasChecked: Bool
            if case .boolean(true) = targetDoc.values[field.id] {
                wasChecked = true
            } else {
                wasChecked = false
            }
            let nextChecked = !wasChecked
            targetDoc.values[field.id] = .boolean(nextChecked)
            targetDoc.updatedAt = now
            try database.upsertDocument(targetDoc, collectionFields: fields, collectionIsLocked: collection.isLocked)
            coordinator.recordLocalFieldEdits(docID: targetDoc.id, editedFieldIDs: [field.id])

            return WatchWorkflowExecutionOutcome(
                updatedOrCreatedDocumentID: targetDoc.id,
                confirmationMessage: "\(field.name): \(nextChecked ? "Done" : "Unchecked")"
            )
        }
    }

    /// Commits a finished `WatchStopwatchSession` into `CurioDatabase`, either accumulating onto an existing item's
    /// `.timeInterval` field or inserting a new session record (creating a `Duration` `.timeInterval` field if needed).
    @discardableResult
    public static func commitStopwatchSession(
        _ session: WatchStopwatchSession,
        at endDate: Date = Date(),
        in database: CurioDatabase,
        coordinator: CurioSyncCoordinator,
        isCollectionUnlocked: Bool = true,
        sensorSample: WatchSensorStampSample? = nil
    ) throws -> DocumentRecord {
        let allCollections = try database.fetchAllCollections()
        guard let collection = allCollections.first(where: { $0.id == session.collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        if collection.isLocked && !isCollectionUnlocked {
            throw WatchCompanionError.collectionLocked
        }

        var fields = try database.fetchAllFields()
            .filter { $0.collectionID == collection.id }
            .sorted { $0.sortOrder < $1.sortOrder }

        let totalSeconds = max(1, session.elapsedSeconds(at: endDate).rounded())
        let durationField: FieldDefinition
        if let explicitID = session.durationFieldID,
           let found = fields.first(where: { $0.id == explicitID }) {
            durationField = found
        } else if let existingDuration = fields.first(where: { $0.kind == .timeInterval }) {
            durationField = existingDuration
        } else {
            let createdField = FieldDefinition(
                collectionID: collection.id,
                name: "Duration",
                kind: .timeInterval,
                sortOrder: fields.count,
                showInTable: true
            )
            try database.upsertField(createdField)
            fields.append(createdField)
            durationField = createdField
        }

        let (allDocs, _) = try database.fetchAllDocuments()
        if session.mode == .accumulateOnDocument,
           let docID = session.targetDocumentID,
           var existingDoc = allDocs.first(where: { $0.id == docID && $0.collectionID == collection.id }) {
            let priorSeconds = existingDoc.values[durationField.id]?.numericValue ?? 0
            existingDoc.values[durationField.id] = .timeInterval(priorSeconds + totalSeconds)
            existingDoc.updatedAt = endDate
            var edited: Set<UUID> = [durationField.id]
            if let sample = sensorSample, !sample.isEmpty {
                applySensorValues(sample, fields: fields, into: &existingDoc.values, editedFieldIDs: &edited)
            }
            try database.upsertDocument(existingDoc, collectionFields: fields, collectionIsLocked: collection.isLocked)
            coordinator.recordLocalFieldEdits(docID: existingDoc.id, editedFieldIDs: edited)
            return existingDoc
        }

        // Otherwise create a new Session document
        var values: [UUID: FieldValue] = [durationField.id: .timeInterval(totalSeconds)]
        var edited: Set<UUID> = [durationField.id]

        if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
            let cleanTitle = session.sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            values[titleField.id] = .text(cleanTitle.isEmpty ? "Session \(endDate.formatted(date: .abbreviated, time: .shortened))" : cleanTitle)
            edited.insert(titleField.id)
        }

        let dateFields = fields.filter { $0.kind == .date }
        if let startField = dateFields.first(where: { $0.name.localizedCaseInsensitiveContains("start") }) ?? dateFields.first {
            values[startField.id] = .date(session.sessionStartedAt)
            edited.insert(startField.id)
        }
        if let endField = dateFields.first(where: { $0.name.localizedCaseInsensitiveContains("end") }) {
            values[endField.id] = .date(endDate)
            edited.insert(endField.id)
        }

        if let refFieldID = session.linkedReferenceFieldID,
           let targetDocID = session.targetDocumentID,
           let refField = fields.first(where: { $0.id == refFieldID }) {
            if refField.kind == .documentReference {
                values[refField.id] = .documentRef(targetDocID)
                edited.insert(refField.id)
            } else if refField.kind == .documents {
                values[refField.id] = .documentRefs([targetDocID])
                edited.insert(refField.id)
            }
        }

        if let sample = sensorSample, !sample.isEmpty {
            applySensorValues(sample, fields: fields, into: &values, editedFieldIDs: &edited)
        }

        let newDoc = DocumentRecord(
            collectionID: collection.id,
            createdAt: session.sessionStartedAt,
            updatedAt: endDate,
            values: values
        )
        try database.upsertDocument(newDoc, collectionFields: fields, collectionIsLocked: collection.isLocked)
        coordinator.recordLocalFieldEdits(docID: newDoc.id, editedFieldIDs: edited)
        return newDoc
    }

    /// Upserts an opt-in daily HealthKit + sensor summary row into the user's chosen Curio Collection (1 row per calendar day),
    /// auto-provisioning missing numeric/duration fields if needed so setup on Watch is effortless.
    @discardableResult
    public static func upsertDailyHealthSnapshot(
        sample: WatchSensorStampSample,
        mapping: WatchHealthCollectionMapping,
        in database: CurioDatabase,
        coordinator: CurioSyncCoordinator,
        isCollectionUnlocked: Bool = true,
        calendar: Calendar = .current
    ) throws -> DocumentRecord {
        let allCollections = try database.fetchAllCollections()
        guard let collection = allCollections.first(where: { $0.id == mapping.collectionID }) else {
            throw WatchCompanionError.collectionNotFound
        }
        if collection.isLocked && !isCollectionUnlocked {
            throw WatchCompanionError.collectionLocked
        }

        var fields = try database.fetchAllFields()
            .filter { $0.collectionID == collection.id }
            .sorted { $0.sortOrder < $1.sortOrder }

        func ensureField(named name: String, kind: FieldKind) throws -> FieldDefinition {
            if let hit = matchField(named: name, in: fields) {
                return hit
            }
            let created = FieldDefinition(
                collectionID: collection.id,
                name: name,
                kind: kind,
                sortOrder: fields.count,
                showInTable: true
            )
            try database.upsertField(created)
            fields.append(created)
            return created
        }

        let dayStart = calendar.startOfDay(for: sample.capturedAt)
        let dayLabel = dayStart.formatted(date: .abbreviated, time: .omitted)
        let dateField = try ensureField(named: mapping.dateFieldName, kind: .date)

        let (allDocs, _) = try database.fetchAllDocuments()
        let collectionDocs = allDocs.filter { $0.collectionID == collection.id }

        var doc = collectionDocs.first { candidate in
            if case .date(let d) = candidate.values[dateField.id] {
                return calendar.isDate(d, inSameDayAs: dayStart)
            }
            return candidate.primaryTitle(fields: fields) == dayLabel
        } ?? DocumentRecord(
            collectionID: collection.id,
            createdAt: sample.capturedAt,
            updatedAt: sample.capturedAt,
            values: [:]
        )

        var edited: Set<UUID> = [dateField.id]
        doc.values[dateField.id] = .date(dayStart)

        if let titleField = fields.first(where: \.isPrimaryTitle), titleField.id != dateField.id {
            if doc.values[titleField.id]?.isEmpty ?? true {
                doc.values[titleField.id] = .text(dayLabel)
                edited.insert(titleField.id)
            }
        }

        if let hr = sample.heartRateBPM {
            let f = try ensureField(named: mapping.heartRateFieldName, kind: .integer)
            doc.values[f.id] = .integer(Int64(hr.rounded()))
            edited.insert(f.id)
        }
        if let hrv = sample.hrvSDNNMillis {
            let f = try ensureField(named: mapping.hrvFieldName, kind: .decimal)
            doc.values[f.id] = .decimal((hrv * 10).rounded() / 10)
            edited.insert(f.id)
        }
        if let sleep = sample.sleepDurationSeconds {
            let f = try ensureField(named: mapping.sleepDurationFieldName, kind: .timeInterval)
            doc.values[f.id] = .timeInterval(sleep)
            edited.insert(f.id)
        }
        if let steps = sample.stepCount {
            let f = try ensureField(named: mapping.stepsFieldName, kind: .integer)
            doc.values[f.id] = .integer(Int64(steps))
            edited.insert(f.id)
        }
        if let kcal = sample.activeEnergyKcal {
            let f = try ensureField(named: mapping.activeEnergyFieldName, kind: .integer)
            doc.values[f.id] = .integer(Int64(kcal.rounded()))
            edited.insert(f.id)
        }
        if let elev = sample.elevationMeters {
            let f = try ensureField(named: mapping.elevationFieldName, kind: .decimal)
            doc.values[f.id] = .decimal((elev * 10).rounded() / 10)
            edited.insert(f.id)
        }

        doc.updatedAt = sample.capturedAt
        try database.upsertDocument(doc, collectionFields: fields, collectionIsLocked: collection.isLocked)
        coordinator.recordLocalFieldEdits(docID: doc.id, editedFieldIDs: edited)
        return doc
    }

    // MARK: - Private Field Helpers

    private static func matchField(named query: String, in fields: [FieldDefinition]) -> FieldDefinition? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = fields.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return exact
        }
        return fields.first { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    private static func resolveDurationField(named query: String?, in fields: [FieldDefinition]) -> FieldDefinition? {
        if let query, let matched = matchField(named: query, in: fields), matched.kind == .timeInterval {
            return matched
        }
        return fields.first { $0.kind == .timeInterval }
    }

    private static func resolveTargetOrLatestDocument(
        explicitID: UUID?,
        in collection: CollectionSchema,
        fields: [FieldDefinition],
        database: CurioDatabase,
        fallbackTitle: String,
        now: Date
    ) throws -> DocumentRecord {
        let (allDocs, _) = try database.fetchAllDocuments()
        let colDocs = allDocs
            .filter { $0.collectionID == collection.id }
            .sorted { $0.updatedAt > $1.updatedAt }

        if let explicitID, let found = colDocs.first(where: { $0.id == explicitID }) {
            return found
        }
        if let mostRecent = colDocs.first {
            return mostRecent
        }
        var initialValues: [UUID: FieldValue] = [:]
        if let titleField = fields.first(where: \.isPrimaryTitle) ?? fields.first(where: { $0.kind == .text }) {
            initialValues[titleField.id] = .text(fallbackTitle)
        }
        return DocumentRecord(
            collectionID: collection.id,
            createdAt: now,
            updatedAt: now,
            values: initialValues
        )
    }

    private static func applySensorValues(
        _ sample: WatchSensorStampSample,
        fields: [FieldDefinition],
        into values: inout [UUID: FieldValue],
        editedFieldIDs: inout Set<UUID>
    ) {
        if let hr = sample.heartRateBPM,
           let f = matchField(named: "Heart Rate", in: fields) ?? matchField(named: "BPM", in: fields) {
            values[f.id] = f.kind == .integer ? .integer(Int64(hr.rounded())) : .decimal(hr)
            editedFieldIDs.insert(f.id)
        }
        if let elev = sample.elevationMeters,
           let f = matchField(named: "Elevation", in: fields) ?? matchField(named: "Altitude", in: fields) {
            values[f.id] = f.kind == .integer ? .integer(Int64(elev.rounded())) : .decimal((elev * 10).rounded() / 10)
            editedFieldIDs.insert(f.id)
        }
        if let steps = sample.stepCount,
           let f = matchField(named: "Steps", in: fields) {
            values[f.id] = .integer(Int64(steps))
            editedFieldIDs.insert(f.id)
        }
    }
}

// MARK: - 5. Privacy-Hardened Complications & Smart Stack Snapshot (`WatchComplicationSnapshot`)

public struct WatchComplicationCollectionCard: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var displayTitle: String
    public var iconName: String
    public var accentHex: String
    public var itemCount: Int
    public var formattedItemCount: String
    public var primaryRollupLabel: String
    public var primaryRollupValue: String
    /// Optional 0.0...1.0 closed-ring progress (e.g. `percentTrue` habit completion).
    public var gaugeProgress: Double?
    public var topItemPreview: String?
    /// `true` when the source collection is locked; forces `.privacySensitive()` redaction on Always-On Watch faces.
    public var isPrivacyRedacted: Bool

    public init(
        id: UUID,
        displayTitle: String,
        iconName: String,
        accentHex: String,
        itemCount: Int,
        formattedItemCount: String,
        primaryRollupLabel: String,
        primaryRollupValue: String,
        gaugeProgress: Double? = nil,
        topItemPreview: String? = nil,
        isPrivacyRedacted: Bool = false
    ) {
        self.id = id
        self.displayTitle = displayTitle
        self.iconName = iconName
        self.accentHex = accentHex
        self.itemCount = itemCount
        self.formattedItemCount = formattedItemCount
        self.primaryRollupLabel = primaryRollupLabel
        self.primaryRollupValue = primaryRollupValue
        self.gaugeProgress = gaugeProgress
        self.topItemPreview = topItemPreview
        self.isPrivacyRedacted = isPrivacyRedacted
    }
}

public struct WatchComplicationSnapshot: Codable, Hashable, Sendable {
    public static let appGroupIdentifier = "group.com.curiodb.watch"
    public static let snapshotFileName = "curio_watch_complication_snapshot_v1.json"

    public var generatedAt: Date
    public var cards: [WatchComplicationCollectionCard]
    public var activeStopwatchTitle: String?
    public var activeStopwatchAnchorDate: Date?
    public var activeStopwatchPausedElapsed: TimeInterval?
    public var topWorkflowTitle: String?
    public var topWorkflowID: UUID?

    public init(
        generatedAt: Date = Date(),
        cards: [WatchComplicationCollectionCard] = [],
        activeStopwatchTitle: String? = nil,
        activeStopwatchAnchorDate: Date? = nil,
        activeStopwatchPausedElapsed: TimeInterval? = nil,
        topWorkflowTitle: String? = nil,
        topWorkflowID: UUID? = nil
    ) {
        self.generatedAt = generatedAt
        self.cards = cards
        self.activeStopwatchTitle = activeStopwatchTitle
        self.activeStopwatchAnchorDate = activeStopwatchAnchorDate
        self.activeStopwatchPausedElapsed = activeStopwatchPausedElapsed
        self.topWorkflowTitle = topWorkflowTitle
        self.topWorkflowID = topWorkflowID
    }

    /// Builds a secret-free, privacy-safe WidgetKit snapshot from hydrated collections, fields, and documents.
    /// Locked collections never leak real titles, item counts, or document previews into WidgetKit's timeline cache.
    public static func build(
        collections: [CollectionSchema],
        fieldsByCollection: [UUID: [FieldDefinition]],
        documentsByCollection: [UUID: [DocumentRecord]],
        formulaContext: FormulaEvaluationContext,
        unlockedCollectionIDs: Set<UUID>,
        activeStopwatch: WatchStopwatchSession? = nil,
        workflows: [WatchWorkflowPreset] = [],
        useBlindAliases: Bool = CurioPrivacyPolicy.shared.useBlindShortcutAliases,
        now: Date = Date()
    ) -> WatchComplicationSnapshot {
        var builtCards: [WatchComplicationCollectionCard] = []

        for col in collections.sorted(by: { $0.sortOrder < $1.sortOrder }).prefix(8) {
            if col.isLocked {
                // Never persist decrypted titles, counts, or values of locked vaults into WidgetKit timeline snapshots!
                let safeLabel = useBlindAliases ? col.shortcutsDisplayTitle(useBlindAlias: true) : "Locked Vault"
                builtCards.append(
                    WatchComplicationCollectionCard(
                        id: col.id,
                        displayTitle: safeLabel,
                        iconName: "lock.fill",
                        accentHex: col.accentHex,
                        itemCount: 0,
                        formattedItemCount: "Locked",
                        primaryRollupLabel: "Vault",
                        primaryRollupValue: "Locked",
                        gaugeProgress: nil,
                        topItemPreview: nil,
                        isPrivacyRedacted: true
                    )
                )
                continue
            }

            let fields = (fieldsByCollection[col.id] ?? []).filter { $0.kind != .secret }
            let docs = documentsByCollection[col.id] ?? []
            let countLabel = col.formattedItemCount(docs.count)

            var rollupLabel = col.resolvedItemPluralCapitalized
            var rollupValue = "\(docs.count)"
            var gauge: Double? = nil

            if let summaryEntry = col.summaryEntries.first {
                let targetField = summaryEntry.fieldID.flatMap { fid in fields.first(where: { $0.id == fid }) }
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: summaryEntry.function,
                    field: targetField,
                    documents: docs,
                    context: formulaContext
                )
                rollupLabel = summaryEntry.title
                if summaryEntry.function == .percentTrue, let pct = agg.numericValue {
                    rollupValue = "\(Int(pct.rounded()))%"
                    gauge = max(0, min(1, pct / 100.0))
                } else if let targetField {
                    rollupValue = agg.formatted(for: targetField)
                } else {
                    rollupValue = agg.stringValue
                }
            } else if let checkboxField = fields.first(where: { $0.kind == .checkbox }), !docs.isEmpty {
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: .percentTrue,
                    field: checkboxField,
                    documents: docs,
                    context: formulaContext
                )
                if let pct = agg.numericValue {
                    rollupLabel = checkboxField.name
                    rollupValue = "\(Int(pct.rounded()))%"
                    gauge = max(0, min(1, pct / 100.0))
                }
            } else if let currencyField = fields.first(where: { $0.kind == .currency }), !docs.isEmpty {
                let agg = FormulaAndSummaryEngine.computeAggregate(
                    function: .sum,
                    field: currencyField,
                    documents: docs,
                    context: formulaContext
                )
                rollupLabel = currencyField.name
                rollupValue = agg.formatted(for: currencyField)
            }

            let previewDoc = docs.first(where: \.isFavorite) ?? docs.first
            let previewTitle = previewDoc.map { $0.primaryTitle(fields: fields) }

            builtCards.append(
                WatchComplicationCollectionCard(
                    id: col.id,
                    displayTitle: col.name,
                    iconName: col.iconName,
                    accentHex: col.accentHex,
                    itemCount: docs.count,
                    formattedItemCount: countLabel,
                    primaryRollupLabel: rollupLabel,
                    primaryRollupValue: rollupValue,
                    gaugeProgress: gauge,
                    topItemPreview: previewTitle,
                    isPrivacyRedacted: false
                )
            )
        }

        let stopwatchTitle = activeStopwatch?.sessionTitle
        let stopwatchAnchor = (activeStopwatch?.isRunning == true) ? activeStopwatch?.liveTimerAnchorDate(at: now) : nil
        let stopwatchPaused = (activeStopwatch?.isRunning == false) ? activeStopwatch?.elapsedSeconds(at: now) : nil
        let firstWorkflow = workflows.sorted(by: { $0.sortOrder < $1.sortOrder }).first

        return WatchComplicationSnapshot(
            generatedAt: now,
            cards: builtCards,
            activeStopwatchTitle: stopwatchTitle,
            activeStopwatchAnchorDate: stopwatchAnchor,
            activeStopwatchPausedElapsed: stopwatchPaused,
            topWorkflowTitle: firstWorkflow?.title,
            topWorkflowID: firstWorkflow?.id
        )
    }

    /// Writes the redacted snapshot to the shared App Group container when accessible,
    /// gracefully falling back to `fallbackDirectoryURL` in unentitled ad-hoc, Simulator, or `swift test` runs.
    public func save(fallbackDirectoryURL: URL? = nil, preferFallbackInTests: Bool = false) throws {
        let data = try JSONEncoder().encode(self)
        if !preferFallbackInTests,
           let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier) {
            do {
                try FileManager.default.createDirectory(at: groupDir, withIntermediateDirectories: true)
                let fileURL = groupDir.appendingPathComponent(Self.snapshotFileName)
                try data.write(to: fileURL, options: .atomic)
                if let fallbackDirectoryURL {
                    try? FileManager.default.createDirectory(at: fallbackDirectoryURL, withIntermediateDirectories: true)
                    try? data.write(to: fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName), options: .atomic)
                }
                return
            } catch {
                // Unentitled or sandboxed environment; fall through to fallbackDirectoryURL
            }
        }
        guard let fallbackDirectoryURL else { return }
        try FileManager.default.createDirectory(at: fallbackDirectoryURL, withIntermediateDirectories: true)
        let fileURL = fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)
        try data.write(to: fileURL, options: .atomic)
    }

    public static func load(fallbackDirectoryURL: URL? = nil) -> WatchComplicationSnapshot? {
        if let groupDir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier),
           let data = try? Data(contentsOf: groupDir.appendingPathComponent(Self.snapshotFileName)),
           let decoded = try? JSONDecoder().decode(WatchComplicationSnapshot.self, from: data) {
            return decoded
        }
        guard let fallbackDirectoryURL,
              let data = try? Data(contentsOf: fallbackDirectoryURL.appendingPathComponent(Self.snapshotFileName)) else {
            return nil
        }
        return try? JSONDecoder().decode(WatchComplicationSnapshot.self, from: data)
    }
}
