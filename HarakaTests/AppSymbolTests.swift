import Testing
import UIKit
@testable import Haraka

struct AppSymbolTests {

    /// Every symbol name in `AppSymbol` must exist on the running OS, or the image is blank.
    @Test(arguments: AppSymbol.allCases)
    func symbolExists(_ symbol: AppSymbol) {
        #expect(UIImage(systemName: symbol.rawValue) != nil, "Missing SF Symbol \(symbol.rawValue)")
    }

    /// One symbol per meaning: no two cases may share a symbol name.
    @Test func symbolNamesAreUnique() {
        let names = AppSymbol.allCases.map(\.rawValue)
        #expect(Set(names).count == names.count)
    }
}
