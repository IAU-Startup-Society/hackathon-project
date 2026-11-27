import Domain
import Testing
@testable import DesignSystem

@Suite("Colour tokens (04 §6–7)")
struct ColorTokenTests {
    @Test("Primary text contrast matches the documented 16.40:1")
    func inkOnCanvas() {
        let ratio = RGBHex.contrastRatio(ColorToken.ink.light, ColorToken.canvas.light)
        #expect(abs(ratio - 16.40) < 0.01)
    }

    @Test("Status text is ≥ 4.5:1 on canvas in both appearances", arguments: [
        ColorToken.statusMeets, .statusGaps, .statusCannotConfirm, .statusConflicting, .statusBarrier, .statusNoData, .inkSecondary,
    ])
    func statusContrast(_ token: ColorToken) {
        #expect(RGBHex.contrastRatio(token.light, ColorToken.canvas.light) >= 4.5)
        #expect(RGBHex.contrastRatio(token.dark, ColorToken.canvas.dark) >= 4.5)
    }

    @Test("Essential borders are ≥ 3:1")
    func borders() {
        #expect(RGBHex.contrastRatio(ColorToken.border.light, ColorToken.canvas.light) >= 3)
        #expect(RGBHex.contrastRatio(ColorToken.border.dark, ColorToken.canvas.dark) >= 3)
    }

    @Test("Fixture label text on lime is ≥ 4.5:1")
    func fixtureLabel() {
        #expect(RGBHex.contrastRatio(ColorToken.brand.light, ColorToken.accent.light) >= 4.5)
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
