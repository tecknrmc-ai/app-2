#!/usr/bin/env python3
"""Channel strip UX: 0 dB faders, IO dropdown closed, buttons off, grey title, live flow."""
from pathlib import Path
import re

# ---- CoachModels: SSL defaults + seed faders at 0 ----
cm = Path("App 2/CoachModels.swift")
t = cm.read_text()
t2 = t.replace("var dynIn: Bool = true", "var dynIn: Bool = false", 1)
t2 = t2.replace("var eqIn: Bool = true", "var eqIn: Bool = false", 1)
t2 = t2.replace("var insertIn: Bool = true", "var insertIn: Bool = false", 1)
if t2 != t:
    print("SSL dynIn/eqIn/insertIn default off")
    t = t2
else:
    print("SSL defaults already off or pattern missing")
t = re.sub(r"faderDb:\s*-?[0-9.]+", "faderDb: 0", t)
print("seed faderDb set to 0")
cm.write_text(t)

csm = Path("App 2/ChannelStripModel.swift")
if csm.exists():
    c = csm.read_text()
    c2 = c.replace("automationMode: .read", "automationMode: .off", 1)
    if c2 != c:
        print("automationMode default off")
        c = c2
    csm.write_text(c)

rp = Path("App 2/RMCChannelStripView.swift")
r = rp.read_text()

old_header = '''        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(SSLMetal.bay)
    }

    private var inputBay:'''
new_header = '''        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        // Grey title plate so track name / CH number are easy to read.
        .background(
            LinearGradient(
                colors: [Color(white: 0.28), Color(white: 0.18), Color(white: 0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay(Rectangle().stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var inputBay:'''
if old_header in r:
    r = r.replace(old_header, new_header, 1)
    print("header grey title plate")
elif "Grey title plate" in r:
    print("header already grey")
else:
    print("WARN header pattern missing")

if "@State private var openIO" not in r:
    r = r.replace(
        "    @State private var routeMenu: String?\n",
        "    @State private var routeMenu: String?\n    @State private var openIO = false\n",
        1,
    )
    print("openIO state")

if "private var ioBay:" not in r:
    marker = "    private var routeBay: some View {"
    io_def = '''    /// IN / OUT routing collapses so the strip starts clean. Opens on demand.
    private var ioBay: some View {
        VStack(alignment: .leading, spacing: 4) {
            HardwareClick { openIO.toggle() } label: {
                HStack(spacing: 6) {
                    Text("IN / OUT")
                        .font(.system(size: 9, weight: .heavy, design: .monospaced))
                        .foregroundStyle(SSLMetal.amber)
                    Spacer(minLength: 0)
                    Image(systemName: openIO ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(SSLMetal.slate)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
            }
            if openIO {
                routeBay
            }
        }
    }

    private var routeBay: some View {'''
    if marker in r:
        r = r.replace(marker, io_def, 1)
        print("ioBay added")

# Only swap layout call sites (not the routeBay definition body)
r = r.replace("{ routeBay }", "{ ioBay }")
r = r.replace("tallBay(minHeight: bay) { routeBay }", "tallBay(minHeight: bay) { ioBay }")
print("layout uses ioBay")

old_fader_pos = '''    private func position(_ db: Float) -> CGFloat {
        CGFloat(min(1, max(0, (db + 60) / 72)))
    }
}'''
new_fader_pos = '''    /// Maps dB onto the same scale as the mark list so 0 sits on the 0 tick.
    private func position(_ db: Float) -> CGFloat {
        let marks: [Float] = [12, 6, 0, -6, -16, -24, -36, -48, -60]
        let clamped = min(12, max(-60, db))
        for i in 0..<(marks.count - 1) {
            let hi = marks[i]
            let lo = marks[i + 1]
            if clamped <= hi && clamped >= lo {
                let t = (hi - clamped) / max(0.0001, hi - lo)
                let topFrac = CGFloat(i) / CGFloat(marks.count - 1)
                let botFrac = CGFloat(i + 1) / CGFloat(marks.count - 1)
                return 1 - (topFrac + (botFrac - topFrac) * CGFloat(t))
            }
        }
        return clamped >= 12 ? 1 : 0
    }
}'''
if old_fader_pos in r:
    r = r.replace(old_fader_pos, new_fader_pos, 1)
    print("SSLScaledFader 0-aligned")
elif "Maps dB onto the same scale" in r:
    print("SSLScaledFader already aligned")

old_strip = '''            let minDb: Float = -60
            let maxDb: Float = 6
            let norm = CGFloat((db - minDb) / (maxDb - minDb))'''
new_strip = '''            let minDb: Float = -60
            let maxDb: Float = 12
            // Same span as SSLScaledFader so 0 dB matches the meter zero.
            let norm = CGFloat((db - minDb) / (maxDb - minDb))'''
if old_strip in r:
    r = r.replace(old_strip, new_strip, 1)
    print("StripFader range +12")

rp.write_text(r)
print("done")
