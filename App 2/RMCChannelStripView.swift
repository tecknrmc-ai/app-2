// TEMPORARILY truncated on remote — restore from git history, then keep the mobile fix.
//
// From a local clone of this repo:
//
//   git fetch origin
//   git checkout 623dbbdc9e567b76af9a06931dce8626a90f3107 -- "App 2/RMCChannelStripView.swift"
//   git apply channel-strip-mobile-onesection.patch
//   git add "App 2/RMCChannelStripView.swift"
//   git commit -m "iOS mobile: channel strips one continuous section (height < 520)"
//   git push
//
// Layout rule after patch:
//   columnHeight < 520  → single continuous ScrollView (phone)
//   columnHeight >= 520 → split upper scroll + fixed fader (tall mixer)
//
// If your local working tree still has the full file from before the truncate,
// prefer that and only apply the patch if useSingleSection is missing.
