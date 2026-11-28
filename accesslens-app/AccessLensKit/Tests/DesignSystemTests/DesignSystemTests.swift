import Domain
import Testing
@testable import DesignSystem

@Suite("Colour tokens (04 §6–7)")
struct ColorTokenTests {
    @Test("Primary text contrast matches the documented 17.22:1 (docs/ui-redesign/03 §2)")
    func inkOnCanvas() {
        let ratio = RGBHex.contrastRatio(ColorToken.ink.light, ColorToken.canvas.light)
        #expect(abs(ratio - 17.22) < 0.01)
    }

    static let backgrounds: [ColorToken] = [.canvas, .surface, .subtle]

    @Test("Text tokens are ≥ 4.5:1 on canvas, surface and subtle in both appearances and in Increase Contrast", arguments: [
        ColorToken.ink, .statusMeets, .statusGaps, .statusCannotConfirm, .statusConflicting, .statusBarrier, .statusNoData, .inkSecondary,
    ])
    func statusContrast(_ token: ColorToken) {
        for background in Self.backgrounds {
            #expect(RGBHex.contrastRatio(token.light, background.light) >= 4.5, "\(token) on \(background) light")
            #expect(RGBHex.contrastRatio(token.dark, background.dark) >= 4.5, "\(token) on \(background) dark")
            #expect(RGBHex.contrastRatio(token.highContrastLight, background.highContrastLight) >= 4.5, "\(token) on \(background) HC light")
            #expect(RGBHex.contrastRatio(token.highContrastDark, background.highContrastDark) >= 4.5, "\(token) on \(background) HC dark")
        }
    }

    @Test("Control borders are ≥ 3:1 on every background")
    func borders() {
        for background in Self.backgrounds {
            #expect(RGBHex.contrastRatio(ColorToken.border.light, background.light) >= 3)
            #expect(RGBHex.contrastRatio(ColorToken.border.dark, background.dark) >= 3)
        }
    }

    @Test("Primary button label on brand fill is ≥ 4.5:1 in both appearances")
    func primaryButton() {
        #expect(RGBHex.contrastRatio(ColorToken.onBrand.light, ColorToken.brand.light) >= 4.5)
        #expect(RGBHex.contrastRatio(ColorToken.onBrand.dark, ColorToken.brand.dark) >= 4.5)
    }

    @Test("White map-pin glyphs on status fills are ≥ 4.5:1 (pins always use light values)", arguments: [
        ColorToken.statusMeets, .statusGaps, .statusCannotConfirm, .statusBarrier, .ink,
    ])
    func pinGlyphs(_ token: ColorToken) {
        #expect(RGBHex.contrastRatio(RGBHex(0xFFFFFF), token.light) >= 4.5)
    }

    @Test("Ink on the lime accent is ≥ 4.5:1 (selected tiles, accent fills)")
    func inkOnLime() {
        #expect(RGBHex.contrastRatio(ColorToken.ink.light, ColorToken.accent.light) >= 4.5)
    }
}

@Suite("Status style")
struct StatusStyleTests {
    @Test("Every status has a glyph and a text label", arguments: [
        SuitabilityStatus.meetsMustHaves, .meetsMustHavesWithGaps, .cannotConfirm, .barrier, .noMustHavesSet, .noData, .unknown("NEW"),
    ])
    func glyphAndText(_ status: SuitabilityStatus) {
        let style = StatusStyle(status: status)
        #expect(!style.label.isEmpty)
        #expect(!style.systemImage.isEmpty)
    }

    @Test("Statuses are distinguishable without colour")
    func distinctGlyphs() {
        let statuses: [SuitabilityStatus] = [.meetsMustHaves, .meetsMustHavesWithGaps, .cannotConfirm, .barrier, .noMustHavesSet, .noData]
        let styles = statuses.map(StatusStyle.init)
        #expect(Set(styles.map(\.label)).count == statuses.count)
        #expect(Set(styles.map { "\($0.systemImage)|\($0.showsGapDot)" }).count == statuses.count)
    }
}
