import Foundation
import UIKit

struct DiskSpace {
    var total: Int64 = 0, free: Int64 = 0
    var used: Int64 { max(total - free, 0) }
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    static func read() -> DiskSpace {
        let v = try? URL.homeDirectory.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return DiskSpace(total: Int64(v?.volumeTotalCapacity ?? 0), free: v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}

/// Live readings for the iPhone tab. Only runs while that tab is on screen.
@MainActor
final class DeviceMonitor: ObservableObject {
    @Published var cpu = 0.0
    @Published var memUsed: Int64 = 0
    @Published var battery: Float = -1
    @Published var charging = false
    @Published var thermal = ProcessInfo.processInfo.thermalState
    @Published var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published var uptime: TimeInterval = 0
    @Published var disk = DiskSpace.read()
    let memTotal = Int64(ProcessInfo.processInfo.physicalMemory)
    private var last: (busy: UInt64, total: UInt64)?

    func run() async {
        UIDevice.current.isBatteryMonitoringEnabled = true
        defer { UIDevice.current.isBatteryMonitoringEnabled = false }
        while !Task.isCancelled {
            sample()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func sample() {
        var cpuInfo = host_cpu_load_info()
        var n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &cpuInfo) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &n) }
        }
        if ok == KERN_SUCCESS {
            let t = cpuInfo.cpu_ticks
            let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), total = busy + UInt64(t.2)
            if let last, total > last.total, busy >= last.busy { cpu = Double(busy - last.busy) / Double(total - last.total) }
            last = (busy, total)
        }
        var vm = vm_statistics64()
        var c = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let vmOK = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &c) }
        }
        if vmOK == KERN_SUCCESS {
            memUsed = min(Int64(vm.active_count + vm.wire_count + vm.compressor_page_count) * Int64(getpagesize()), memTotal)
        }
        let d = UIDevice.current
        battery = d.batteryLevel
        charging = d.batteryState == .charging || d.batteryState == .full
        thermal = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        uptime = ProcessInfo.processInfo.systemUptime
        disk = DiskSpace.read()
    }

    static let identifier: String = {
        if let s = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return s }
        var u = utsname(); uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}
