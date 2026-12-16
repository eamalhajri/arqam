import Foundation
import Darwin

/// TestFlight diagnostics: how long each keyboard opening takes, and how much memory the keyboard
/// uses. The keyboard records the last 15 openings in the App Group; the app shows them under
/// Full Access (TestFlight builds only). Only times and memory sizes are kept, never any text.
enum OpenTiming {
    struct Entry: Codable {
        var date: Date
        /// The keyboard program had to start from nothing (iOS had closed it since last time).
        var cold: Bool
        /// From the program starting to the keyboard screen being built (cold openings only).
        var startMs: Int
        /// Work Arqam does just before the keyboard shows.
        var prepareMs: Int
        /// From that work ending to the keyboard being fully on screen (iOS's animation and drawing).
        var showMs: Int
        /// Memory the keyboard uses once on screen, in MB (iOS closes keyboards at roughly 60–70 MB).
        var memoryMB: Int
    }

    private static let key = "openTimings.v1"
    private static var group: UserDefaults? { UserDefaults(suiteName: SettingsStore.appGroupID) }

    static func record(_ e: Entry) {
        DispatchQueue.global(qos: .utility).async {
            var list = load()
            list.insert(e, at: 0)
            if list.count > 15 { list.removeLast(list.count - 15) }
            if let data = try? JSONEncoder().encode(list) { group?.set(data, forKey: key) }
        }
    }

    static func load() -> [Entry] {
        guard let data = group?.data(forKey: key),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return list
    }

    static func clear() { group?.removeObject(forKey: key) }

    /// When this program started (from the system's process table).
    static func processStart() -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let t = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1_000_000)
    }

    /// Memory this program uses now, the way iOS counts it for its limit, in MB.
    static func memoryMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return -1 }
        return Int(info.phys_footprint / 1_048_576)
    }

    /// True in TestFlight builds (their receipt is named "sandboxReceipt").
    static var isTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }
}
