#!/usr/bin/env python3
"""Patch StartupHub layout in ContentView.swift (Lexar-safe)."""
from pathlib import Path

p = Path("App 2/ContentView.swift")
text = p.read_text()

if "@State private var showTutorials" not in text:
    text = text.replace(
        '''struct StartupHub: View {
    @Environment(CoachStore.self) private var store
    @State private var page = "New Project"
''',
        '''struct StartupHub: View {
    @Environment(CoachStore.self) private var store
    @State private var page = "New Project"
    @State private var showTutorials = true
    @State private var showNews = true
''',
        1,
    )
    print("added side panel state")

old_body = '''    var body: some View {
        ZStack {
            Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea()
            VStack(spacing: 12) {
                header
                GeometryReader { geo in
                    let columns = geo.size.width > 980
                    if columns {
                        HStack(alignment: .top, spacing: 12) {
                            tutorialsCard.frame(maxWidth: 280)
                            projectCard.frame(maxWidth: .infinity)
                            newsCard.frame(maxWidth: 300)
                        }
                    } else {
                        ScrollView {
                            VStack(spacing: 12) {
                                tutorialsCard
                                projectCard
                                newsCard
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
'''

new_body = '''    var body: some View {
        ZStack {
            Color(red: 13/255, green: 17/255, blue: 26/255).ignoresSafeArea()
            VStack(spacing: 10) {
                header
                GeometryReader { geo in
                    let wide = geo.size.width > 980
                    let sideW: CGFloat = min(240, max(200, geo.size.width * 0.22))
                    if wide {
                        HStack(alignment: .top, spacing: 10) {
                            if showTutorials {
                                tutorialsCard
                                    .frame(width: sideW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                            projectCard
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .clipped()
                            if showNews {
                                newsCard
                                    .frame(width: sideW)
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipped()
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .clipped()
                    } else {
                        ScrollView {
                            VStack(spacing: 10) {
                                if showTutorials { tutorialsCard }
                                projectCard
                                if showNews { newsCard }
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
'''

if old_body in text:
    text = text.replace(old_body, new_body, 1)
    print("layout updated")
elif "let sideW: CGFloat" in text:
    print("layout already patched")
else:
    print("WARN: body pattern not found — check ContentView")

# Header toggles
if 'HardwareClick { showTutorials.toggle()' not in text:
    old_h = '''            Spacer()
        }
        .foregroundStyle(.white)
    }

    private var tutorialsCard'''
    new_h = '''            Spacer(minLength: 8)
            HardwareClick { showTutorials.toggle() } label: {
                Text("Tutorials")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showTutorials ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showTutorials ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.08), in: Capsule())
            }
            HardwareClick { showNews.toggle() } label: {
                Text("News")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(showNews ? .black : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showNews ? Color(red: 50/255, green: 215/255, blue: 120/255) : Color.white.opacity(0.08), in: Capsule())
            }
        }
        .foregroundStyle(.white)
    }

    private var tutorialsCard'''
    if old_h in text:
        text = text.replace(old_h, new_h, 1)
        print("header toggles added")
    else:
        print("WARN: header end not found")

# Smaller tab row
old_tabs = '''                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(pages, id: \.self) { item in
                            HardwareClick { page = item } label: {
                                Text(item)
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(page == item ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(page == item ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.06), in: Capsule())
                            }
                        }
                    }
                }'''
new_tabs = '''                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(pages, id: \.self) { item in
                            HardwareClick { page = item } label: {
                                Text(item)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(page == item ? .black : .white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(page == item ? Color(red: 242/255, green: 162/255, blue: 44/255) : Color.white.opacity(0.06), in: Capsule())
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: 32)'''
if old_tabs in text:
    text = text.replace(old_tabs, new_tabs, 1)
    print("tab row smaller")
elif ".frame(height: 32)" in text:
    print("tab row already smaller")

# Clip hub cards
old_hub = '''            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

}'''
# Only first hubCard in StartupHub — be careful
marker = '''    private func hubCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
    }'''
repl = '''    private func hubCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 22/255, green: 28/255, blue: 38/255).opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .clipped()
    }'''
if marker in text:
    text = text.replace(marker, repl, 1)
    print("hubCard clipped")

p.write_text(text)
print("done", p)
