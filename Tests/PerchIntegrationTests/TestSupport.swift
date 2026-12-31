import Foundation
import XCTest
@testable import Perch

func makeTestDirectory(prefix: String = "perch-integration") throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

func makeTestDocument(_ text: String, in dir: URL, name: String = "Today.md") throws -> URL {
    let url = dir.appendingPathComponent(name)
    try text.write(to: url, atomically: true, encoding: .utf8)
    return url
}

func waitUntil(_ description: String,
               timeout: TimeInterval = 2.0,
               file: StaticString = #filePath,
               line: UInt = #line,
               _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return }
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    XCTFail("Timed out waiting for \(description)", file: file, line: line)
}

/// Deterministic URLProtocol so update-check/download tests never touch the network.
final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (status: Int, headers: [String: String], body: Data))?

    static func reset() { handler = nil }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        do {
            let response = try handler(request)
            guard let url = request.url,
                  let http = HTTPURLResponse(url: url, statusCode: response.status,
                                             httpVersion: nil, headerFields: response.headers) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: response.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

func makeMockSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MockURLProtocol.self]
    return URLSession(configuration: configuration)
}

func makeTestDefaults() -> (name: String, defaults: UserDefaults) {
    let name = "perch.integration.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return (name, defaults)
}
