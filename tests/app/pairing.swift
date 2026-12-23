// Prints a pairing file. Any keys will do: the stand-in for the device never gets as far as checking them.
import CryptoKit
import Foundation

let key = Curve25519.Signing.PrivateKey()
let plist: [String: Any] = [
    "private_key": key.rawRepresentation,
    "public_key": key.publicKey.rawRepresentation,
    "identifier": UUID().uuidString,
]
FileHandle.standardOutput.write(try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0))
