import XCTest
@testable import BlackBambuCore

/// A copy of the app built by someone else must never open the data of the app sold on the website.
final class IdentityTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL
    private func text(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    func testTheKeychainFollowsTheIdentifier() {
        XCTAssertEqual(AppIdentity.keychainService(for: "local.black-bambu"), "local.black-bambu.code-acces")
        // The app sold on the website finds the access codes of its first version again.
        XCTAssertEqual(AppIdentity.keychainService(for: "sygen.bobine.mac"), "sygen.bobine.mac.code-acces")
        XCTAssertEqual(AppIdentity.keychainService, AppIdentity.identifier + ".code-acces")
    }

    /// The official identifier is written nowhere: neither in the code, nor in the project, nor in the default settings.
    func testTheOfficialIdentifierIsNowhere() throws {
        var files = ["project.yml", "Config/Base.xcconfig", "Config/Local.example.xcconfig"]
        for folder in ["App", "Distribution", "Captures", "BlackBambuCore/Sources"] {
            let found = FileManager.default.enumerator(atPath: root.appendingPathComponent(folder).path)?.compactMap { $0 as? String } ?? []
            files += found.filter { ["swift", "plist", "entitlements", "xcstrings"].contains(($0 as NSString).pathExtension) }.map { folder + "/" + $0 }
        }
        XCTAssertGreaterThan(files.count, 80, "the folders moved: this test no longer reads anything")
        for file in files { XCTAssertFalse(try text(file).contains("sygen."), file) }
    }

    /// Without Config/Local.xcconfig: no Apple team, no address and no key, neither for the updates nor for the licence.
    /// The app then asks for no licence key, and makes no request to any website.
    func testTheDefaultSettingsBelongToNobody() throws {
        for file in ["Config/Base.xcconfig", "Config/Local.example.xcconfig"] {
            let lines = try text(file).components(separatedBy: "\n")
            for name in ["DEVELOPMENT_TEAM", "UPDATE_FEED_URL", "UPDATE_PUBLIC_KEY", "LICENSE_URL", "LICENSE_PUBLIC_KEY"] { XCTAssertTrue(lines.contains(name + " ="), "\(name) in \(file)") }
            for name in ["CODE_SIGN_IDENTITY", "DISTRIBUTION_SIGN_IDENTITY"] { XCTAssertTrue(lines.contains(name + " = -"), "\(name) in \(file)") }
        }
        XCTAssertTrue(try text(".gitignore").contains("Config/Local.xcconfig\n"))
    }

    /// The app everyone builds does not even have the names of these settings. The one for other Macs takes them from Config/, where they are empty.
    func testOnlyTheDistributedAppMayAskForALicence() throws {
        func settings(_ path: String) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: root.appendingPathComponent(path)), format: nil) as? [String: Any])
        }
        XCTAssertEqual(try settings("App/Info.plist").keys.filter { $0.hasPrefix("License") || $0.hasPrefix("SU") }, [])
        let distributed = try settings("Distribution/Info.plist")
        XCTAssertEqual(distributed["LicenseURL"] as? String, "$(LICENSE_URL)")
        XCTAssertEqual(distributed["LicensePublicKey"] as? String, "$(LICENSE_PUBLIC_KEY)")
    }

    func testDebugBuildsStayApart() throws {
        let project = try text("project.yml")
        XCTAssertTrue(project.contains("Debug: { PRODUCT_BUNDLE_IDENTIFIER: $(APP_IDENTIFIER).debug }"))
        XCTAssertTrue(project.contains("Release: { PRODUCT_BUNDLE_IDENTIFIER: $(APP_IDENTIFIER),"))
        XCTAssertTrue(try text("Config/Base.xcconfig").contains("APP_IDENTIFIER = local.black-bambu\n"))
    }

    /// The installer of the updates talks to the app under names made from the same identifier.
    func testUpdatesFollowTheIdentifier() throws {
        let names = try text("Distribution/BlackBambu.entitlements").components(separatedBy: "-exception.mach-lookup.global-name</key>").last ?? ""
        XCTAssertTrue(names.contains("$(PRODUCT_BUNDLE_IDENTIFIER)-spks") && names.contains("$(PRODUCT_BUNDLE_IDENTIFIER)-spki"))
    }
}
