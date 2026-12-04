import Foundation
import MT760Protocol
import SwiftUI

@MainActor
@Observable
final class ControlModel {
    private let transport = HIDTransport()
    private var pendingStatus: (UUID, LiveStatus)?
    private var removedSession: UUID?

    private(set) var discovery: DeviceDiscovery = .disconnected
    private(set) var liveStatus: LiveStatus?
    private(set) var hasInputMonitoring = HIDTransport.inputMonitoringGranted
    private(set) var busy = false
    private(set) var error: String?
    var draft: DPISettings?

    var snapshot: DeviceSnapshot? {
        guard case .hardware(let snapshot) = discovery else { return nil }
        return snapshot
    }

    var batteryLabel: String {
        guard let status = liveStatus else { return "等待上报" }
        return status.batteryPercent.map { "\($0)%" } ?? "电量不可用"
    }

    func checkPermission() async {
        let wasGranted = hasInputMonitoring
        hasInputMonitoring = HIDTransport.inputMonitoringGranted
        if snapshot == nil || (!wasGranted && hasInputMonitoring) { await refresh() }
    }

    func refresh() async {
        await perform {
            try await self.load()
        }
    }

    func setPolling(_ rate: PollingRate) async {
        guard let snapshot, snapshot.polling.rate(for: snapshot.connection) != rate else { return }
        await perform {
            let polling = try await self.transport.setPolling(rate, session: snapshot.session)
            self.updateSnapshot { $0.polling = polling }
        }
    }

    func applyDPI() async {
        guard let snapshot, let draft else { return }
        await perform {
            let dpi = try await self.transport.setDPI(draft, session: snapshot.session)
            if self.updateSnapshot({ $0.dpi = dpi }) { self.draft = dpi }
        }
    }

    func setActiveGear(_ index: Int) async {
        guard let snapshot else { return }
        await perform {
            let dpi = try await self.transport.setActiveGear(index, session: snapshot.session)
            guard self.updateSnapshot({ $0.dpi = dpi }) else { return }
            if let draft, draft.activeGear == snapshot.dpi.activeGear, index < draft.enabledCount {
                self.draft?.activeGear = index
            }
        }
    }

    func save(_ binding: KeyBinding, for key: PhysicalKey, session: UUID) async -> Bool {
        guard snapshot?.session == session else { return false }
        return await perform {
            try await self.transport.setBinding(binding, for: key, session: session)
            self.updateSnapshot { $0.bindings[key.rawValue] = binding }
        }
    }

    func reset() async {
        guard let snapshot else { return }
        await perform {
            try await self.transport.reset(session: snapshot.session)
            try await self.load()
        }
    }

    private func load() async throws {
        hasInputMonitoring = HIDTransport.inputMonitoringGranted
        if snapshot != nil { discovery = .disconnected }
        draft = nil
        liveStatus = nil
        pendingStatus = nil
        removedSession = nil
        let updated: DeviceDiscovery
        do {
            updated = try await transport.refresh(onStatus: { [weak self] session, status in
                Task { @MainActor in
                    guard let self else { return }
                    if self.snapshot?.session == session {
                        self.liveStatus = status
                    } else if self.snapshot == nil {
                        self.pendingStatus = (session, status)
                    }
                }
            }, onRemoval: { [weak self] session in
                Task { @MainActor in
                    guard let self else { return }
                    self.removedSession = session
                    if self.snapshot?.session == session {
                        self.discovery = .disconnected
                        self.draft = nil
                        self.liveStatus = nil
                        await self.refresh()
                    }
                }
            })
        } catch {
            discovery = .disconnected
            throw error
        }
        defer { pendingStatus = nil }
        if case .hardware(let snapshot) = updated {
            guard removedSession != snapshot.session else {
                discovery = .disconnected
                return
            }
            draft = snapshot.dpi
            if let (session, status) = pendingStatus, session == snapshot.session { liveStatus = status }
        }
        discovery = updated
    }

    @discardableResult
    private func updateSnapshot(_ update: (inout DeviceSnapshot) -> Void) -> Bool {
        guard var snapshot else { return false }
        update(&snapshot)
        discovery = .hardware(snapshot)
        return true
    }

    @discardableResult
    private func perform(_ operation: () async throws -> Void) async -> Bool {
        guard !busy else { return false }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await operation()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}
