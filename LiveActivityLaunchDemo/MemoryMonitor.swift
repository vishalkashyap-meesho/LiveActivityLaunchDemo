import Foundation
import os

/// Reads this process's memory use, logs system memory-pressure changes,
/// and can keep allocating memory until iOS kills the app (jetsam), so the
/// app ends up terminated by the system rather than by the user.
final class MemoryMonitor {
    static let shared = MemoryMonitor()

    private static let chunkBytes = 50 * 1024 * 1024
    private static let logEveryBytes = 500 * 1024 * 1024

    private(set) var pressure = "normal"
    private(set) var isFilling = false
    private var pressureSource: DispatchSourceMemoryPressure?
    private var heldChunks: [UnsafeMutableRawPointer] = []
    private var fillTimer: Timer?

    private init() {}

    /// Call on the main thread.
    func startObservingPressure() {
        guard pressureSource == nil else {
            return
        }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            self?.handlePressureEvent(source.data)
        }
        source.resume()
        pressureSource = source
    }

    /// Allocates and touches 50 MB every 0.1 s and never frees it, until iOS kills the app.
    func startFillingUntilKilled() {
        guard !isFilling else {
            return
        }
        isFilling = true
        LaunchLog.record("fillMemory started", details: statusText())
        fillTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.allocateChunk()
        }
    }

    func statusText(separator: String = " ") -> String {
        let footprint = Self.megabytes(Self.footprintBytes())
        let available = Self.megabytes(UInt64(os_proc_available_memory()))
        return ["footprint=\(footprint) MB",
                "available=\(available) MB",
                "held=\(Self.megabytes(heldBytes)) MB",
                "pressure=\(pressure)"].joined(separator: separator)
    }

    private var heldBytes: UInt64 {
        UInt64(heldChunks.count * Self.chunkBytes)
    }

    private func allocateChunk() {
        let chunk = UnsafeMutableRawPointer.allocate(byteCount: Self.chunkBytes, alignment: 16)
        // Writing every byte makes the pages dirty, so they count toward the footprint.
        memset(chunk, 0xAB, Self.chunkBytes)
        heldChunks.append(chunk)
        if heldBytes % UInt64(Self.logEveryBytes) == 0 {
            LaunchLog.record("fillMemory progress", details: statusText())
        }
    }

    private func handlePressureEvent(_ event: DispatchSource.MemoryPressureEvent) {
        if event.contains(.critical) {
            pressure = "critical"
        } else if event.contains(.warning) {
            pressure = "warning"
        } else {
            pressure = "normal"
        }
        LaunchLog.record("memory pressure changed", details: statusText())
    }

    private static func footprintBytes() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    private static func megabytes(_ bytes: UInt64) -> UInt64 {
        bytes / (1024 * 1024)
    }
}
