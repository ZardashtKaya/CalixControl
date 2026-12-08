import Foundation

/// Single point-in-time dual-probe HTTP round-trip latency measurement
/// (local Calix gateway LAN RTT + optional public internet WAN RTT).
struct LatencyMeasurement: Identifiable, Codable, Sendable, Hashable {
    let id: UUID
    let timestamp: Date
    /// Round-trip HTTP latency to the local Calix gateway in milliseconds (`nil` if unreachable).
    let gatewayMs: Double?
    /// Round-trip HTTPS latency to a public probe endpoint in milliseconds (`nil` if skipped or unreachable).
    let internetMs: Double?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        gatewayMs: Double?,
        internetMs: Double? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.gatewayMs = gatewayMs
        self.internetMs = internetMs
    }

    var isGatewayReachable: Bool { gatewayMs != nil }
    var isInternetReachable: Bool { internetMs != nil }

    /// Converts the gateway RTT reading into a `LatencySample` for `LatencySparklineChart`.
    var gatewayChartSample: LatencySample? {
        guard let ms = gatewayMs else { return nil }
        return LatencySample(id: id, timestamp: timestamp, latencyMs: ms)
    }

    /// Converts the internet RTT reading into a `LatencySample` for `LatencySparklineChart`.
    var internetChartSample: LatencySample? {
        guard let ms = internetMs else { return nil }
        return LatencySample(id: id, timestamp: timestamp, latencyMs: ms)
    }
}

/// Aggregated statistics computed over a sliding window of `LatencyMeasurement` readings.
struct LatencySummary: Sendable, Hashable {
    let latestGatewayMs: Double?
    let minGatewayMs: Double?
    let avgGatewayMs: Double?
    let maxGatewayMs: Double?
    let latestInternetMs: Double?
    let avgInternetMs: Double?
    let gatewayLossPercent: Double
    let sampleCount: Int

    static let empty = LatencySummary(
        latestGatewayMs: nil,
        minGatewayMs: nil,
        avgGatewayMs: nil,
        maxGatewayMs: nil,
        latestInternetMs: nil,
        avgInternetMs: nil,
        gatewayLossPercent: 0,
        sampleCount: 0
    )
}

/// Measures direct HTTP round-trip latency to the local Calix gateway and an optional
/// public internet endpoint (Cloudflare `1.1.1.1` trace by default) for live telemetry charts.
actor LANSpeedMonitor {
    static let defaultInternetProbeURL = URL(string: "https://1.1.1.1/cdn-cgi/trace")!

    private let session: URLSession
    private let clock = ContinuousClock()

    init(timeout: TimeInterval = 4.0) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        self.session = URLSession(configuration: config)
    }

    /// Executes a single concurrent measurement of gateway LAN RTT and optional internet WAN RTT.
    func measureOnce(
        gatewayHost: String,
        includeInternetProbe: Bool = true,
        internetProbeURL: URL = LANSpeedMonitor.defaultInternetProbeURL
    ) async -> LatencyMeasurement {
        let gatewayURL = normalizedGatewayURL(from: gatewayHost)

        async let gatewayRTT: Double? = {
            guard let url = gatewayURL else { return nil }
            return await self.measureHTTP(url: url, method: "GET")
        }()

        async let internetRTT: Double? = {
            guard includeInternetProbe else { return nil }
            return await self.measureHTTP(url: internetProbeURL, method: "GET")
        }()

        let (gw, wan) = await (gatewayRTT, internetRTT)
        return LatencyMeasurement(timestamp: Date(), gatewayMs: gw, internetMs: wan)
    }

    /// Streams periodic `LatencyMeasurement` readings until the consuming task is cancelled.
    nonisolated func monitorStream(
        gatewayHost: String,
        interval: Duration = .seconds(2),
        includeInternetProbe: Bool = true,
        internetProbeURL: URL = LANSpeedMonitor.defaultInternetProbeURL
    ) -> AsyncStream<LatencyMeasurement> {
        AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    let sample = await self.measureOnce(
                        gatewayHost: gatewayHost,
                        includeInternetProbe: includeInternetProbe,
                        internetProbeURL: internetProbeURL
                    )
                    continuation.yield(sample)
                    do {
                        try await Task.sleep(for: interval)
                    } catch {
                        break
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    /// Computes min / avg / max / packet-loss summary over a measurement history.
    static func summarize(_ samples: [LatencyMeasurement]) -> LatencySummary {
        guard !samples.isEmpty else { return .empty }

        let gwValues = samples.compactMap(\.gatewayMs)
        let wanValues = samples.compactMap(\.internetMs)
        let dropped = samples.count - gwValues.count
        let lossPct = (Double(dropped) / Double(samples.count)) * 100.0

        return LatencySummary(
            latestGatewayMs: samples.last?.gatewayMs,
            minGatewayMs: gwValues.min(),
            avgGatewayMs: gwValues.isEmpty ? nil : gwValues.reduce(0, +) / Double(gwValues.count),
            maxGatewayMs: gwValues.max(),
            latestInternetMs: samples.last?.internetMs,
            avgInternetMs: wanValues.isEmpty ? nil : wanValues.reduce(0, +) / Double(wanValues.count),
            gatewayLossPercent: lossPct,
            sampleCount: samples.count
        )
    }

    // MARK: - Private Helpers

    private func normalizedGatewayURL(from host: String) -> URL? {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
            ? trimmed
            : "http://\(trimmed)"
        return URL(string: withScheme)
    }

    private func measureHTTP(url: URL, method: String) async -> Double? {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("close", forHTTPHeaderField: "Connection")

        let start = clock.now
        do {
            let (_, response) = try await session.data(for: request)
            let elapsed = clock.now - start
            guard response is HTTPURLResponse else { return nil }
            let seconds = Double(elapsed.components.seconds)
            let attoseconds = Double(elapsed.components.attoseconds) / 1e18
            return (seconds + attoseconds) * 1000.0
        } catch {
            return nil
        }
    }
}
