import Testing
@testable import StudioKit

@Suite("StudioKit design tokens")
struct StudioKitTests {
    @Test func spacingScaleIsAscending() {
        #expect(StudioSpacing.xs < StudioSpacing.sm)
        #expect(StudioSpacing.sm < StudioSpacing.md)
        #expect(StudioSpacing.md < StudioSpacing.lg)
        #expect(StudioSpacing.lg < StudioSpacing.xl)
    }

    @Test func previewConfigHasContent() {
        #expect(!AppConfig.preview.onboardingPages.isEmpty)
        #expect(!AppConfig.preview.paywallBenefits.isEmpty)
    }
}
