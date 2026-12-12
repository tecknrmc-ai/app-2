#!/usr/bin/env python3
"""Fix Mac: page/studio buttons blocked (menus worked, Buttons did not)."""
from pathlib import Path

sd = Path("App 2/StudioDeck.swift")
s = sd.read_text()

old_drop = """        #if os(macOS)
        .overlay {
            ArrangementFileDrop(isTargeted: $audioDropHover) { urls in
                store.importArrangementFiles(urls)
                for url in urls where url.lastPathComponent.hasPrefix("rmc-drop-") {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
        #else
        .onDrop(of: arrangementDropTypes, isTargeted: $audioDropHover, perform: arrangementDrop(providers:))
        #endif
"""
new_drop = """        // SwiftUI onDrop — NSView ArrangementFileDrop was intercepting Mac clicks.
        .onDrop(of: arrangementDropTypes, isTargeted: $audioDropHover, perform: arrangementDrop(providers:))
"""
if old_drop in s:
    s = s.replace(old_drop, new_drop, 1)
    print("removed ArrangementFileDrop overlay")
elif "NSView ArrangementFileDrop was intercepting" in s:
    print("drop already fixed")
else:
    print("WARN: drop overlay pattern not found")

if ".zIndex(50)" not in s:
    s = s.replace(
        """                commandBar
                    .zIndex(40)
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(40)
""",
        """                commandBar
                    .zIndex(50)
                    .allowsHitTesting(true)
                    .layoutPriority(2)
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(50)
                    .allowsHitTesting(true)
                    .layoutPriority(2)
""",
    )
    if ".zIndex(50)" in s:
        print("chrome zIndex 50")
else:
    print("chrome already zIndex 50")

if ".focusable()" in s and ".focusable(false)" not in s:
    s = s.replace(".focusable()", ".focusable(false)", 1)
    print("focusable(false)")
elif ".focusable(false)" in s:
    print("focusable already false")

sd.write_text(s)

cv = Path("App 2/CareerViews.swift")
t = cv.read_text()
i = t.find("struct HardwareClick<Label: View>: View {")
j = t.find("struct PressClick", i)
new_hw = """struct HardwareClick<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: () -> Label
    @State private var down = false

    var body: some View {
        Button(action: fire) {
            label()
                .scaleEffect(down ? 0.96 : 1)
                .opacity(down ? 0.7 : 1)
                .animation(.easeOut(duration: 0.08), value: down)
                .frame(minWidth: 12, minHeight: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .contentShape(Rectangle())
        .allowsHitTesting(true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func fire() {
        down = true
        PlatformHaptics.medium()
        action()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { down = false }
    }
}

"""
if i >= 0 and j > i:
    t = t[:i] + new_hw + t[j:]
    cv.write_text(t)
    print("HardwareClick borderless")
else:
    print("WARN HardwareClick")

print("done")
