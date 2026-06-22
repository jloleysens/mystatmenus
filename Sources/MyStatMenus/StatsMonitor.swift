import Foundation
import MyStatMenusCore

@MainActor
final class StatsMonitor: ObservableObject {
    static let sampleIntervalSeconds = StatsConfiguration.sampleIntervalSeconds
    static let visualUpdateIntervalSeconds = StatsConfiguration.visualUpdateIntervalSeconds

    @Published private(set) var snapshot = StatsSnapshot.empty

    private let sampler = SystemStatsSampler()
    private let collector = ExpensiveStatsCollector()
    private var sampleTask: Task<Void, Never>?
    private var processTask: Task<Void, Never>?
    private var publicIPTask: Task<Void, Never>?
    private var sampledSnapshot = StatsSnapshot.empty
    private var samplesSinceVisualUpdate = 0

    init() {
        sampleAndPublish()
        sampleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Self.sampleIntervalSeconds * 1_000_000_000))
                self?.sampleAndPublishIfNeeded()
            }
        }
        publicIPTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshPublicIP()
                try? await Task.sleep(nanoseconds: UInt64(StatsConfiguration.publicIPRefreshIntervalSeconds * 1_000_000_000))
            }
        }
    }

    deinit {
        sampleTask?.cancel()
        processTask?.cancel()
        publicIPTask?.cancel()
    }

    func setProcessSamplingEnabled(_ isEnabled: Bool) {
        if isEnabled {
            startProcessSamplingIfNeeded()
        } else {
            stopProcessSampling()
        }
    }

    private func sampleAndPublish() {
        sample()
        publish()
    }

    private func sampleAndPublishIfNeeded() {
        sample()
        samplesSinceVisualUpdate += 1

        guard samplesSinceVisualUpdate >= StatsConfiguration.samplesPerVisualUpdate else {
            return
        }

        publish()
    }

    private func sample() {
        sampledSnapshot = sampledSnapshot.appending(sampler.sample(), maxSamples: StatsConfiguration.maxHistorySamples)
    }

    private func startProcessSamplingIfNeeded() {
        guard processTask == nil else {
            return
        }

        processTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshProcesses()
                try? await Task.sleep(nanoseconds: UInt64(StatsConfiguration.processSampleIntervalSeconds * 1_000_000_000))
            }
        }
    }

    private func stopProcessSampling() {
        processTask?.cancel()
        processTask = nil
    }

    private func refreshProcesses() async {
        let cpu = await collector.cpuProcesses(limit: StatsConfiguration.maxProcessRows)
        let network = await collector.networkProcesses(limit: StatsConfiguration.maxProcessRows)
        sampledSnapshot = sampledSnapshot.merging(topCPUProcesses: cpu, topNetworkProcesses: network)
        publish()
    }

    private func refreshPublicIP() async {
        guard let ip = await collector.publicIP() else {
            return
        }
        sampledSnapshot = sampledSnapshot.merging(publicIPv4: ip)
        publish()
    }

    private func publish() {
        snapshot = sampledSnapshot
        samplesSinceVisualUpdate = 0
    }
}
