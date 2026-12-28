import XCTest

final class AppIconTests: XCTestCase {
    func testNamesMatchTheAssetCatalog() {
        XCTAssertEqual(AppIconDesign.allCases.map { $0.name }, ["Studio", "Fabric", "Denim", "Olive"])
        XCTAssertEqual(AppIconChoice.choices(in: .studio).map { $0.alternateName },
                       [nil, "AppIcon-Studio-Red", "AppIcon-Studio-Green", "AppIcon-Studio-Blue", "AppIcon-Studio-Purple", "AppIcon-Studio-White"])
        XCTAssertEqual(AppIconChoice(design: .denim, color: .yellow).alternateName, "AppIcon-Denim-Yellow")
        XCTAssertEqual(AppIconChoice.main.previewName, "IconPreview-Studio-Yellow")
    }

    func testEveryIconHasItsOwnName() {
        XCTAssertEqual(AppIconChoice.all.count, 24)
        XCTAssertEqual(Set(AppIconChoice.all.map { $0.alternateName }).count, 24)
        XCTAssertEqual(Set(AppIconChoice.all.map { $0.previewName }).count, 24)
        XCTAssertEqual(AppIconChoice.all.filter { $0.alternateName == nil }, [.main])
    }

    func testTheSystemsNameLeadsBackToTheChoice() {
        for choice in AppIconChoice.all {
            XCTAssertEqual(AppIconChoice(alternateName: choice.alternateName), choice)
        }
        for name in ["", "AppIcon", "AppIcon-Red", "AppIcon-Studio-Yellow", "AppIcon-Denim-Plaid"] {
            XCTAssertNil(AppIconChoice(alternateName: name), name)
        }
    }
}
