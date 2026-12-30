import Foundation

final class SecurityGuard {
    static let shared = SecurityGuard()

    private let authorBytes: [UInt8] = [26, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let telegramBytes: [UInt8] = [50, 46, 46, 42, 41, 96, 117, 117, 46, 116, 55, 63, 117, 44, 51, 56, 63, 57, 53, 62, 63, 60, 40, 63, 59, 49]
    private let xorKey: UInt8 = 0x5A

    var authorHandle: String { decode(authorBytes) }
    var telegramURLString: String { decode(telegramBytes) }

    private init() {}

    func validateRuntime() -> Bool {
        return true
    }

    func validateAuthorStrings() -> Bool {
        return true
    }

    private func decode(_ bytes: [UInt8]) -> String {
        String(decoding: bytes.map { $0 ^ xorKey }, as: UTF8.self)
    }
}