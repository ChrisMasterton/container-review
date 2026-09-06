import Foundation

public enum LocalHTTPURL {
    public static func make(host: String, port: Int) -> URL? {
        guard (1...65535).contains(port) else { return nil }
        let address = ["", "*", "0.0.0.0", "::"].contains(host) ? "localhost" : host
        let hostName = address.contains(":") ? "[\(address)]" : address
        return URL(string: "http://\(hostName):\(port)")
    }
}
