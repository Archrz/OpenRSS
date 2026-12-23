import XCTest

@testable import Watchpost

func tempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
    try FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: true)
    return dir
}

func empty(_ title: String = "T") -> FetchResult {
    FetchResult(title: title, articles: [])
}
