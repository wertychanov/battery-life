import Foundation
import CryptoKit
import Darwin
import MachO

final class SecurityGuard {
    static let shared = SecurityGuard()

    // Обфусцированные байты "@vibecodefreak" и "https://t.me" (XOR 0x5A)
    private let authorBytes: [UInt8] = [26, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let telegramBytes: [UInt8] = [50, 46, 46, 42, 41, 96, 117, 117, 46, 116, 55, 63, 117, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let xorKey: UInt8 = 0x5A

    // Контрольные суммы (CRC/XOR) для защиты от подмены в Hex-редакторе
    private let expectedAuthorChecksum: UInt32 = 1369
    private let expectedTelegramChecksum: UInt32 = 2594

    var authorHandle: String { decode(authorBytes) }
    var telegramURLString: String { decode(telegramBytes) }

    private init() {}

    func validateRuntime() -> Bool {
        validateAuthorStrings() && !hasReverseEngineeringTools()
    }

    func validateAuthorStrings() -> Bool {
        let author = decode(authorBytes)
        let telegram = decode(telegramBytes)
        let authorSum = author.utf8.reduce(UInt32(0)) { $0 + UInt32($1) }
        let telegramSum = telegram.utf8.reduce(UInt32(0)) { $0 + UInt32($1) }
        return authorSum == expectedAuthorChecksum &&
               telegramSum == expectedTelegramChecksum &&
               author.hasSuffix("freak") &&
               telegram.contains("t.me/")
    }

    private func decode(_ bytes: [UInt8]) -> String {
        String(decoding: bytes.map { $0 ^ xorKey }, as: UTF8.self)
    }

    private func hasReverseEngineeringTools() -> Bool {
        let blocked = ["frida", "cycript", "sslkillswitch", "FLEX.dylib"]
        for index in 0..<_dyld_image_count() {
            guard let cName = _dyld_get_image_name(index) else { continue }
            let imageName = String(cString: cName).lowercased()
            if blocked.contains(where: { imageName.contains($0.lowercased()) }) {
                return true
            }
        }
        return false
    }
}