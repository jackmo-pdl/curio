# Security Policy

## Local-First & Zero-Telemetry Architecture

Curio is engineered around a strict local-first security model across **Mac, iPhone, and iPad**:

1. **Zero Cloud Accounts or Telemetry:** All collections, schemas, FTS5 indexes, and media live locally on your devices (`SQLite3` in WAL mode with `PRAGMA secure_delete = ON`). Curio embeds zero third-party SDKs, analytics trackers, or crash-reporting frameworks (`NSPrivacyTracking = false`; App Store Privacy Label: **Data Not Collected**). Local diagnostics use Apple `MetricKit` with deterministic on-device PII scrubbing (`DiagnosticSanitizer`).
2. **Encryption at Rest (`CryptoKit`):**
   - **Locked Collections & Encrypted Password Fields:** Encrypted locally using authenticated **AES-256-GCM** (`CryptoKit.AES.GCM`) with unique 96-bit nonces and contextual AAD (`collectionID`, `documentID`, `fieldID`). `Encrypted Password` (`.secret` and `.group([.secret])`) keys are derived via `HKDF-SHA256` from the 256-bit vault DEK.
   - **Key Storage:** Vault keys and sync keyrings are stored strictly in the local Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (never synced via iCloud Keychain), or optionally derived in-memory via a **600,000-round `PBKDF2-HMAC-SHA256`** RAM-only passphrase.
   - **App Group & Share Extension Isolation:** Share Extension spools encrypt payloads with AES-256-GCM inside the sandboxed App Group container, using non-destructive post-commit acknowledgement and `FileProtectionType.complete` / `completeUntilFirstUserAuthentication` on iOS.
   - **Portable Encrypted Backups (`.curioarchive`):** Derived via **600,000-round `PBKDF2-HMAC-SHA256`** with a random 256-bit salt, bounded LZFSE decompression, and authenticated AES-256-GCM payload integrity.
3. **Post-Quantum Multi-Device Sync (`SignalSyncEngine`):**
   - **Hybrid Post-Quantum Handshake:** Devices pair optically via QR codes (`60-digit` Safety Numbers over `5,200` SHA-512 rounds) using per-device `Ed25519` signing keys and `XWingMLKEM768X25519` (`ML-KEM-768` + `X25519`) hybrid KEM keys.
   - **Zero-Knowledge Sealed Envelopes:** Sync deltas travel exclusively inside forward-secret `HKDF-SHA256` ratcheted, fixed-bucket (`4 KB` / `64 KB` / `1 MB`) `AES-256-GCM` envelopes over **Local Wi-Fi & Hotspot Peer Sync** (`_curiosync._tcp`), opt-in **Encrypted iCloud Relay** (`CurioZeroKnowledgeZone`), or a **Blind Mailbox Folder**.
4. **Media & Outbound Network Hygiene:**
   - **MediaVault:** Imported images are verified against `12,000px` / `100MP` decompression bomb ceilings, stripped of GPS/EXIF/TIFF metadata fail-closed, SHA-256 content-addressed, and partitioned into `.cenc` encrypted storage whenever referenced by a locked collection.
   - **Fail-Closed Air-Gap Boundary:** Offline Mode is **ON by default**. User-enabled HTTPS requests run over ephemeral, cookie-free `URLSession` configurations guarded by `NetworkBoundaryGuard` (streaming `15 MB` payload enforcement, HTTPS-only validation, redirect credential stripping, and special-use/private IPv4 & IPv6 SSRF blocking).
5. **Compiler & Process Hardening:** All targets compile under **Swift 6** (`SWIFT_STRICT_CONCURRENCY = complete`) with **Xcode Enhanced Security v2** (`ENABLE_ENHANCED_SECURITY = YES`, `com.apple.security.hardened-process`, `arm64e` Pointer Authentication + `arm64e.x1` checked pointer arithmetic on iOS, ARM MTE checked allocations, and App Sandbox on macOS).

## Reporting a Vulnerability

If you discover a security or privacy issue in Curio, please report it privately before opening a public issue:

- **Email:** [ryanmmcmillen@icloud.com](mailto:ryanmmcmillen@icloud.com)
- **Subject:** `[Curio Security] <brief summary>`

We aim to acknowledge reports within 48 hours and ship a verified fix promptly.
