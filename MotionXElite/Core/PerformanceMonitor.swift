import Foundation
import UIKit
import Metal

public enum AdaptivePreviewQuality: String, Codable, CaseIterable, Sendable {
    case full       // 1.0x native preview resolution
    case half       // 0.5x adaptive scale
    case quarter    // 0.25x thermal/memory fallback

    public var scaleFactor: CGFloat {
        switch self {
        case .full: return 1.0
        case .half: return 0.5
        case .quarter: return 0.25
        }
    }
}

/// Continuously monitors iOS thermal pressure, memory warnings, and Apple Silicon GPU capability
/// to adapt live preview quality and layer budgets without crashing.
@MainActor
public final class PerformanceMonitor: ObservableObject {
    @Published public private(set) var thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    @Published public private(set) var adaptiveQuality: AdaptivePreviewQuality = .full
    @Published public private(set) var memoryWarningCount: Int = 0
    @Published public private(set) var recommendedMaxActiveLayers: Int = 12
    @Published public private(set) var gpuDeviceName: String = "Apple GPU"
    @Published public private(set) var supportsHDRMetal: Bool = false

    private var observers: [NSObjectProtocol] = []

    public init() {
        inspectHardwareCapabilities()
        registerNotifications()
        recalculateAdaptiveBudget()
    }

    deinit {
        for token in observers {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func inspectHardwareCapabilities() {
        if let device = MTLCreateSystemDefaultDevice() {
            gpuDeviceName = device.name
            supportsHDRMetal = device.supportsFamily(.apple7)
            let memoryGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
            if memoryGB >= 7.0 {
                recommendedMaxActiveLayers = 16
            } else if memoryGB >= 5.0 {
                recommendedMaxActiveLayers = 10
            } else {
                recommendedMaxActiveLayers = 6
            }
        }
    }

    private func registerNotifications() {
        let thermalToken = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.thermalState = ProcessInfo.processInfo.thermalState
                self?.recalculateAdaptiveBudget()
            }
        }
        let memoryToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.memoryWarningCount += 1
                self?.adaptiveQuality = .quarter
            }
        }
        observers = [thermalToken, memoryToken]
    }

    public func recalculateAdaptiveBudget() {
        switch thermalState {
        case .nominal:
            adaptiveQuality = memoryWarningCount > 2 ? .half : .full
        case .fair:
            adaptiveQuality = .half
        case .serious, .critical:
            adaptiveQuality = .quarter
        @unknown default:
            adaptiveQuality = .half
        }
    }
}
