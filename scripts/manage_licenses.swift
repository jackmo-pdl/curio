#!/usr/bin/env swift
import CryptoKit
import Foundation

// Curio Direct .dmg Ed25519 License Key Manager
// Usage:
//   swift scripts/manage_licenses.swift keygen
//   CURIO_LICENSE_PRIVATE_KEY="<base64>" swift scripts/manage_licenses.swift sign --email buyer@example.com [--id lic_001]
//   swift scripts/manage_licenses.swift verify --token "CURIO1...." --pub "<base64>"

struct LicensePayload: Codable {
    let edition: String
    let issuedAt: TimeInterval
    let licenseID: String
    let productID: String
    let purchaserEmail: String
}

func base64URLEncode(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

func base64URLDecode(_ str: String) -> Data? {
    var b64 = str.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    let rem = b64.count % 4
    if rem > 0 { b64.append(String(repeating: "=", count: 4 - rem)) }
    return Data(base64Encoded: b64)
}

let args = Array(CommandLine.arguments.dropFirst())
let command = args.first ?? "help"

switch command {
case "keygen":
    let priv = Curve25519.Signing.PrivateKey()
    let privB64 = priv.rawRepresentation.base64EncodedString()
    let pubB64 = priv.publicKey.rawRepresentation.base64EncodedString()
    print("=== Curio Ed25519 License Keypair ===")
    print("PUBLIC KEY (paste into CurioLicenseVerifier.defaultPublicKeyBase64):")
    print("  \(pubB64)")
    print("")
    print("PRIVATE KEY (store ONLY in server secret env var CURIO_LICENSE_PRIVATE_KEY — NEVER commit):")
    print("  \(privB64)")

case "sign":
    guard let privB64 = ProcessInfo.processInfo.environment["CURIO_LICENSE_PRIVATE_KEY"],
          let privData = Data(base64Encoded: privB64),
          let privKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: privData) else {
        fputs("Error: Set CURIO_LICENSE_PRIVATE_KEY=<base64-32-byte-private-key> in environment.\n", stderr)
        exit(1)
    }
    var email = "customer@example.com"
    var licID = "lic_\(UUID().uuidString.prefix(12).lowercased())"
    var i = 1
    while i < args.count {
        if args[i] == "--email", i + 1 < args.count { email = args[i + 1]; i += 2 }
        else if args[i] == "--id", i + 1 < args.count { licID = args[i + 1]; i += 2 }
        else { i += 1 }
    }
    let payload = LicensePayload(
        edition: "lifetime",
        issuedAt: Date().timeIntervalSince1970.rounded(),
        licenseID: licID,
        productID: "com.curiodb.app.pro.lifetime",
        purchaserEmail: email
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let payloadData = try encoder.encode(payload)
    let payloadB64 = base64URLEncode(payloadData)
    let signingInput = Data("CURIO1.\(payloadB64)".utf8)
    let sig = try privKey.signature(for: signingInput)
    let token = "CURIO1.\(payloadB64).\(base64URLEncode(sig))"
    print("License Token:")
    print(token)
    print("\n1-Click Deep Link:")
    print("curio://activate?license=\(token)")

case "verify":
    var token = ""
    var pubB64 = "y8Ri+2jQBZpe1til7vqediXMBrHyb012GFJX1Sh7yL8="
    var i = 1
    while i < args.count {
        if args[i] == "--token", i + 1 < args.count { token = args[i + 1]; i += 2 }
        else if args[i] == "--pub", i + 1 < args.count { pubB64 = args[i + 1]; i += 2 }
        else { i += 1 }
    }
    let parts = token.split(separator: ".")
    guard parts.count == 3, parts[0] == "CURIO1",
          let pubData = Data(base64Encoded: pubB64),
          let pubKey = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData),
          let payloadData = base64URLDecode(String(parts[1])),
          let sigData = base64URLDecode(String(parts[2])) else {
        fputs("Malformed token or public key.\n", stderr)
        exit(1)
    }
    let valid = pubKey.isValidSignature(sigData, for: Data("CURIO1.\(parts[1])".utf8))
    guard valid, let decoded = try? JSONDecoder().decode(LicensePayload.self, from: payloadData) else {
        fputs("Invalid signature!\n", stderr)
        exit(1)
    }
    print("VALID Curio Pro License: \(decoded.licenseID) (\(decoded.purchaserEmail))")

default:
    print("""
    Curio Direct .dmg License Manager
    Commands:
      swift scripts/manage_licenses.swift keygen
      CURIO_LICENSE_PRIVATE_KEY=... swift scripts/manage_licenses.swift sign --email user@domain.com
      swift scripts/manage_licenses.swift verify --token CURIO1.... [--pub <base64>]
    """)
}
