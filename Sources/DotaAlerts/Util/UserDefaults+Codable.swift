import Foundation

/// Typed UserDefaults helpers that read and write `Codable` values as JSON
/// blobs. Lets `Preferences` persist enum cases like `OverlayMonitor` without
/// hand-rolling sentinel-string serialization.
extension UserDefaults {
    /// Decode a JSON-encoded Codable value at `key`, falling back to
    /// `defaultValue` if absent or malformed.
    func codable<T: Decodable>(_ type: T.Type, forKey key: String, default defaultValue: T) -> T {
        guard let data = data(forKey: key) else { return defaultValue }
        return (try? JSONDecoder().decode(T.self, from: data)) ?? defaultValue
    }

    /// Encode a Codable value as JSON and store at `key`. No-op on encoder error.
    func setCodable<T: Encodable>(_ value: T, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        set(data, forKey: key)
    }
}
