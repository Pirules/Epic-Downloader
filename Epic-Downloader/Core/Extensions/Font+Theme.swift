import SwiftUI

extension Font {
    static let theme = ThemeFonts()
}

struct ThemeFonts {
    func largeTitle() -> Font {
        .system(.largeTitle, design: .serif).weight(.bold)
    }

    func title() -> Font {
        .system(.title, design: .serif).weight(.semibold)
    }

    func title2() -> Font {
        .system(.title2, design: .serif).weight(.semibold)
    }

    func title3() -> Font {
        .system(.title3, design: .serif).weight(.medium)
    }

    func headline() -> Font {
        .system(.headline, design: .serif)
    }

    func body() -> Font {
        .system(.body, design: .default)
    }

    func caption() -> Font {
        .system(.caption, design: .default)
    }

    func callout() -> Font {
        .system(.callout, design: .default)
    }
}
