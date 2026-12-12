# Project Build & Editing Rules
- Always edit existing `.swift` files directly; do not modify `.xcodeproj` files unless asked.
- After editing Swift files, verify the build using:
  `xcodebuild -scheme "App 2" -destination 'generic/platform=iOS' build`
