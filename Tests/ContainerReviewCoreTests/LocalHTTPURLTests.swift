import Testing
@testable import ContainerReviewCore

@Test func httpLinksPreserveExplicitAddressesAndValidatePorts() {
    #expect(LocalHTTPURL.make(host: "::1", port: 5173)?.absoluteString == "http://[::1]:5173")
    #expect(LocalHTTPURL.make(host: "::", port: 80)?.absoluteString == "http://localhost:80")
    #expect(LocalHTTPURL.make(host: "127.0.0.2", port: 80)?.absoluteString == "http://127.0.0.2:80")
    #expect(LocalHTTPURL.make(host: "localhost", port: 0) == nil)
    #expect(LocalHTTPURL.make(host: "localhost", port: 65536) == nil)
}
