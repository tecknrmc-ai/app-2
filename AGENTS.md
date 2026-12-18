# Project Build & Editing Rules
- Always edit existing `.swift` files directly; do not modify `.xcodeproj` files unless asked.
- **Canonical App 2 only:** `/Volumes/Lexar/App 2/App 2.xcodeproj`
  - Do not open Desktop backups or copilot worktrees for App 2 — they share the same bundle id and used to overwrite Lexar DerivedData.
  - Save all corrections only under `/Volumes/Lexar/App 2`.
- Xcode workspace DerivedData is pinned (WorkspaceSettings) to:
  - `/Volumes/Lexar/App2Build`
- CLI builds (always use the Lexar script):
  - macOS → `/Volumes/Lexar/App2Build` (mirrored to `/Volumes/Lexar/App2BuildMac`)
  - iOS → `/Volumes/Lexar/App2BuildIOS`
- Preferred command:
  `scripts/build_lexar.sh`
  - macOS only: `scripts/build_lexar.sh mac`
  - iOS only: `scripts/build_lexar.sh ios`
  - Recover Xcode “invalid reuse after initialization failure”: `scripts/build_lexar.sh clean mac`
- Never point Xcode at `~/Library/Developer/Xcode/DerivedData/App_2-*` for this project — WorkspaceSettings pins Lexar `App2Build` only. Concurrent Library + Lexar DerivedData builds corrupt the build DB and surface that reuse error.
- The script refuses any project root other than `/Volumes/Lexar/App 2`, strips exFAT AppleDouble `._*` junk, then resigns.
- After a successful build, the live macOS app is:
  `/Volumes/Lexar/App2Build/Build/Products/Debug/App 2.app`
