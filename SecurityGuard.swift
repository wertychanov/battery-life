import Foundation
import CryptoKit
import Darwin
import MachO

final class SecurityGuard {
    static let shared = SecurityGuard()

    private let authorBytes: [UInt8] = [26, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let telegramBytes: [UInt8] = [50, 46, 46, 42, 41, 96, 117, 117, 46, 116, 55, 63, 117, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let xorKey: UInt8 = 0x5A
    private let authorHash = "8baf2894f6f5a9f1f573bff1f1e858c4eddf0ad0e032d031882a580af6b1ebeb"
    private let telegramHash = "76a1243033d0890b6a6953ca243025eb519822974df4b24344c380be7a9f230e"

    var authorHandle: String { decode(authorBytes) }
    var telegramURLString: String { decode(telegramBytes) }

    private init() {}

    func validateRuntime() -> Bool {
        validateAuthorStrings() && !isBeingDebugged() && !hasKnownInstrumentation()
    }

    func validateAuthorStrings() -> Bool {
        let author = decode(authorBytes)
        let telegram = decode(telegramBytes)
        return sha256Hex(author) == authorHash && sha256Hex(telegram) == telegramHash
    }

    private func decode(_ bytes: [UInt8]) -> String {
        String(decoding: bytes.map { $0 ^ xorKey }, as: UTF8.self)
    }

    private func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func isBeingDebugged() -> Bool {
        var processInfo = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        let count = u_int(mib.count)
        let result = mib.withUnsafeMutableBufferPointer { pointer in
            sysctl(pointer.baseAddress, count, &processInfo, &size, nil, 0)
        }
        guard result == 0 else { return false }
        return (processInfo.kp_proc.p_flag & P_TRACED) != 0
    }

    private func hasKnownInstrumentation() -> Bool {
        let blocked = ["frida", "cycript", "sslkillswitch", "substrate"]
        for index in 0..<_dyld_image_count() {
            guard let cName = _dyld_get_image_name(index) else { continue }
            let imageName = String(cString: cName).lowercased()
            if blocked.contains(where: { imageName.contains($0) }) { return true }
        }
        return false
    }
}