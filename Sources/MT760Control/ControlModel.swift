import Foundation
import MT760Protocol
import SwiftUI

@MainActor
@Observable
final class ControlModel {
    private let transport = HIDTransport()
    private var pendingStatus: (UUID, LiveStatus)?
    private var removedSession: UUID?

    private(set) var snapshot: DeviceSnapshot?
    private(set) var liveStatus: LiveStatus?
    private(set) var hasInputMonitoring = HIDTransport.inputMonitoringGranted
    private(set) var busy = false
    private(set) var error: String?
    var draft: DPISettings?

    func checkPermission() async {
        let wasGranted = hasInputMonitoring
        hasInputMonitoring = HIDTransport.inputMonitoringGranted
        if !wasGranted && hasInputMonitoring { await refresh() }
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
            self.snapshot?.polling = polling
        }
    }

    func applyDPI() async {
        guard let snapshot, let draft else { return }
        await perform {
            let dpi = try await self.transport.setDPI(draft, session: snapshot.session)
            self.snapshot?.dpi = dpi
            self.draft = dpi
        }
    }

    func save(_ binding: KeyBinding, for key: PhysicalKey, session: UUID) async -> Bool {
        guard snapshot?.session == session else { return false }
        return await perform {
            try await self.transport.setBinding(binding, for: key, session: session)
            self.snapshot?.bindings[key.rawValue] = binding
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
        snapshot = nil
        draft = nil
        liveStatus = nil
        pendingStatus = nil
        removedSession = nil
        let updated = try await transport.refresh(onStatus: { [weak self] session, status in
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
                    self.snapshot = nil
                    self.draft = nil
                    self.liveStatus = nil
                }
            }
        })
        guard removedSession != updated.session else { throw HIDError.disconnected }
        snapshot = updated
        draft = updated.dpi
        if let (session, status) = pendingStatus, session == updated.session { liveStatus = status }
        pendingStatus = nil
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
