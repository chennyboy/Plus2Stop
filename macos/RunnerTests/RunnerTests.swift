import XCTest

final class RunnerTests: XCTestCase {
  func testBundledWorker() throws {
    let runner = try XCTUnwrap(Bundle.main.executableURL)
    let worker = runner.deletingLastPathComponent().appendingPathComponent("plus2stop_engine")
    XCTAssertTrue(FileManager.default.isExecutableFile(atPath: worker.path))

    let process = Process()
    process.executableURL = worker
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    try process.run()
    let data = try JSONSerialization.data(withJSONObject: ["op": "identify", "path": runner.path])
    input.fileHandleForWriting.write(data + Data([10]))
    input.fileHandleForWriting.closeFile()
    let response = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    XCTAssertEqual(process.terminationStatus, 0)
    let header = try JSONSerialization.jsonObject(with: response) as? [String: String]
    XCTAssertEqual(header?["sha256"]?.count, 64)
  }
}
