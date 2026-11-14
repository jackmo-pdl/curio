# Security Policy

## Local-First & Zero-Telemetry Architecture

Curio is engineered around a strict local-first security model:

1. **Zero Cloud Storage or Telemetry:** All collections, schemas, FTS5 indexes, and media live locally on your Mac (`SQLite3` in WAL mode with `PRAGMA secure_delete = ON`). Curio embeds zero third-party SDKs, analytics trackers, or crash-reporting frameworks (`NSPrivacyTracking = false`).
2. **Encryption at Rest (`CryptoKit`):**
   - **Secret Fields & Locked Collections:** Encrypted locally using authenticated **AES-256-GCM** (`CryptoKit.AES.GCM`) with unique 96-bit nonces per encryption operation.
   - **Key Storage:** Vault master keys are stored strictly in the local macOS Keychain with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (never synced off-device), or optionally derived in-memory via a RAM-only passphrase.
   - **Portable Encrypted Backups (`.curioarchive`):** Derived via **600,000-round `PBKDF2-HMAC-SHA256`** with a random 256-bit salt and authenticated AES-256-GCM payload integrity.
3. **Media Hygiene:** Imported cover images are SHA-256 deduplicated, stripped of GPS/EXIF metadata, and encrypted on disk whenever their parent collection is locked.
4. **Outbound Network Boundary:** Offline Mode is enabled by default. Optional user-initiated Catalog Auto-Fill requests run over ephemeral, cookie-free `URLSession` configurations guarded by `NetworkBoundaryGuard` (enforcing HTTPS-only and blocking loopback, link-local, metadata, and RFC 1918 private IP ranges).

## Reporting a Vulnerability

If you discover a security or privacy issue in Curio, please report it privately before opening a public issue:

- **Email:** [ryanmmcmillen@icloud.com](mailto:ryanmmcmillen@icloud.com)
- **Subject:** `[Curio Security] <brief summary>`

We aim to acknowledge reports within 48 hours and ship a verified fix promptly.
