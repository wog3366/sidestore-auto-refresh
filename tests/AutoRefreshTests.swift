//
//  AutoRefreshTests.swift
//
//  Does what SideStore does when the "Refresh All Apps" shortcut has just launched it or woken it up,
//  up to the check before refreshing. The tunnel is a real WireGuard connection with the settings that
//  SideStore exports; device.py stands in for the device's pairing service.
//
//  Run by run.sh, against the official minimuxer and (with -DPATCHED) against the patched one.
//

import CryptoKit
import Foundation
import XCTest
@testable import Minimuxer

final class AutoRefreshTests: XCTestCase {
    private let environment = ProcessInfo.processInfo.environment
    private let settings = Settings()

    private var minimuxer: any MinimuxerFacade {
        Minimuxer.shared(remotePairingPort: UInt16(environment["DEVICE_PORT"]!)!)
    }

    /// SideStore was not running. The shortcut has connected the VPN, waited 3 seconds and launched it.
    func testJustLaunched() async throws {
        let start = Date()
        async let launch: Void = launchApp()
        let result = try await checkBeforeRefreshing()
        report("just launched", result, since: start)
        _ = try await launch
        XCTAssertTrue(reachedDevice(result), "\(result)")
    }

    /// SideStore was asleep and iOS has taken its sockets back. The shortcut has connected the VPN, waited
    /// 3 seconds and woken it up.
    func testWokenUp() async throws {
        try await launchApp()
        try await connectByHand()

        // Stops this process, kills its sockets, connects the VPN again and lets this process go on
        try runScript("sleep.sh", "\(getpid())", environment["WIREGUARD_CONF"]!)

        let start = Date()
        let result = try await checkBeforeRefreshing()
        report("woken up", result, since: start)
        XCTAssertTrue(reachedDevice(result), "\(result)")
    }

    /// The device was there a moment ago, but takes 0.7 seconds to answer the check before refreshing.
    func testBusyMoment() async throws {
        try await launchApp()
        try await connectByHand()

        try runScript("vpn.sh", "pause")
        let start = Date()
        async let check = isReady()
        try await Task.sleep(nanoseconds: 700_000_000)
        try runScript("vpn.sh", "resume")
        let result = await check
        report("busy for a moment", result, since: start)
        XCTAssertTrue(reachedDevice(result), "\(result)")
    }

    // MARK: - The same steps as in SideStore

    /// AppBootManager.startMinimuxer()
    private func launchApp() async throws {
        try await startEMProxy()
        await minimuxer.core.bindConnectionConfig(settings.binding)
        try await minimuxer.core.start(pairingFile: pairingFile(), mountPath: NSTemporaryDirectory())
        _ = try? await minimuxer.core.fetchUDID()
    }

    /// startEMProxy() in EMProxyWrapper.swift
    private func startEMProxy() async throws {
        await minimuxer.core.bindConnectionConfig(settings.binding)
        let peer = !settings.deviceIP.isEmpty ? settings.deviceIP : (settings.tunnelPeerIp ?? "")
        minimuxer.emproxy.setHandshakeClient(host: peer, port: 62078, enabled: !peer.isEmpty)
        try await minimuxer.emproxy.start()
    }

    /// BackgroundRefreshAppsOperation.execute(), then the check in PipelineRunner
    private func checkBeforeRefreshing() async throws -> Result<Bool, MinimuxerError> {
        try await startEMProxy()
        #if PATCHED
        _ = await minimuxer.core.waitForDevice(timeout: 12)
        #endif
        try await Task.sleep(nanoseconds: 1_000_000_000)
        return await isReady()
    }

    /// isMinimuxerReady() in MinimuxerWrapper.swift. The Mac that runs this may have no Wi-Fi
    private func isReady() async -> Result<Bool, MinimuxerError> {
        await minimuxer.core.isReady(withNetworkCheck: false)
    }

    // MARK: - Helpers

    /// SideStore asks for the device's ID only once it has a connection to the device, and the stand-in
    /// can't answer that question.
    private func reachedDevice(_ result: Result<Bool, MinimuxerError>) -> Bool {
        switch result {
        case .success, .failure(.invalidPairing): return true
        case .failure: return false
        }
    }

    /// Connects the VPN and presses "Start EMProxy" until the device answers. This works in both versions.
    private func connectByHand() async throws {
        try runScript("vpn.sh", "up", environment["WIREGUARD_CONF"]!)
        for _ in 1...20 {
            try await startEMProxy()
            if reachedDevice(await isReady()) { return }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        throw MinimuxerError.noDevice("No connection before going to sleep")
    }

    private func report(_ situation: String, _ result: Result<Bool, MinimuxerError>, since start: Date) {
        #if PATCHED
        let version = "patched"
        #else
        let version = "official"
        #endif
        let deviceIP = settings.deviceIP.isEmpty ? "empty" : settings.deviceIP
        let seconds = String(format: "%.1f", Date().timeIntervalSince(start))
        let outcome = reachedDevice(result) ? "reached the device" : "did not reach the device: \(result)"
        print("\nAUTO-REFRESH | \(version) | \(situation) | \(deviceIP) | \(seconds) s | \(outcome) |")
        fflush(stdout)
    }

    private func runScript(_ name: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", environment["TESTS_FOLDER"]! + "/" + name] + arguments
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, name)
    }

    /// Any keys will do: the stand-in never gets as far as checking them
    private func pairingFile() throws -> String {
        let key = Curve25519.Signing.PrivateKey()
        let plist: [String: Any] = [
            "private_key": key.rawRepresentation,
            "public_key": key.publicKey.rawRepresentation,
            "identifier": UUID().uuidString,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        return String(decoding: data, as: UTF8.self)
    }
}

/// ConnectionConfig, as far as it matters for finding the device
private final class Settings: @unchecked Sendable {
    /// "Device IP" in SideStore's Connection Config
    let deviceIP = ProcessInfo.processInfo.environment["DEVICE_IP"] ?? ""

    private let lock = NSLock()
    private var peer: String?

    var tunnelPeerIp: String? {
        get { lock.withLock { peer } }
        set { lock.withLock { peer = newValue } }
    }

    var binding: ConnectionConfigBinding {
        ConnectionConfigBinding(
            setTunnelIfaceIp: { _ in },
            setTunnelPeerIp: { self.tunnelPeerIp = $0 },
            setTunnelPeerSubnetMask: { _ in },
            setTunnelPeerReachable: { _ in },
            setTunnelIfaceSubnetMask: { _ in },
            getRemoteServerIp: { "" },
            setRemoteReachable: { _ in },
            getOverrideTunnelPeerIp: { self.deviceIP },
            setOverrideTunnelPeerReachable: { _ in },
            getConnectionMode: { .localVPN }
        )
    }
}
