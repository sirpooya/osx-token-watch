//
//  ProcessLookup.swift
//  TokenWatch
//

import Darwin
import Foundation

/// The little the session list needs to know about running programs
nonisolated enum ProcessLookup {
    struct Info {
        let parent: pid_t
        let started: Date
    }

    /// nil when there is no such program
    static func info(_ pid: pid_t) -> Info? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Info(parent: pid_t(info.pbi_ppid), started: Date(timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec)))
    }

    static func all(named name: String) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return pids.prefix(max(0, Int(count))).filter { pid in
            var buffer = [CChar](repeating: 0, count: 256)
            return proc_name(pid, &buffer, UInt32(buffer.count)) > 0 && String(cString: buffer) == name
        }
    }

    /// The folder a program is working in
    static func folder(_ pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafePointer(to: &info.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }
}
