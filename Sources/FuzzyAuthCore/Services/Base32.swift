import Foundation

public enum Base32Error: Error, Equatable {
    case invalidCharacter(Character)
    case invalidPadding
}

public enum Base32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    public static func decode(_ value: String) throws -> Data {
        let cleaned = value
            .uppercased()
            .filter { !$0.isWhitespace && $0 != "=" }

        var buffer = 0
        var bitsLeft = 0
        var bytes: [UInt8] = []

        for character in cleaned {
            guard let index = alphabet.firstIndex(of: character) else {
                throw Base32Error.invalidCharacter(character)
            }
            buffer = (buffer << 5) | index
            bitsLeft += 5

            if bitsLeft >= 8 {
                bytes.append(UInt8((buffer >> (bitsLeft - 8)) & 0xff))
                bitsLeft -= 8
            }
        }

        return Data(bytes)
    }

    public static func encode(_ data: Data) -> String {
        guard !data.isEmpty else { return "" }

        var output = ""
        var buffer = 0
        var bitsLeft = 0

        for byte in data {
            buffer = (buffer << 8) | Int(byte)
            bitsLeft += 8
            while bitsLeft >= 5 {
                let index = (buffer >> (bitsLeft - 5)) & 31
                output.append(alphabet[index])
                bitsLeft -= 5
            }
        }

        if bitsLeft > 0 {
            let index = (buffer << (5 - bitsLeft)) & 31
            output.append(alphabet[index])
        }

        return output
    }
}
