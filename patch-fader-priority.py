#!/usr/bin/env python3
"""Faders and knobs: priority layering so nothing covers drag controls."""
from pathlib import Path

r_path = Path("App 2/RMCChannelStripView.swift")
r = r_path.read_text()

# Every controlGrab site gets hit priority immediately above it
parts = r.split(".controlGrab")
out = [parts[0]]
for part in parts[1:]:
    prev = out[-1]
    if "zIndex(1000)" not in prev[-150:]:
        out[-1] = prev + "\n            .allowsHitTesting(true)\n            .zIndex(1000)"
    out.append(".controlGrab" + part)
r = "".join(out)

# masterBay container priority
i = r.find("private var masterBay")
if i >= 0:
    j = r.find("\n    private var ", i + 20)
    if j < 0:
        j = r.find("\n    private func ", i + 20)
    body = r[i:j]
    if ".zIndex(1000)" not in body[-120:]:
        body2 = body.replace(
            """.padding(3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
    }
""",
            """.padding(3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSLMetal.bay)
        .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
        .contentShape(Rectangle())
        .allowsHitTesting(true)
        .zIndex(1000)
    }
""",
            1,
        )
        r = r[:i] + body2 + r[j:]
        print("masterBay priority")

# Define controlGrab with highPriorityGesture if missing
if "func controlGrab" not in r:
    r += """

// MARK: - High-priority drag for faders / knobs
extension View {
    /// Drag handler that stays above meters and decorative overlays.
    func controlGrab(onChanged: @escaping (DragGesture.Value) -> Void) -> some View {
        self
            .contentShape(Rectangle())
            .allowsHitTesting(true)
            .zIndex(1000)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged(onChanged)
            )
    }
}
"""
    print("added controlGrab")
else:
    # Ensure existing controlGrab uses highPriorityGesture if it only uses gesture
    if "func controlGrab" in r and "highPriorityGesture" not in r[r.find("func controlGrab"):r.find("func controlGrab") + 400]:
        print("controlGrab present — verify highPriorityGesture manually if drags still fail")

r_path.write_text(r)
print("zIndex(1000) count", r.count("zIndex(1000)"))

cv = Path("App 2/CareerViews.swift")
if cv.exists():
    t = cv.read_text()
    if "coachFaderLayer" not in t and "coachChromeLayer" in t:
        t = t.replace(
            """    func coachChromeLayer() -> some View {
        modifier(CoachHitPriority(rank: 5000))
    }
}""",
            """    func coachChromeLayer() -> some View {
        modifier(CoachHitPriority(rank: 5000))
    }

    func coachFaderLayer() -> some View {
        modifier(CoachHitPriority(rank: 1000))
    }
}""",
        )
        cv.write_text(t)
        print("coachFaderLayer")

print("done")
