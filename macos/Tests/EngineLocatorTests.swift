import XCTest
@testable import SecurityAnalysisAgents

final class EngineLocatorTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("SecurityAnalysisAgentsTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot { try? FileManager.default.removeItem(at: tempRoot) }
    }

    private func makeCheckout() throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: tempRoot.appendingPathComponent("securityanalysisagents"), withIntermediateDirectories: true)
        try fm.createDirectory(at: tempRoot.appendingPathComponent(".venv/bin"), withIntermediateDirectories: true)
        try "".write(to: tempRoot.appendingPathComponent("pyproject.toml"), atomically: true, encoding: .utf8)
        try "".write(
            to: tempRoot.appendingPathComponent("securityanalysisagents/macos_bridge.py"),
            atomically: true,
            encoding: .utf8
        )
        let python = tempRoot.appendingPathComponent(".venv/bin/python")
        try "#!/bin/sh\n".write(to: python, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)
        return tempRoot
    }

    func testFindsCheckoutByWalkingUpFromBundle() throws {
        let root = try makeCheckout()
        let bundle = root
            .appendingPathComponent("macos/build/Build/Products/Debug/SecurityAnalysisAgents.app", isDirectory: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        let found = EngineLocator.locate(
            savedPath: nil,
            environment: [:],
            bundleURL: bundle,
            currentDirectory: URL(fileURLWithPath: "/")
        )
        XCTAssertEqual(found?.standardizedFileURL.path, root.standardizedFileURL.path)
        XCTAssertNotNil(EngineLocator.pythonURL(in: root))
        XCTAssertTrue(EngineLocator.isEngineRoot(root))
    }

    func testEnvironmentOverrideAndSavedPathAreCandidates() throws {
        let root = try makeCheckout()
        let other = tempRoot.appendingPathComponent("elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let foundBySaved = EngineLocator.locate(
            savedPath: root.path,
            environment: [:],
            bundleURL: other,
            currentDirectory: other
        )
        XCTAssertEqual(foundBySaved?.standardizedFileURL.path, root.standardizedFileURL.path)
        let foundByEnv = EngineLocator.locate(
            savedPath: nil,
            environment: [EngineLocator.environmentOverride: root.path],
            bundleURL: other,
            currentDirectory: other
        )
        XCTAssertEqual(foundByEnv?.standardizedFileURL.path, root.standardizedFileURL.path)
    }

    func testResourceHintFindsCheckoutAfterAppIsMoved() throws {
        let root = try makeCheckout()
        let resourceDir = tempRoot.appendingPathComponent("InstalledAppResources", isDirectory: true)
        try FileManager.default.createDirectory(at: resourceDir, withIntermediateDirectories: true)
        try (root.path + "\n").write(
            to: resourceDir.appendingPathComponent("engine-root.txt"),
            atomically: true,
            encoding: .utf8
        )
        let other = tempRoot.appendingPathComponent("Applications/SecurityAnalysisAgents.app", isDirectory: true)
        let found = EngineLocator.locate(
            savedPath: nil,
            environment: [:],
            bundleURL: other,
            currentDirectory: URL(fileURLWithPath: "/"),
            resourceURL: resourceDir
        )
        XCTAssertEqual(found?.standardizedFileURL.path, root.standardizedFileURL.path)
    }

    func testNonCheckoutDirectoryIsRejected() throws {
        XCTAssertFalse(EngineLocator.isEngineRoot(tempRoot))
        XCTAssertNil(
            EngineLocator.locate(
                savedPath: tempRoot.path,
                environment: [:],
                bundleURL: tempRoot,
                currentDirectory: tempRoot
            )
        )
    }
}

final class KeychainStoreTests: XCTestCase {
    func testSaveReadDeleteRoundTrip() {
        let account = "TEST_KEY_\(UUID().uuidString)"
        defer { KeychainStore.delete(account: account) }
        XCTAssertEqual(KeychainStore.saveResult("test-secret-value", account: account), errSecSuccess)
        XCTAssertEqual(KeychainStore.read(account: account), "test-secret-value")
        KeychainStore.delete(account: account)
        XCTAssertNil(KeychainStore.read(account: account))
        XCTAssertTrue(KeychainStore.save("   ", account: account))
        XCTAssertNil(KeychainStore.read(account: account))
    }
}

final class ProtectedFolderTests: XCTestCase {
    func testDocumentsDesktopAndDownloadsAreRecognized() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        XCTAssertEqual(
            Platform.protectedFolderName(for: home.appendingPathComponent("Documents/git/project")),
            "Documents"
        )
        XCTAssertEqual(
            Platform.protectedFolderName(for: home.appendingPathComponent("Desktop/project")),
            "Desktop"
        )
        XCTAssertEqual(
            Platform.protectedFolderName(for: home.appendingPathComponent("Downloads/project")),
            "Downloads"
        )
        XCTAssertNil(Platform.protectedFolderName(for: home.appendingPathComponent("Developer/project")))
        XCTAssertNil(Platform.protectedFolderName(for: home.appendingPathComponent("Documents-archive/project")))
    }
}
