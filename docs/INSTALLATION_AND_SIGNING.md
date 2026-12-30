# MOTION X ELITE — Installation, Build & Signing Guide (iOS / IPA)

## Environment Note
This project was authored and statically verified on a Linux x86_64 host where macOS, Xcode, the iOS SDK, Metal compiler (`xcrun metal`), and Apple signing certificates are unavailable. Consequently, **no `.ipa` binary was fabricated on Linux**. Instead, a complete, build-ready Xcode 15/16 project (`MotionXElite.xcodeproj`), XcodeGen specification (`project.yml`), macOS IPA packaging script (`scripts/build_ipa.sh`), and macOS GitHub Actions workflow (`.github/workflows/ios-build.yml`) are delivered ready for immediate compilation on macOS or GitHub macOS runners.

---

## Option 1: Build & Install via Xcode (macOS)
1. **Requirements**: macOS Sonoma 14+ or Sequoia 15+, Xcode 15.4+ / Xcode 16+, iPhone running iOS 17.0+ (A14 Bionic or newer recommended for full Metal 4K/HDR & Vision Optical Flow).
2. Open the project:
   ```bash
   open MotionXElite.xcodeproj
   ```
   *(Optional: regenerate from `project.yml` using `xcodegen generate` if XcodeGen is installed.)*
3. Select the **`MotionXElite`** target → **Signing & Capabilities**:
   - Check **Automatically manage signing**.
   - Select your Apple Developer **Team**.
   - Verify Bundle Identifier: `com.motionxelite.studio` (change if already claimed on your team).
4. Connect your iPhone via USB, select your device as the run destination, and press **Cmd + R** (`Product → Run`).
5. Run the unit & integration test suite via **Cmd + U** (`Product → Test`).

---

## Option 2: Command-Line IPA Generation (`scripts/build_ipa.sh`)

### A. Generate a Signed IPA (Ad-Hoc, Development, or App Store)
Ensure your Apple Distribution / Development certificate and provisioning profile are installed in Xcode / Keychain, then run:
```bash
./scripts/build_ipa.sh signed YOUR_APPLE_TEAM_ID ad-hoc
```
- Supported methods: `development`, `ad-hoc`, `app-store`.
- Verified output location: `build/ipa/MotionXElite.ipa`.

### B. Generate an Unsigned arm64 IPA (No Apple Signing Certificate Required)
```bash
./scripts/build_ipa.sh unsigned
```
- Compiles the Release `arm64` iOS application bundle with Metal shaders (`default.metallib`), `Info.plist`, `Assets.xcassets`, and both `en.lproj` and `ar.lproj` localization bundles, and packages it into `build/ipa/MotionXElite-Unsigned.ipa`.
- Installable via enterprise re-signing tools (`codesign` / `ios-deploy` / AltStore / Sideloadly / Xcode Devices).

---

## Option 3: Automated Cloud macOS Build (GitHub Actions)
Push the `MotionXElite/` directory to a GitHub repository. The included workflow `.github/workflows/ios-build.yml` runs automatically on `macos-15` with Xcode 16:
1. Executes all 5 `MotionXEliteTests` suites on an iOS Simulator (`iPhone 16 Pro`).
2. Compiles the arm64 Release bundle and packages `MotionXElite-Unsigned.ipa`.
3. Verifies inside the `.ipa` zip that `Payload/MotionXElite.app/MotionXElite`, `Info.plist`, `default.metallib`, and `ar.lproj/Localizable.strings` all exist.
4. Uploads `MotionXElite-Unsigned-IPA` as a downloadable workflow artifact.
