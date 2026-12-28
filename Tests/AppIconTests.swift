import XCTest

final class AppIconTests: XCTestCase {
    func testNamesMatchTheAssetCatalog() {
        XCTAssertEqual(AppIconChoice.allCases.map { $0.alternateName },
                       [nil, "AppIcon-Red", "AppIcon-Green", "AppIcon-Blue", "AppIcon-Purple", "AppIcon-White"])
        XCTAssertEqual(AppIconChoice.yellow.previewName, "IconPreview-Yellow")
    }

    func testTheSystemsNameLeadsBackToTheChoice() {
        for choice in AppIconChoice.allCases {
            XCTAssertEqual(AppIconChoice(alternateName: choice.alternateName), choice)
        }
        XCTAssertNil(AppIconChoice(alternateName: "AppIcon-Plaid"))
    }
}
