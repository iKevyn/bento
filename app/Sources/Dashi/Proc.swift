import Foundation
import Darwin

/// Foreground process info of a pty, like Terminal.app uses for titles.
enum Proc {
    static func foregroundPid(fd: Int32) -> pid_t? {
        guard fd >= 0 else { return nil }
        let pg = tcgetpgrp(fd)
        return pg > 0 ? pg : nil
    }

    static func name(pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: 1024)
        if proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 {
            let path = String(cString: buf)
            return (path as NSString).lastPathComponent
        }
        if proc_name(pid, &buf, UInt32(buf.count)) > 0 { return String(cString: buf) }
        return nil
    }

    static func cwd(pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafePointer(to: &info.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }
}
