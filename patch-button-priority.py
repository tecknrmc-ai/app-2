#!/usr/bin/env python3
"""Uniform button priority layering above decorative/data layers."""
from pathlib import Path
import re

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
        .zIndex(1000)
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
    print("HardwareClick zIndex 1000")

if "struct CoachHitPriority" not in t:
    insert_at = t.find("struct PressClick")
    helper = """/// Raises controls above arrangement chrome, meters, and drop layers.
struct CoachHitPriority: ViewModifier {
    var rank: Double = 1000
    func body(content: Content) -> some View {
        content
            .allowsHitTesting(true)
            .zIndex(rank)
            .contentShape(Rectangle())
    }
}

extension View {
    /// Uniform button priority — above decorative / data layers.
    func coachButtonLayer(_ rank: Double = 1000) -> some View {
        modifier(CoachHitPriority(rank: rank))
    }

    /// Top chrome (command bar, page tabs).
    func coachChromeLayer() -> some View {
        modifier(CoachHitPriority(rank: 5000))
    }
}

"""
    if insert_at > 0:
        t = t[:insert_at] + helper + t[insert_at:]
        print("CoachHitPriority helpers")

cv.write_text(t)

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
if old_drop in s:
    s = s.replace(old_drop, ".onDrop(of: arrangementDropTypes, isTargeted: $audioDropHover, perform: arrangementDrop(providers:))\n", 1)
    print("removed ArrangementFileDrop")

# Force chrome to top layer
patterns = [
    (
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
        """                commandBar
                    .zIndex(5000)
                    .allowsHitTesting(true)
                    .layoutPriority(10)
                    .contentShape(Rectangle())
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(5000)
                    .allowsHitTesting(true)
                    .layoutPriority(10)
                    .contentShape(Rectangle())
""",
    ),
    (
        """                commandBar
                    .zIndex(40)
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(40)
""",
        """                commandBar
                    .zIndex(5000)
                    .allowsHitTesting(true)
                    .layoutPriority(10)
                    .contentShape(Rectangle())
                studioMenu
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .zIndex(5000)
                    .allowsHitTesting(true)
                    .layoutPriority(10)
                    .contentShape(Rectangle())
""",
    ),
]
for old, new in patterns:
    if old in s:
        s = s.replace(old, new, 1)
        print("chrome -> 5000")
        break
else:
    if ".zIndex(5000)" in s:
        print("chrome already 5000")
    else:
        print("WARN chrome pattern")

if ".focusable()" in s and ".focusable(false)" not in s:
    s = s.replace(".focusable()", ".focusable(false)", 1)

sd.write_text(s)
print("done")
