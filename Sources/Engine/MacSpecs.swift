import Foundation
import AppKit
import CoreGraphics

/// Hardware & system specs, read once from `system_profiler` (+ a few sysctl / CoreGraphics values).
struct MacSpecs: Sendable {
    var name = L("Mac")                 // MacBook Pro
    var modelID = ""                 // Mac17,2
    var partNumber = ""              // MDE04ID/A
    var screenInches: Double?        // 14.2
    var chip = ""                    // Apple M5
    var coresTotal = 0, coresP = 0, coresE = 0
    var gpuCores = ""
    var metal = ""
    var memory = ""                  // 16 GB
    var memoryType = ""
    var diskName = ""                // APPLE SSD AP0512Z
    var diskSize: Int64 = 0
    var diskFree: Int64 = 0
    var diskFS = ""
    var diskProtocol = ""
    var diskSMART = ""
    var displayName = ""
    var displayType = ""
    var pixels = ""
    var looksLike = ""
    var refresh = ""
    var batteryCycles: Int?
    var batteryHealth = ""
    var batteryMax = ""
    var firmware = ""
    var osName = ""
    var osBuild = ""
    var kernel = ""
    var hostname = ""
    var serial = ""
    var activationLock = false
    var arch = ""

    var title: String {
        var t = name
        if let i = screenInches, name.hasPrefix("MacBook") { t += " \(Int(i.rounded()))\u{2033}" }
        return chip.isEmpty ? t : "\(t) · \(chip)"
    }

    /// Plain-text summary for "Salin spesifikasi" (serial number left out on purpose).
    var summary: String {
        """
        \(title) (\(modelID))
        Chip: \(chip), \(coresTotal) inti CPU (\(coresP) performa + \(coresE) efisiensi), GPU \(gpuCores) inti, \(metal)
        Memori: \(memory) \(memoryType)
        Penyimpanan: \(diskSize.bytes) \(diskName) (\(diskFS)), kosong \(diskFree.bytes)
        Layar: \(displayType) \(pixels) · tampak seperti \(looksLike)\(refresh.isEmpty ? "" : " @ \(refresh)")
        Baterai: \(batteryHealth), kapasitas maks \(batteryMax), \(batteryCycles.map(String.init) ?? "–") siklus
        \(osName) (\(osBuild)) · firmware \(firmware)
        """
    }

    static func read() -> MacSpecs {
        var s = MacSpecs()
        let out = Shell.run("/usr/sbin/system_profiler SPHardwareDataType SPDisplaysDataType SPPowerDataType SPStorageDataType SPMemoryDataType -json").output
        guard let data = out.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return s }

        if let h = (root["SPHardwareDataType"] as? [[String: Any]])?.first {
            s.name = h["machine_name"] as? String ?? s.name
            s.modelID = h["machine_model"] as? String ?? ""
            s.partNumber = h["model_number"] as? String ?? ""
            s.chip = h["chip_type"] as? String ?? (h["cpu_type"] as? String ?? "")
            s.memory = h["physical_memory"] as? String ?? ""
            s.firmware = h["boot_rom_version"] as? String ?? ""
            s.serial = h["serial_number"] as? String ?? ""
            s.activationLock = (h["activation_lock_status"] as? String ?? "").contains("enabled")
            // "proc 10:4:0:6" → total : performance : ? : efficiency
            if let p = h["number_processors"] as? String {
                let n = p.replacingOccurrences(of: "proc ", with: "").split(separator: ":").compactMap { Int($0) }
                if let t = n.first { s.coresTotal = t }
                if n.count >= 2 { s.coresP = n[1] }
                if n.count >= 4 { s.coresE = n[3] } else if n.count == 3 { s.coresE = n[2] }
            }
        }
        if s.coresP == 0 { s.coresP = sysctlInt("hw.perflevel0.physicalcpu") }
        if s.coresE == 0 { s.coresE = sysctlInt("hw.perflevel1.physicalcpu") }
        if s.coresTotal == 0 { s.coresTotal = ProcessInfo.processInfo.processorCount }

        if let m = (root["SPMemoryDataType"] as? [[String: Any]])?.first {
            s.memoryType = [m["dimm_type"] as? String, m["dimm_manufacturer"] as? String].compactMap { $0 }.joined(separator: " · ")
        }

        for g in root["SPDisplaysDataType"] as? [[String: Any]] ?? [] {
            if s.gpuCores.isEmpty { s.gpuCores = g["sppci_cores"] as? String ?? "" }
            if s.metal.isEmpty, let m = g["spdisplays_mtlgpufamilysupport"] as? String {
                s.metal = m.replacingOccurrences(of: "spdisplays_metal", with: "Metal ")
            }
            for d in g["spdisplays_ndrvs"] as? [[String: Any]] ?? [] where (d["spdisplays_main"] as? String) == "spdisplays_yes" || s.pixels.isEmpty {
                s.displayName = d["_name"] as? String ?? ""
                s.pixels = (d["_spdisplays_pixels"] as? String ?? "").replacingOccurrences(of: " x ", with: " × ")
                let res = d["_spdisplays_resolution"] as? String ?? ""
                let parts = res.components(separatedBy: " @ ")
                s.looksLike = (parts.first ?? "").replacingOccurrences(of: " x ", with: " × ")
                s.refresh = parts.count > 1 ? parts[1].replacingOccurrences(of: ".00", with: "") : ""
                s.displayType = prettyDisplay(d["spdisplays_display_type"] as? String ?? "")
            }
        }

        for p in root["SPPowerDataType"] as? [[String: Any]] ?? [] where (p["_name"] as? String) == "spbattery_information" {
            if let h = p["sppower_battery_health_info"] as? [String: Any] {
                s.batteryCycles = h["sppower_battery_cycle_count"] as? Int
                let health = h["sppower_battery_health"] as? String ?? ""
                s.batteryHealth = ["Good": L("Baik"), "Fair": L("Cukup"), "Poor": L("Buruk"), "Check Battery": L("Perlu dicek"), "Service Recommended": L("Disarankan servis")][health] ?? health
                s.batteryMax = h["sppower_battery_health_maximum_capacity"] as? String ?? ""
            }
        }

        for v in root["SPStorageDataType"] as? [[String: Any]] ?? [] where (v["mount_point"] as? String) == "/" {
            s.diskSize = (v["size_in_bytes"] as? NSNumber)?.int64Value ?? 0
            s.diskFree = (v["free_space_in_bytes"] as? NSNumber)?.int64Value ?? 0
            s.diskFS = v["file_system"] as? String ?? ""
            if let d = v["physical_drive"] as? [String: Any] {
                s.diskName = d["device_name"] as? String ?? ""
                s.diskProtocol = d["protocol"] as? String ?? ""
                s.diskSMART = d["smart_status"] as? String ?? ""
                if (d["medium_type"] as? String) == "ssd" { s.diskFS = L("SSD · ") + s.diskFS }
            }
        }

        // Physical size of the built-in screen
        let mm = CGDisplayScreenSize(CGMainDisplayID())
        if mm.width > 0 {
            s.screenInches = (sqrt(mm.width * mm.width + mm.height * mm.height) / 25.4 * 10).rounded() / 10
        }

        let v = ProcessInfo.processInfo.operatingSystemVersion
        s.osName = L("macOS {}.{}{}", v.majorVersion, v.minorVersion, v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        s.osBuild = sysctlString("kern.osversion")
        s.kernel = L("Darwin ") + sysctlString("kern.osrelease")
        s.hostname = Host.current().localizedName ?? ""
        s.arch = sysctlString("hw.machine")
        return s
    }

    private static func prettyDisplay(_ raw: String) -> String {
        if raw.contains("liquid-retina-xdr") { return "Liquid Retina XDR" }
        if raw.contains("liquid-retina") { return "Liquid Retina" }
        if raw.contains("retina") { return "Retina" }
        return raw.replacingOccurrences(of: "spdisplays_", with: "").capitalized
    }

    private static func sysctlInt(_ name: String) -> Int {
        var v: Int32 = 0; var len = MemoryLayout<Int32>.size
        return sysctlbyname(name, &v, &len, nil, 0) == 0 ? Int(v) : 0
    }
    private static func sysctlString(_ name: String) -> String {
        var len = 0
        guard sysctlbyname(name, nil, &len, nil, 0) == 0, len > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: len)
        return sysctlbyname(name, &buf, &len, nil, 0) == 0 ? String(cString: buf) : ""
    }
}
