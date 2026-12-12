import CurioCore
import Foundation
#if canImport(HealthKit)
import HealthKit
#endif
#if canImport(CoreMotion)
import CoreMotion
#endif

/// Strictly opt-in, local-only Apple Watch HealthKit & Barometric Altimeter reader.
/// Zero background telemetry or cloud uploads; samples are read only upon explicit user action
/// and written directly into the user's local SQLite / AES-256-GCM Curio vault.
public final class WatchHealthAndSensorService: @unchecked Sendable {
    public static let shared = WatchHealthAndSensorService()

    #if canImport(HealthKit)
    private let healthStore: HKHealthStore? = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
    #endif

    private init() {}

    public var isHealthDataSupported: Bool {
        #if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    /// Requests read-only HealthKit authorization for Curio's daily recovery & contextual metrics.
    public func requestReadAuthorizationIfNeeded() async -> Bool {
        #if canImport(HealthKit)
        guard let store = healthStore else { return false }
        var readTypes: Set<HKObjectType> = []
        if let hr = HKQuantityType.quantityType(forIdentifier: .heartRate) { readTypes.insert(hr) }
        if let hrv = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { readTypes.insert(hrv) }
        if let steps = HKQuantityType.quantityType(forIdentifier: .stepCount) { readTypes.insert(steps) }
        if let kcal = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { readTypes.insert(kcal) }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { readTypes.insert(sleep) }

        guard !readTypes.isEmpty else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    /// Captures a fast contextual stamp (latest Heart Rate + today's Steps) when logging a workflow or finishing a timer.
    public func captureLiveContextualSample() async -> WatchSensorStampSample {
        _ = await requestReadAuthorizationIfNeeded()
        async let hr = fetchMostRecentQuantity(.heartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        async let steps = fetchTodayCumulativeSum(.stepCount, unit: .count())
        let resolvedHR = await hr
        let resolvedSteps = await steps.map { Int($0.rounded()) }
        return WatchSensorStampSample(
            capturedAt: Date(),
            heartRateBPM: resolvedHR,
            stepCount: resolvedSteps
        )
    }

    /// Captures a full daily recovery & activity snapshot (HR, HRV, Sleep Duration, Steps, Active Energy).
    public func captureDailyHealthSnapshot() async -> WatchSensorStampSample {
        _ = await requestReadAuthorizationIfNeeded()
        async let hr = fetchMostRecentQuantity(.heartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        async let hrv = fetchMostRecentQuantity(.heartRateVariabilitySDNN, unit: HKUnit.secondUnit(with: .milli))
        async let steps = fetchTodayCumulativeSum(.stepCount, unit: .count())
        async let energy = fetchTodayCumulativeSum(.activeEnergyBurned, unit: .kilocalorie())
        async let sleep = fetchRecentSleepDurationSeconds()

        return await WatchSensorStampSample(
            capturedAt: Date(),
            heartRateBPM: hr,
            hrvSDNNMillis: hrv,
            sleepDurationSeconds: sleep,
            stepCount: steps.map { Int($0.rounded()) },
            activeEnergyKcal: energy
        )
    }

    // MARK: - Private HealthKit Queries

    #if canImport(HealthKit)
    private func fetchMostRecentQuantity(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let store = healthStore,
              let qType = HKQuantityType.quantityType(forIdentifier: id) else { return nil }

        return await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(
                sampleType: qType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sort]
            ) { _, samples, _ in
                let val = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
                continuation.resume(returning: val)
            }
            store.execute(query)
        }
    }

    private func fetchTodayCumulativeSum(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        guard let store = healthStore,
              let qType = HKQuantityType.quantityType(forIdentifier: id) else { return nil }

        let startOfDay = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: Date(), options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: qType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, stats, _ in
                let sum = stats?.sumQuantity()?.doubleValue(for: unit)
                continuation.resume(returning: sum)
            }
            store.execute(query)
        }
    }

    private func fetchRecentSleepDurationSeconds() async -> TimeInterval? {
        guard let store = healthStore,
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }

        let now = Date()
        let windowStart = now.addingTimeInterval(-24 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: now, options: [])

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, _ in
                let catSamples = (samples as? [HKCategorySample]) ?? []
                let asleepValues: Set<Int> = [
                    HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                    HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                    HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                    HKCategoryValueSleepAnalysis.asleepREM.rawValue
                ]
                let total = catSamples
                    .filter { asleepValues.contains($0.value) }
                    .reduce(0.0) { $0 + max(0, $1.endDate.timeIntervalSince($1.startDate)) }
                continuation.resume(returning: total > 0 ? total : nil)
            }
            store.execute(query)
        }
    }
    #else
    private func fetchMostRecentQuantity(_ id: String, unit: String) async -> Double? { nil }
    private func fetchTodayCumulativeSum(_ id: String, unit: String) async -> Double? { nil }
    private func fetchRecentSleepDurationSeconds() async -> TimeInterval? { nil }
    #endif
}
