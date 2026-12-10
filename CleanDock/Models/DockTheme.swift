import AppKit
import SwiftUI

enum DockIndicatorStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case dot
    case pill
    case none

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dot: return "Punkt"
        case .pill: return "Strich"
        case .none: return "Aus"
        }
    }
}

enum DockMagnificationStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case subtle
    case strong

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Aus"
        case .subtle: return "Dezent"
        case .strong: return "Stark"
        }
    }

    var primaryScale: CGFloat {
        switch self {
        case .none: return 1.0
        case .subtle: return 1.18
        case .strong: return 1.32
        }
    }

    var neighborScale: CGFloat {
        switch self {
        case .none: return 1.0
        case .subtle: return 1.07
        case .strong: return 1.14
        }
    }

    var primaryLift: CGFloat {
        switch self {
        case .none: return 0
        case .subtle: return -4
        case .strong: return -8
        }
    }

    var neighborLift: CGFloat {
        switch self {
        case .none: return 0
        case .subtle: return -1.5
        case .strong: return -3
        }
    }
}

/// Curated visual themes for CleanDock.
enum DockTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case macosGlass
    case frostedLight
    case obsidian
    case liquidPill
    case nordic
    case neonCyber
    case warmAmber
    case minimalClear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .macosGlass: return "macOS Glas"
        case .frostedLight: return "Frostig Hell"
        case .obsidian: return "Obsidian"
        case .liquidPill: return "Liquid Pill"
        case .nordic: return "Nordic Frost"
        case .neonCyber: return "Neon Cyber"
        case .warmAmber: return "Warm Amber"
        case .minimalClear: return "Minimal Klar"
        }
    }

    var subtitle: String {
        switch self {
        case .macosGlass: return "Klassisches Systemglas"
        case .frostedLight: return "Helles Milchglas"
        case .obsidian: return "Tiefschwarzes Rauchglas"
        case .liquidPill: return "Voll abgerundete Kapsel"
        case .nordic: return "Kühles Schieferblau"
        case .neonCyber: return "Cyan-Magenta-Glow"
        case .warmAmber: return "Warmes Bronze-Glas"
        case .minimalClear: return "Schwebend & transparent"
        }
    }

    var usesVisualEffect: Bool {
        self != .minimalClear
    }

    var visualEffectMaterial: NSVisualEffectView.Material {
        switch self {
        case .macosGlass, .obsidian, .nordic, .neonCyber, .warmAmber:
            return .hudWindow
        case .frostedLight, .liquidPill:
            return .popover
        case .minimalClear:
            return .hudWindow
        }
    }

    var forcedAppearance: NSAppearance.Name? {
        switch self {
        case .macosGlass, .liquidPill, .minimalClear:
            return nil
        case .frostedLight:
            return .vibrantLight
        case .obsidian, .nordic, .neonCyber, .warmAmber:
            return .vibrantDark
        }
    }

    var isCapsule: Bool {
        self == .liquidPill
    }

    var cornerRadius: CGFloat {
        switch self {
        case .liquidPill: return 999
        case .nordic: return 15
        case .obsidian, .neonCyber: return 16
        case .macosGlass, .frostedLight, .warmAmber, .minimalClear: return 18
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .liquidPill: return 18
        case .minimalClear: return 10
        default: return 12
        }
    }

    var backgroundTintGradient: LinearGradient {
        switch self {
        case .macosGlass:
            return LinearGradient(
                colors: [Color.white.opacity(0.08), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
        case .frostedLight:
            return LinearGradient(
                colors: [Color.white.opacity(0.50), Color.white.opacity(0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .obsidian:
            return LinearGradient(
                colors: [Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.72), Color.black.opacity(0.80)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .liquidPill:
            return LinearGradient(
                colors: [Color.white.opacity(0.26), Color.white.opacity(0.06), Color.white.opacity(0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .nordic:
            return LinearGradient(
                colors: [
                    Color(red: 0.18, green: 0.21, blue: 0.28).opacity(0.76),
                    Color(red: 0.14, green: 0.17, blue: 0.23).opacity(0.84)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .neonCyber:
            return LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.06, blue: 0.16).opacity(0.82),
                    Color(red: 0.04, green: 0.07, blue: 0.15).opacity(0.88)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .warmAmber:
            return LinearGradient(
                colors: [
                    Color(red: 0.22, green: 0.15, blue: 0.10).opacity(0.74),
                    Color(red: 0.14, green: 0.09, blue: 0.06).opacity(0.82)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .minimalClear:
            return LinearGradient(
                colors: [Color.white.opacity(0.06), Color.black.opacity(0.08)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var borderGradient: LinearGradient {
        switch self {
        case .macosGlass:
            return LinearGradient(
                colors: [Color.white.opacity(0.32), Color.white.opacity(0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .frostedLight:
            return LinearGradient(
                colors: [Color.white.opacity(0.85), Color.black.opacity(0.10)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .obsidian:
            return LinearGradient(
                colors: [Color.white.opacity(0.22), Color.white.opacity(0.07)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .liquidPill:
            return LinearGradient(
                colors: [Color.white.opacity(0.65), Color.white.opacity(0.15), Color.white.opacity(0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .nordic:
            return LinearGradient(
                colors: [
                    Color(red: 0.53, green: 0.75, blue: 0.82).opacity(0.55),
                    Color(red: 0.53, green: 0.75, blue: 0.82).opacity(0.18)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .neonCyber:
            return LinearGradient(
                colors: [
                    Color(red: 0.00, green: 0.90, blue: 1.00).opacity(0.85),
                    Color(red: 0.88, green: 0.25, blue: 0.95).opacity(0.85)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        case .warmAmber:
            return LinearGradient(
                colors: [
                    Color(red: 0.97, green: 0.75, blue: 0.46).opacity(0.60),
                    Color(red: 0.82, green: 0.49, blue: 0.22).opacity(0.25)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .minimalClear:
            return LinearGradient(
                colors: [Color.white.opacity(0.16), Color.white.opacity(0.06)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var borderLineWidth: CGFloat {
        switch self {
        case .liquidPill, .neonCyber: return 1.25
        case .minimalClear: return 0.5
        default: return 0.85
        }
    }

    var shadowColor: Color {
        switch self {
        case .neonCyber:
            return Color(red: 0.10, green: 0.75, blue: 1.00).opacity(0.32)
        case .obsidian:
            return Color.black.opacity(0.48)
        case .minimalClear:
            return Color.black.opacity(0.12)
        default:
            return Color.black.opacity(0.28)
        }
    }

    var shadowRadius: CGFloat {
        switch self {
        case .neonCyber, .obsidian: return 16
        case .minimalClear: return 8
        default: return 14
        }
    }

    var dividerColor: Color {
        switch self {
        case .frostedLight:
            return Color.black.opacity(0.18)
        case .neonCyber:
            return Color(red: 0.00, green: 0.90, blue: 1.00).opacity(0.40)
        case .nordic:
            return Color(red: 0.53, green: 0.75, blue: 0.82).opacity(0.35)
        case .warmAmber:
            return Color(red: 0.97, green: 0.75, blue: 0.46).opacity(0.35)
        default:
            return Color.white.opacity(0.24)
        }
    }

    func indicatorColor(isActive: Bool) -> Color {
        switch self {
        case .frostedLight:
            return isActive ? Color.black.opacity(0.85) : Color.black.opacity(0.45)
        case .nordic:
            return isActive
                ? Color(red: 0.53, green: 0.85, blue: 0.94)
                : Color(red: 0.53, green: 0.75, blue: 0.82).opacity(0.65)
        case .neonCyber:
            return isActive
                ? Color(red: 0.00, green: 0.95, blue: 1.00)
                : Color(red: 0.88, green: 0.35, blue: 0.96).opacity(0.80)
        case .warmAmber:
            return isActive
                ? Color(red: 1.00, green: 0.80, blue: 0.48)
                : Color(red: 0.95, green: 0.68, blue: 0.38).opacity(0.70)
        default:
            return isActive ? Color.white : Color.white.opacity(0.70)
        }
    }

    var indicatorGlowColor: Color {
        switch self {
        case .neonCyber:
            return Color(red: 0.00, green: 0.95, blue: 1.00).opacity(0.9)
        case .nordic:
            return Color(red: 0.53, green: 0.85, blue: 0.94).opacity(0.7)
        case .warmAmber:
            return Color(red: 1.00, green: 0.80, blue: 0.48).opacity(0.75)
        case .frostedLight:
            return .clear
        default:
            return Color.white.opacity(0.75)
        }
    }

    /// Preview colors used in the Settings Theme Gallery cards.
    var previewFillColors: [Color] {
        switch self {
        case .macosGlass:
            return [Color(red: 0.34, green: 0.38, blue: 0.46), Color(red: 0.24, green: 0.27, blue: 0.34)]
        case .frostedLight:
            return [Color(red: 0.93, green: 0.94, blue: 0.97), Color(red: 0.83, green: 0.85, blue: 0.90)]
        case .obsidian:
            return [Color(red: 0.11, green: 0.12, blue: 0.15), Color(red: 0.05, green: 0.05, blue: 0.07)]
        case .liquidPill:
            return [Color(red: 0.48, green: 0.58, blue: 0.72), Color(red: 0.30, green: 0.38, blue: 0.52)]
        case .nordic:
            return [Color(red: 0.20, green: 0.24, blue: 0.32), Color(red: 0.15, green: 0.18, blue: 0.25)]
        case .neonCyber:
            return [Color(red: 0.11, green: 0.08, blue: 0.22), Color(red: 0.06, green: 0.10, blue: 0.22)]
        case .warmAmber:
            return [Color(red: 0.27, green: 0.18, blue: 0.12), Color(red: 0.18, green: 0.11, blue: 0.07)]
        case .minimalClear:
            return [Color.gray.opacity(0.18), Color.gray.opacity(0.10)]
        }
    }
}
