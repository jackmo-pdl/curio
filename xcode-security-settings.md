# Xcode Security Settings

Security build settings, architecture slice, and entitlement decisions for **Curio** (`Curio` macOS, `CurioiOS`, extensions/widgets, and `Packages/CurioCore`).

## Enabled settings

- `ENABLE_ENHANCED_SECURITY` to `YES`: Enabled at the project level in `project.yml` so every target inherits compiler-driven protections (`ENABLE_POINTER_AUTHENTICATION`, stack variable zero-initialization, `ENABLE_SECURITY_COMPILER_WARNINGS`, `GCC_WARN_SHADOW`, `CLANG_WARN_EMPTY_BODY`, `CLANG_CXX_STANDARD_LIBRARY_HARDENING`, and C/C++ typed allocator metadata).
- `ENABLE_POINTER_AUTHENTICATION`: Cascaded (`YES`) across iOS (`arm64 + arm64e + arm64e.x1`) paired with `Curio.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings` (`iOSPackagesShouldBuildARM64e = YES`) and `LSMinimumSystemVersion = 26.5` on `CurioiOS` for Apple Silicon Mac compatibility. Explicitly overridden to `NO` on macOS targets (`Curio`, `CurioShareExtension`, `CurioMacWidgets`) alongside `"EXCLUDED_ARCHS[sdk=macosx*]": x86_64` so Xcode `Product -> Archive` resolves `CurioCore` cleanly and `Curio.app` launches across macOS 15.0 through 27.0+ without the pre-26.5 `arm64e` launch restriction.
- `ENABLE_HARDWARE_CHECKED_POINTER_ARITHMETIC_SLICE` to `YES`: Enabled on `CurioiOS`, `CurioiOSShareExtension`, and `CurioiOSWidgets` to emit the `arm64e.x1` (`FEAT_CPA2`, FPAC, and `pauth-lr`) slice for runtime pointer-arithmetic overflow checking on A20 Pro+ hardware.
- `com.apple.security.hardened-process` (`enhanced-security-version-string = "2"`, `hardened-heap = true`, `dyld-ro = true`, `platform-restrictions-string = "2"`): Enabled across `Curio/Curio.entitlements`, `Curio/CurioAppStore.entitlements`, `CurioiOS/CurioiOSAppStore.entitlements` (wired to all `Debug`, `Release`, and `AppStoreRelease` configurations), and all app extension `.entitlements` plists.
- `com.apple.security.hardened-process.checked-allocations` + `com.apple.security.hardened-process.checked-allocations.soft-mode`: Enabled across `Curio` and `CurioiOS` so ARM Memory Tagging Extension (MTE) tags heap allocations and surfaces simulated crash reports before hard-abort enforcement.
- `com.apple.security.hardened-process.checked-allocations.enforce-checked-pointer-arithmetic-overflow`: Enabled on `CurioiOS` alongside the `arm64e.x1` slice and `checked-allocations`.
- `SWIFT_STRICT_CONCURRENCY` to `complete`: Enforces full Swift 6 actor isolation and `Sendable` checking across every Xcode target in addition to `Packages/CurioCore` (`swift-tools-version: 6.0`).
- `DEAD_CODE_STRIPPING` to `YES`: Enabled project-wide (previously unset/disabled on `Curio`) to strip unreachable symbols from shipped binaries and shrink attack surface.
- `ENABLE_APP_SANDBOX` to `YES` and `ENABLE_HARDENED_RUNTIME` to `YES`: Enabled across all `Curio` macOS configurations (`Debug`, `Release`, `AppStoreRelease`), matching `com.apple.security.app-sandbox = true` in both Direct `.dmg` (`Curio.entitlements`) and Mac App Store (`CurioAppStore.entitlements`) builds. Direct macOS `.entitlements` (`Curio.entitlements`, `CurioShareExtension.entitlements`, `CurioMacWidgets.entitlements`) intentionally omit profile-restricted `keychain-access-groups` (so Developer ID builds without an embedded provisioning profile pass AMFI validation cleanly) and use the Team-ID-prefixed App Group `52ZFU5Q53N.group.com.curiodb.app` across all macOS targets.
- `ENABLE_USER_SCRIPT_SANDBOXING` to `YES`: Sandboxes any build-phase scripts.
- `GCC_NO_COMMON_BLOCKS` to `YES`: Disallows tentative C global symbol merging.
- `GCC_WARN_ABOUT_RETURN_TYPE` to `YES_ERROR`: Treats missing C/ObjC non-void returns as hard build errors (`-Werror=return-type`).
- `GCC_WARN_UNINITIALIZED_AUTOS` to `YES_AGGRESSIVE`: Flags conditional and unconditional uninitialized stack reads (`-Wuninitialized -Wconditional-uninitialized`).
- `GCC_WARN_64_TO_32_BIT_CONVERSION` to `YES`: Flags implicit 64-to-32-bit integer narrowing.
- `GCC_TREAT_IMPLICIT_FUNCTION_DECLARATIONS_AS_ERRORS` to `YES`: Blocks implicit C function declarations (`-Werror=implicit-function-declaration`).
- `CLANG_WARN_IMPLICIT_FALLTHROUGH` to `YES`, `CLANG_WARN_ENUM_CONVERSION` to `YES`, `CLANG_WARN_INFINITE_RECURSION` to `YES`, `CLANG_WARN_SUSPICIOUS_MOVE` to `YES`: Enabled project-wide for defensive C/ObjC/C++ interop hygiene.
- `CLANG_ANALYZER_SECURITY_FLOATLOOPCOUNTER` to `YES`, `CLANG_ANALYZER_SECURITY_INSECUREAPI_RAND` to `YES`, `CLANG_ANALYZER_SECURITY_INSECUREAPI_STRCPY` to `YES`, `CLANG_TIDY_BUGPRONE_REDUNDANT_BRANCH_CONDITION` to `YES`: Enabled project-wide for Xcode *Analyze* passes.

## Disabled settings

- `COPY_PHASE_STRIP` (`NO` in `Release` / `AppStoreRelease`): Kept at Xcode's archive default so `xcodebuild archive` preserves symbol tables until post-archive `.dSYM` extraction and App Store / Direct release stripping (`STRIP_INSTALLED_PRODUCT = YES`).

## Deferred

Settings considered during the audit and intentionally deferred for staged rollout:

- Hard-mode MTE (`removing com.apple.security.hardened-process.checked-allocations.soft-mode`): Currently deployed in Apple-recommended `soft-mode` across `Curio` and `CurioiOS`. Promote to hard-abort mode after reviewing M5 / A19 field diagnostic reports via local `MetricKit` logs.
- `SWIFT_TREAT_WARNINGS_AS_ERRORS` / `GCC_TREAT_WARNINGS_AS_ERRORS`: Deferred so minor SDK deprecation notices in beta Xcode toolchains do not block emergency security hotfixes; zero-warning builds are verified in CI via `scripts/check_constraints.sh`.
- `ENABLE_C_BOUNDS_SAFETY` and `ENABLE_CPLUSPLUS_BOUNDS_SAFE_BUFFERS`: Curio is a 100% Swift 6 codebase with zero custom `.c` / `.cpp` / `.mm` sources; revisit only if custom C/C++ sources are ever introduced.
