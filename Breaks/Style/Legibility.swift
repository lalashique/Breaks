//
//  Legibility.swift
//  Breaks
//
//  WCAG contrast, used to keep user-picked and theme colours readable.
//

import SwiftUI
import AppKit

extension Color {
    private var srgb: (r: Double, g: Double, b: Double) {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
    }

    var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let c = srgb
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    func contrast(with other: Color) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The same hue, darkened only as far as needed against a light background.
    func darkened(toContrast target: Double, against background: Color = .white) -> Color {
        guard contrast(with: background) < target else { return self }
        let c = srgb
        var scale = 1.0
        while scale > 0 {
            scale -= 0.04
            let k = max(0, scale)
            let candidate = Color(red: c.r * k, green: c.g * k, blue: c.b * k)
            if candidate.contrast(with: background) >= target { return candidate }
        }
        return .black
    }

    /// For controls that put white text on this colour. Only very light colours change.
    var controlTint: Color {
        contrast(with: .white) < 1.8 ? darkened(toContrast: 3) : self
    }
}
