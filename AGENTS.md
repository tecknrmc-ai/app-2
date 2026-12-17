# Project Build & Editing Rules
- Always edit existing `.swift` files directly; do not modify `.xcodeproj` files unless asked.
- Source of truth lives on the Lexar drive at `/Volumes/Lexar/App 2`. Save all corrections there.
- Always build through Lexar DerivedData (never leave products only in `~/Library/Developer/Xcode/DerivedData`):
  - macOS → `/Volumes/Lexar/App2BuildMac`
  - iOS → `/Volumes/Lexar/App2BuildIOS`
- Preferred command (updates Lexar folders, strips AppleDouble `._*` junk, stamps `info.plist`, then codesigns):
  `scripts/build_lexar.sh`
  - macOS only: `scripts/build_lexar.sh mac`
  - iOS only: `scripts/build_lexar.sh ios`
- Do not rely on bare `xcodebuild` into Lexar without that script — exFAT AppleDouble files break CodeSign. The script builds with `CODE_SIGNING_ALLOWED=NO`, strips `._*`, then resigns.
- After a successful build, the live macOS app is:
  `/Volumes/Lexar/App2BuildMac/Build/Products/Debug/App 2.app`
