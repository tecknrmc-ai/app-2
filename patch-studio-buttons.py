#!/usr/bin/env python3
"""Unblock studio top menu / mixer buttons (macOS hit-testing)."""
from pathlib import Path

# --- HardwareClick: Button instead of onTapGesture ---
cv = Path("App 2/CareerViews.swift")
t = cv.read_text()
old_hw = '''struct HardwareClick<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label
    @State private var down = false

    var body: some View {
        label()
            .scaleEffect(down ? 0.96 : 1)
            .opacity(down ? 0.7 : 1)
            .animation(.easeOut(duration: 0.08), value: down)
            .contentShape(Rectangle())
            .onTapGesture { fire() }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default) { fire() }
    }

    private func fire() {
        down = true
        PlatformHaptics.medium()
        action()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { down = false }
    }
}'''
new_hw = '''struct HardwareClick<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label
    @State private var down = false

    var body: some View {
        // Button receives clicks more reliably than onTapGesture under menus/scroll/overlays.
        Button(action: fire) {
            label()
                .scaleEffect(down ? 0.96 : 1)
                .opacity(down ? 0.7 : 1)
                .animation(.easeOut(duration: 0.08), value: down)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func fire() {
        down = true
        PlatformHaptics.medium()
        action()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { down = false }
    }
}'''
if old_hw in t:
    t = t.replace(old_hw, new_hw, 1)
    cv.write_text(t)
    print("HardwareClick -> Button")
elif "Button(action: fire)" in t and "struct HardwareClick" in t:
    print("HardwareClick already Button-based")
else:
    print("WARN: HardwareClick pattern not found")

# --- StudioDeck chrome ---
sd = Path("App 2/StudioDeck.swift")
s = sd.read_text()

old_arr = '''            VStack(spacing: 0) {
                commandBar
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                HStack(spacing: 0) {'''
new_arr = '''            VStack(spacing: 0) {
                commandBar
                    .zIndex(40)
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(40)
                HStack(spacing: 0) {'''
if old_arr in s:
    s = s.replace(old_arr, new_arr, 1)
    print("commandBar/studioMenu zIndex")
elif ".zIndex(40)" in s:
    print("zIndex already applied")

old_menu = '''    private var studioMenu: some View {
        let pages: [DawSub] = [.timeline, .mixer, .auv3, .lyrics]
        return HStack(spacing: 6) {
            ForEach(pages) { item in
                Button { store.subview = item } label: {
                    Text(item.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.subview == item ? Color.black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.subview == item ? Color.coachAmber : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }'''
new_menu = '''    private var studioMenu: some View {
        let pages: [DawSub] = [.timeline, .mixer, .auv3, .lyrics]
        return HStack(spacing: 6) {
            ForEach(pages) { item in
                HardwareClick {
                    store.subview = item
                    store.releaseControl()
                } label: {
                    Text(item.label)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(store.subview == item ? Color.black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(store.subview == item ? Color.coachAmber : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .contentShape(Rectangle())
                }
            }
        }
        .contentShape(Rectangle())
    }'''
if old_menu in s:
    s = s.replace(old_menu, new_menu, 1)
    print("studioMenu HardwareClick")
elif "store.subview = item\n                    store.releaseControl()" in s:
    print("studioMenu already patched")

# hamburger menu hit area
if ".zIndex(41)" not in s:
    old_smb = '''        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var tempoStepper:'''
    new_smb = '''        .menuStyle(.borderlessButton)
        .fixedSize()
        .contentShape(Rectangle())
        .zIndex(41)
    }

    private var tempoStepper:'''
    if old_smb in s:
        s = s.replace(old_smb, new_smb, 1)
        print("studioMenuButton hit shape")

if "store.controlHeld = false" not in s:
    s = s.replace(
        ".onAppear { store.releaseControl() }",
        ".onAppear {\n            store.releaseControl()\n            store.controlHeld = false\n        }",
        1,
    )
    print("force releaseControl on appear")

sd.write_text(s)
print("StudioDeck written")

# PlatformSupport: Arrangement drop must not steal clicks
ps = Path("App 2/PlatformSupport.swift")
if ps.exists():
    p = ps.read_text()
    old_hit = '''    override func hitTest(_ point: NSPoint) -> NSView? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if NSPasteboard(name: .drag).canReadObject(forClasses: [NSURL.self], options: options) {
            return self
        }
        return nil
    }'''
    new_hit = '''    override func hitTest(_ point: NSPoint) -> NSView? {
        // Never steal normal clicks — only file drags from Finder.
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let board = NSPasteboard(name: .drag)
        guard board.canReadObject(forClasses: [NSURL.self], options: options) else {
            return nil
        }
        return super.hitTest(point) ?? self
    }'''
    if old_hit in p:
        p = p.replace(old_hit, new_hit, 1)
        ps.write_text(p)
        print("ArrangementDrop hitTest tightened")

print("done")
