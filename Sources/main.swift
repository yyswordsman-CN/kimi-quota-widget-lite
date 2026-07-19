import AppKit
import Darwin
import ServiceManagement
import WidgetKit

if CommandLine.arguments.contains("--unregister-login") {
    do {
        try SMAppService.mainApp.unregister()
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Failed to unregister login item: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

if CommandLine.arguments.contains("--self-test") {
    exit(runSelfTest())
}

if CommandLine.arguments.contains("--reload-widgets") {
    WidgetCenter.shared.reloadTimelines(ofKind: kimiHelperWidgetKind)
    RunLoop.current.run(until: Date().addingTimeInterval(1))
    exit(0)
}

let app = NSApplication.shared
let appDelegate = AppDelegate()
app.delegate = appDelegate
app.run()

private func runSelfTest() -> Int32 {
    // Live response shape captured from https://api.kimi.com/coding/v1/usages.
    let usageData = """
    {"user":{"userId":"u1","region":"REGION_CN","membership":{"level":"LEVEL_ADVANCED"},"businessId":""},"usage":{"limit":"100","used":"3","remaining":"97","resetTime":"2026-07-26T00:48:10.191705Z"},"limits":[{"window":{"duration":300,"timeUnit":"TIME_UNIT_MINUTE"},"detail":{"limit":"100","used":"13","remaining":"87","resetTime":"2026-07-19T05:48:10.191705Z"}}],"parallel":{"limit":"30","details":["id"]},"totalQuota":{"limit":"100","remaining":"99"},"authentication":{"method":"METHOD_ACCESS_TOKEN","scope":"FEATURE_CODING"},"subType":"TYPE_PURCHASE"}
    """.data(using: .utf8)!
    let usage = makeKimiUsageSnapshot(from: usageData, fetchedAt: Date(timeIntervalSince1970: 0))
    let limit = usage?.limits.first
    let expectedReset = ISO8601DateFormatter()
    expectedReset.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let fiveHourReset = expectedReset.date(from: "2026-07-19T05:48:10.191705Z")
    let weeklyReset = expectedReset.date(from: "2026-07-26T00:48:10.191705Z")

    let widgetSnapshot = WidgetQuotaSnapshot(
        windows: [
            WidgetQuotaWindow(
                id: "kimi-0",
                name: "Kimi",
                planType: "Advanced",
                remainingPercent: 87,
                windowDurationMins: 300,
                resetsAt: fiveHourReset
            ),
            WidgetQuotaWindow(
                id: "kimi-1",
                name: "Kimi",
                planType: "Advanced",
                remainingPercent: 97,
                windowDurationMins: 10080,
                resetsAt: weeklyReset
            )
        ],
        resetCredits: 0,
        fetchedAt: Date(timeIntervalSince1970: 0)
    )
    let encoded = try? JSONEncoder().encode(widgetSnapshot)
    let decoded = encoded.flatMap { try? JSONDecoder().decode(WidgetQuotaSnapshot.self, from: $0) }

    // Numeric (non-string) fields must parse too — the upstream payload has drifted before.
    let numericData = """
    {"usage":{"limit":100,"remaining":50,"resetTime":"2026-07-26T00:48:10Z"}}
    """.data(using: .utf8)!
    let numericOnly = makeKimiUsageSnapshot(from: numericData, fetchedAt: Date(timeIntervalSince1970: 0))

    guard limit?.id == "kimi",
          limit?.name == "Kimi",
          limit?.planType == "Advanced",
          limit?.primary?.remainingPercent == 87,
          limit?.primary?.windowDurationMins == 300,
          limit?.primary?.resetsAt == fiveHourReset,
          limit?.secondary?.remainingPercent == 97,
          limit?.secondary?.windowDurationMins == 10080,
          limit?.secondary?.resetsAt == weeklyReset,
          usage?.resetCredits == 0,
          numericOnly?.limits.first?.secondary?.remainingPercent == 50,
          numericOnly?.limits.first?.primary == nil,
          decoded == widgetSnapshot,
          kimiPlanLabel("LEVEL_ADVANCED") == "Advanced",
          kimiPlanLabel("LEVEL_UNKNOWN_TIER") == "Unknown Tier",
          formatQuotaPercent(85) == "85%",
          formatCompactResetDistance(
              until: Date(timeIntervalSince1970: 13_600),
              from: Date(timeIntervalSince1970: 10_000),
              isChinese: true
          ) == "1:00" else {
        FileHandle.standardError.write(Data("self-test failed\n".utf8))
        return 1
    }

    FileHandle.standardOutput.write(Data("self-test passed\n".utf8))
    return 0
}
