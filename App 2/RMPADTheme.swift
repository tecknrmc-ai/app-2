import SwiftUI

enum RMPADTheme {
    static let bgDeep = Color(red: 0.055, green: 0.065, blue: 0.082)
    static let bgPanel = Color(red: 0.090, green: 0.106, blue: 0.133)
    static let bgCard = Color(red: 0.118, green: 0.137, blue: 0.173)
    static let bgInput = Color(red: 0.067, green: 0.078, blue: 0.098)
    static let borderSubtle = Color.white.opacity(0.09)
    static let borderHighlight = Color.white.opacity(0.16)

    static let amber = Color(red: 0.980, green: 0.620, blue: 0.160)
    static let amberDark = Color(red: 0.850, green: 0.440, blue: 0.080)
    static let cyan = Color(red: 0.140, green: 0.780, blue: 0.950)
    static let cyanDark = Color(red: 0.070, green: 0.560, blue: 0.760)
    static let green = Color(red: 0.220, green: 0.860, blue: 0.520)
    static let redAccent = Color(red: 0.950, green: 0.280, blue: 0.280)

    static let amberGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.73, blue: 0.28), amberDark],
        startPoint: .top,
        endPoint: .bottom
    )

    static let cyanGradient = LinearGradient(
        colors: [Color(red: 0.30, green: 0.88, blue: 1.0), cyanDark],
        startPoint: .top,
        endPoint: .bottom
    )

    static let titleAmberGradient = LinearGradient(
        colors: [Color(red: 1.0, green: 0.76, blue: 0.30), Color(red: 0.96, green: 0.49, blue: 0.10)],
        startPoint: .top,
        endPoint: .bottom
    )
}

enum StartupWorkspaceTab: String, CaseIterable, Identifiable {
    case newProject = "New Project"
    case openProject = "Open Project"
    case templates = "Templates"
    case recentProjects = "Recent Projects"
    var id: String { rawValue }
}

struct StartupSoundPack: Identifiable {
    let id = UUID()
    let assetName: String?
    let title: String
    let subtitle: String
    let tagline: String
    let primaryColor: Color
    let secondaryColor: Color
    let waveformColors: [Color]
}

struct StartupTutorialItem: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let accent: Color
}

struct StartupTipItem: Identifiable {
    let id = UUID()
    let icon: String
    let text: String
}
