//
//  AirPodsManager.swift
//  boringNotch
//

import Foundation
import IOBluetooth
import CoreAudio
import SwiftUI

struct AirPodsBattery {
    var left: Int?
    var right: Int?
    var `case`: Int?
}

// NOT @MainActor at class level — IOBluetooth calls @objc selectors on its own thread
class AirPodsManager: NSObject, ObservableObject {
    static let shared = AirPodsManager()

    @MainActor @Published var isConnected: Bool = false
    @MainActor @Published var isConnecting: Bool = false
    @MainActor @Published var isDisconnecting: Bool = false
    @MainActor @Published var deviceName: String = ""
    @MainActor @Published var battery: AirPodsBattery = AirPodsBattery()
    @MainActor @Published var lowBatteryAlertedSides: Set<String> = []

    private var connectedAddress: String?
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotification: IOBluetoothUserNotification?
    private var connectingTask: Task<Void, Never>?
    private var disconnectTask: Task<Void, Never>?
    private var pollingTimer: Timer?
    private var hasStarted = false
    private var lastAudioOutputName: String?

    private override init() {
        super.init()
    }

    @MainActor
    func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true

        // startMonitoring calls IOBluetoothDevice.registerForConnectNotifications which
        // initialises IOBluetoothCoreBluetoothCoordinator via dispatch_once + semaphore.
        // That semaphore must complete off the main thread; calling it on @MainActor deadlocks.
        DispatchQueue.global(qos: .userInitiated).async {
            self.startMonitoring()
        }
        startPolling()
        startAudioOutputMonitoring()

        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 1) {
            self.checkExistingConnections()
        }
    }

    // MARK: - Polling (primary detection, reliable across all macOS versions)

    private func startPolling() {
        pollingTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            DispatchQueue.global(qos: .background).async {
                self?.pollDevices()
            }
        }
        pollingTimer?.tolerance = 1.0
    }

    private func pollDevices() {
        let devices = candidateDevices()
        let connectedAirPods = devices.first { isAirPods($0) && $0.isConnected() }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let device = connectedAirPods {
                if self.connectedAddress != device.addressString {
                    NSLog("[AirPods] Poll detected connected AirPods: %@", device.name ?? "nil")
                    self.onDeviceConnected(device)
                }
            } else {
                if self.connectedAddress != nil {
                    NSLog("[AirPods] Poll detected AirPods disconnected")
                    self.onDeviceDisconnected()
                }
            }
        }
    }

    // MARK: - IOBluetooth notifications (supplemental, for faster detection when available)

    private func startMonitoring() {
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(handleDeviceConnected(_:device:))
        )
        NSLog("[AirPods] Bluetooth monitoring started")
    }

    private func startAudioOutputMonitoring() {
        lastAudioOutputName = currentAudioOutputName()

        var defaultDevAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &defaultDevAddr,
            nil
        ) { [weak self] _, _ in
            self?.handleAudioOutputChanged()
        }

        if let lastAudioOutputName {
            NSLog("[AirPods] Initial audio output=%@", lastAudioOutputName)
        } else {
            NSLog("[AirPods] Initial audio output unavailable")
        }
    }

    private func handleAudioOutputChanged() {
        let previousOutput = lastAudioOutputName
        let currentOutput = currentAudioOutputName()
        lastAudioOutputName = currentOutput

        NSLog(
            "[AirPods] Audio output changed from=%@ to=%@",
            previousOutput ?? "nil",
            currentOutput ?? "nil"
        )

        let wasAirPods = isAirPodsName(previousOutput)
        let isAirPods = isAirPodsName(currentOutput)

        if isAirPods, !wasAirPods {
            Task { @MainActor in
                self.onAudioRouteConnected(deviceName: currentOutput ?? "AirPods")
            }
        } else if wasAirPods, !isAirPods {
            Task { @MainActor in
                self.onDeviceDisconnected()
            }
        }
    }

    @objc private func handleDeviceConnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        NSLog("[AirPods] Notification: device connected name=%@ address=%@", device.name ?? "nil", device.addressString ?? "nil")

        if isAirPods(device) {
            Task { @MainActor in self.onDeviceConnected(device) }
        } else {
            // Retry after 2s in case name wasn't populated yet
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self else { return }
                if self.isAirPods(device) {
                    Task { @MainActor in self.onDeviceConnected(device) }
                }
            }
        }
    }

    // MARK: - State transitions

    @MainActor
    private func onDeviceConnected(_ device: IOBluetoothDevice) {
        guard connectedAddress != device.addressString else { return }
        connectedAddress = device.addressString
        deviceName = device.name ?? "AirPods"
        lowBatteryAlertedSides = []
        registerDisconnectNotification(for: device)

        connectingTask?.cancel()
        disconnectTask?.cancel()
        connectingTask = Task { @MainActor in
            withAnimation(.smooth) {
                self.isConnecting = true
                self.isConnected = false
                self.isDisconnecting = false
            }

            if BoringViewCoordinator.shared.airpodsLiveActivityEnabled {
                BoringViewCoordinator.shared.toggleExpandingView(
                    status: true, type: .airpods, value: 1
                )
            }

            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }

            self.refreshBattery(from: device)

            withAnimation(.smooth) {
                self.isConnecting = false
                self.isConnected = true
            }

            // Retry battery read a few times if data wasn't available yet
            for delay in [2.0, 4.0, 8.0] {
                guard !Task.isCancelled else { return }
                if self.battery.left != nil || self.battery.right != nil || self.battery.case != nil { break }
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self.refreshBattery(from: device)
            }

            if BoringViewCoordinator.shared.airpodsLiveActivityEnabled {
                BoringViewCoordinator.shared.toggleExpandingView(
                    status: true, type: .airpods, value: 2
                )
            }
        }
    }

    @MainActor
    private func onAudioRouteConnected(deviceName: String) {
        guard !isConnected, !isConnecting else { return }

        connectedAddress = nil
        self.deviceName = deviceName
        lowBatteryAlertedSides = []

        connectingTask?.cancel()
        disconnectTask?.cancel()
        connectingTask = Task { @MainActor in
            withAnimation(.smooth) {
                self.isConnecting = true
                self.isConnected = false
                self.isDisconnecting = false
            }

            if BoringViewCoordinator.shared.airpodsLiveActivityEnabled {
                BoringViewCoordinator.shared.toggleExpandingView(
                    status: true, type: .airpods, value: 1
                )
            }

            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }

            withAnimation(.smooth) {
                self.isConnecting = false
                self.isConnected = true
            }

            if BoringViewCoordinator.shared.airpodsLiveActivityEnabled {
                BoringViewCoordinator.shared.toggleExpandingView(
                    status: true, type: .airpods, value: 2
                )
            }
        }
    }

    @MainActor
    private func onDeviceDisconnected() {
        connectingTask?.cancel()
        connectedAddress = nil
        disconnectNotification?.unregister()
        disconnectNotification = nil

        disconnectTask?.cancel()
        disconnectTask = Task { @MainActor in
            withAnimation(.smooth) {
                self.isConnecting = false
                self.isConnected = false
                self.isDisconnecting = true
            }

            if BoringViewCoordinator.shared.airpodsLiveActivityEnabled {
                BoringViewCoordinator.shared.toggleExpandingView(
                    status: true, type: .airpods, value: 0
                )
            }

            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }

            withAnimation(.smooth) {
                self.isDisconnecting = false
                self.battery = AirPodsBattery()
                self.lowBatteryAlertedSides = []
            }
        }
    }

    @objc private func handleDeviceDisconnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        NSLog("[AirPods] Notification: device disconnected name=%@ address=%@", device.name ?? "nil", device.addressString ?? "nil")
        Task { @MainActor in
            self.onDeviceDisconnected()
        }
    }

    private func checkExistingConnections() {
        let devices = candidateDevices()
        NSLog("[AirPods] Checking %d candidate devices", devices.count)

        if devices.isEmpty {
            NSLog("[AirPods] No Bluetooth candidate devices available from paired/favorite/recent lists")
        }

        for device in devices {
            NSLog(
                "[AirPods] Candidate: name=%@ address=%@ paired=%d connected=%d favorite=%d",
                device.name ?? "nil",
                device.addressString ?? "nil",
                device.isPaired() ? 1 : 0,
                device.isConnected() ? 1 : 0,
                device.isFavorite() ? 1 : 0
            )
            if device.isConnected() && isAirPods(device) {
                Task { @MainActor in self.onDeviceConnected(device) }
                break
            }
        }
    }

    private func candidateDevices() -> [IOBluetoothDevice] {
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let favorites = (IOBluetoothDevice.favoriteDevices() as? [IOBluetoothDevice]) ?? []
        let recent = (IOBluetoothDevice.recentDevices(0) as? [IOBluetoothDevice]) ?? []

        var seenAddresses = Set<String>()
        var result: [IOBluetoothDevice] = []

        for device in paired + favorites + recent {
            let key = device.addressString ?? device.name ?? UUID().uuidString
            guard !seenAddresses.contains(key) else { continue }
            seenAddresses.insert(key)
            result.append(device)
        }

        return result
    }

    @MainActor
    private func registerDisconnectNotification(for device: IOBluetoothDevice) {
        disconnectNotification?.unregister()
        disconnectNotification = device.register(
            forDisconnectNotification: self,
            selector: #selector(handleDeviceDisconnected(_:device:))
        )
    }

    private func isAirPods(_ device: IOBluetoothDevice) -> Bool {
        isAirPodsName(device.name)
    }

    private func isAirPodsName(_ name: String?) -> Bool {
        guard let name = name?.lowercased() else { return false }
        return name.contains("airpods") || name.contains("air pods") || name.contains("beats")
    }

    private func currentAudioOutputName() -> String? {
        let deviceID = systemOutputDeviceID()
        guard deviceID != kAudioObjectUnknown else { return nil }

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)

        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &name)
        guard status == noErr else { return nil }

        return name as String
    }

    private func systemOutputDeviceID() -> AudioObjectID {
        var defaultDeviceID = kAudioObjectUnknown
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize,
            &defaultDeviceID
        )
        return status == noErr ? defaultDeviceID : kAudioObjectUnknown
    }

    @MainActor
    private func refreshBattery(from device: IOBluetoothDevice) {
        let newBattery = readBatteryFromDevice(device)
        withAnimation(.smooth) {
            self.battery = newBattery
        }
        checkLowBattery()
    }

    private func readBatteryFromDevice(_ device: IOBluetoothDevice) -> AirPodsBattery {
        var result = AirPodsBattery()

        // Primary: IOBluetooth deviceProperties (works on some configs)
        if let props = (device as NSObject).value(forKey: "deviceProperties") as? [String: Any] {
            if let left = props["BatteryPercentLeft"] as? Int { result.left = left }
            if let right = props["BatteryPercentRight"] as? Int { result.right = right }
            if let chargeCase = props["BatteryPercentCase"] as? Int { result.case = chargeCase }
        }
        if result.left != nil || result.right != nil || result.case != nil { return result }

        // Fallback: system Bluetooth plist (cached by macOS, reliable on macOS 14+)
        return readBatteryFromPlist(address: device.addressString)
    }

    private func readBatteryFromPlist(address: String?) -> AirPodsBattery {
        var result = AirPodsBattery()
        guard let rawAddress = address else { return result }

        // Normalize address: IOBluetooth uses "AA-BB-CC-DD-EE-FF", plist uses "aa:bb:cc:dd:ee:ff"
        let plistAddress = rawAddress.lowercased().replacingOccurrences(of: "-", with: ":")

        guard let plist = NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.Bluetooth.plist"),
              let deviceCache = plist["DeviceCache"] as? [String: Any] else { return result }

        // Try both address formats
        for key in [plistAddress, rawAddress] {
            if let props = deviceCache[key] as? [String: Any] {
                if let left = props["BatteryPercentLeft"] as? Int { result.left = left }
                if let right = props["BatteryPercentRight"] as? Int { result.right = right }
                if let chargeCase = props["BatteryPercentCase"] as? Int { result.case = chargeCase }
                if result.left != nil || result.right != nil || result.case != nil { break }
            }
        }
        return result
    }

    @MainActor
    private func checkLowBattery() {
        let threshold = 20
        let sides: [(Int?, String)] = [
            (battery.left, "left"),
            (battery.right, "right"),
            (battery.case, "case"),
        ]
        for (level, side) in sides {
            guard let level, level < threshold, !lowBatteryAlertedSides.contains(side) else { continue }
            lowBatteryAlertedSides.insert(side)
            BoringViewCoordinator.shared.toggleExpandingView(
                status: true, type: .airpods, value: CGFloat(level)
            )
        }
    }
}
