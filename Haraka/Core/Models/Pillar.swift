import SwiftUI

/// The four Wellness Score pillars. Each pillar keeps the same colour and icon everywhere
/// (rings, icons, bars, tiles): Move = Ignite, Eat = Mint, Rest = Indigo, Mind = Lagoon.
enum Pillar: String, CaseIterable, Identifiable, Sendable {
    case move
    case eat
    case rest
    case mind

    var id: Self { self }

    /// Localised display name.
    var title: LocalizedStringResource {
        switch self {
        case .move: "Move"
        case .eat: "Eat"
        case .rest: "Rest"
        case .mind: "Mind"
        }
    }

    /// SF Symbol name. Provisional — VERIFY against Figma.
    var icon: String {
        switch self {
        case .move: "flame"
        case .eat: "fork.knife"
        case .rest: "moon"
        case .mind: "heart"
        }
    }

    /// Light background for cards, banners and icon circles.
    var tint: Color {
        switch self {
        case .move: .igniteTint
        case .eat: .mintTint
        case .rest: .indigoTint
        case .mind: .lagoonTint
        }
    }

    /// Filled elements: icons, progress bars, rings.
    var strong: Color {
        switch self {
        case .move: .igniteStrong
        case .eat: .mintStrong
        case .rest: .indigoStrong
        case .mind: .lagoonStrong
        }
    }
}
