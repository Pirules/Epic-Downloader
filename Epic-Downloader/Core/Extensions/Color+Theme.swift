import SwiftUI

extension Color {
    static let theme = ThemeColors()
}

struct ThemeColors {
    let background = Color("Background")
    let primaryText = Color("PrimaryText")
    let accent = Color("Accent")
    let secondary = Color("SecondaryText")
    let cardBackground = Color("CardBackground")

    let backgroundLight = Color(red: 250/255, green: 248/255, blue: 245/255)
    let backgroundDark = Color(red: 26/255, green: 26/255, blue: 26/255)
    let accentBronze = Color(red: 139/255, green: 115/255, blue: 85/255)
    let secondarySand = Color(red: 196/255, green: 184/255, blue: 168/255)
}
