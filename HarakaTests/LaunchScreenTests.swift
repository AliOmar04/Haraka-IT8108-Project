import Testing
import UIKit
@testable import Haraka

/// The launch screen iOS shows while the app starts (`LaunchScreen.storyboard`).
@MainActor
struct LaunchScreenTests {
    @Test func theAppUsesTheBrandedLaunchScreen() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "UILaunchStoryboardName") as? String == "LaunchScreen")
        // A generated, empty launch screen would be used instead of the storyboard.
        #expect(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") == nil)
    }

    @Test func itShowsTheLogoAndTheNameOnTheAppBackground() throws {
        let storyboard = UIStoryboard(name: "LaunchScreen", bundle: .main)
        let view = try #require(storyboard.instantiateInitialViewController()?.view)

        #expect(view.subviews.compactMap { ($0 as? UIImageView)?.image }.count == 1)
        #expect(view.subviews.compactMap { ($0 as? UILabel)?.text } == ["Haraka"])
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            #expect(view.backgroundColor?.resolvedColor(with: traits) == UIColor(resource: .appBackground).resolvedColor(with: traits))
        }
    }
}
