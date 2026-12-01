import SwiftUI

struct OrcaTheme {
    let colorScheme: ColorScheme

    private var isDark: Bool { colorScheme == .dark }

    var popoverBackground: Color {
        isDark
            ? Color(red: 0.078, green: 0.078, blue: 0.086) // #141416
            : Color(red: 0.980, green: 0.980, blue: 0.980) // #FAFAFA
    }

    var cardBackground: Color {
        isDark
            ? Color(red: 0.110, green: 0.110, blue: 0.122) // #1C1C1F
            : Color.white                                   // #FFFFFF
    }

    var elevatedBackground: Color {
        isDark
            ? Color(red: 0.145, green: 0.145, blue: 0.161) // #252529
            : Color(red: 0.949, green: 0.949, blue: 0.957) // #F2F2F4
    }

    var border: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.09)
    }

    var subtleBorder: Color {
        isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.06)
    }

    var textPrimary: Color {
        isDark
            ? Color(red: 0.957, green: 0.957, blue: 0.961) // #F4F4F5
            : Color(red: 0.094, green: 0.094, blue: 0.106) // #18181B
    }

    var textSecondary: Color {
        isDark
            ? Color(red: 0.631, green: 0.631, blue: 0.667) // #A1A1AA
            : Color(red: 0.322, green: 0.322, blue: 0.357) // #52525B
    }

    var textMuted: Color {
        isDark
            ? Color(red: 0.467, green: 0.467, blue: 0.506) // #777781
            : Color(red: 0.443, green: 0.443, blue: 0.478) // #71717A
    }

    var track: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)
    }

    var accent: Color {
        Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6
    }

    var healthy: Color {
        isDark
            ? Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
            : Color(red: 0.063, green: 0.725, blue: 0.506) // #10B981
    }

    var warning: Color {
        isDark
            ? Color(red: 0.984, green: 0.749, blue: 0.141) // #FBBF24
            : Color(red: 0.851, green: 0.467, blue: 0.024) // #D97706
    }

    var danger: Color {
        isDark
            ? Color(red: 0.973, green: 0.443, blue: 0.443) // #F87171
            : Color(red: 0.863, green: 0.149, blue: 0.149) // #DC2626
    }

    func quotaBarColor(for percent: Int) -> Color {
        if percent > 50 {
            return healthy
        } else if percent > 20 {
            return warning
        } else {
            return danger
        }
    }
}
