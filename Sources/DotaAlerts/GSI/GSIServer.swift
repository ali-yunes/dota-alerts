import Foundation
import Network

/// A tiny loopback HTTP server that accepts Dota 2 GSI POSTs.
///
/// Dota's integration sends a single JSON body per tick; we parse it, hand the
/// resulting `GameState` off via `onUpdate`, and reply with a minimal 200 OK.
/// Everything runs on a private serial queue.
///
/// `@unchecked Sendable` is used here because the only mutable state
/// (`listener`) is set once during `start()` and only re-touched on the
/// dedicated `queue`. Migrating to an `actor` would force the AppKit-side
/// `start()`/`stop()` callers to `await`, which complicates a tiny class.
/// The synchronization invariant is documented; cross-thread access patterns
/// are limited to the listener's own callbacks, which Apple's Network
/// framework guarantees thread-safe.
final class GSIServer: @unchecked Sendable {
    enum ServerError: Error, LocalizedError {
        case invalidPort(Int)

        var errorDescription: String? {
            switch self {
            case .invalidPort(let p): return "Invalid port: \(p)"
            }
        }
    }

    private let port: Int
    private let onUpdate: @Sendable (GameState) -> Void
    private let queue = DispatchQueue(label: "com.dotaalerts.gsi")
    private var listener: NWListener?

    init(port: Int, onUpdate: @escaping @Sendable (GameState) -> Void) {
        self.port = port
        self.onUpdate = onUpdate
    }

    func start() throws {
        guard
            let portValue = UInt16(exactly: port),
            let nwPort = NWEndpoint.Port(rawValue: portValue)
        else {
            throw ServerError.invalidPort(port)
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        // Accept only local (loopback) connections — Dota POSTs to 127.0.0.1.
        params.acceptLocalOnly = true

        let listener = try NWListener(using: params, on: nwPort)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                Log.gsi.info("Listening on port \(self.port, privacy: .public)")
            case .failed(let err):
                Log.gsi.error("Listener failed: \(String(describing: err), privacy: .public)")
            case .cancelled:
                Log.gsi.info("Listener cancelled")
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        readLoop(connection, accumulated: Data())
    }

    private func readLoop(_ connection: NWConnection, accumulated: Data) {
        connection.receive(
            minimumIncompleteLength: 1,
            maximumLength: 64 * 1024
        ) { [weak self] chunk, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }

            var buffer = accumulated
            if let chunk { buffer.append(chunk) }

            if let request = HTTPRequest.parse(buffer) {
                self.handle(request: request)
                let response = "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(
                    content: response.data(using: .utf8),
                    completion: .contentProcessed { _ in connection.cancel() }
                )
                return
            }

            if let error {
                Log.gsi.error("Connection receive error: \(String(describing: error), privacy: .public)")
                connection.cancel()
                return
            }
            if isComplete {
                connection.cancel()
                return
            }

            self.readLoop(connection, accumulated: buffer)
        }
    }

    private func handle(request: HTTPRequest) {
        guard request.method == "POST", let body = request.body else {
            Log.gsi.debug("Ignoring non-POST request: \(request.method, privacy: .public) \(request.path, privacy: .public)")
            return
        }
        let json: [String: Any]
        do {
            guard let parsed = try JSONSerialization.jsonObject(with: body) as? [String: Any] else {
                Log.gsi.error("GSI body did not decode to a JSON dict (\(body.count) bytes)")
                return
            }
            json = parsed
        } catch {
            Log.gsi.error("GSI JSON parse failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let state = GameState.parse(from: json) else {
            Log.gsi.error("GSI payload missing required map fields")
            return
        }
        onUpdate(state)
    }
}

/// Very small HTTP/1.1 request parser. Handles just enough of what GSI sends
/// and tolerates chunked reads via `parse` being called until non-nil.
struct HTTPRequest {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data?

    static func parse(_ data: Data) -> HTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let range = data.range(of: separator) else { return nil }

        let headerBytes = data.subdata(in: 0..<range.lowerBound)
        guard let headerStr = String(data: headerBytes, encoding: .utf8) else { return nil }

        let lines = headerStr.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        let method = String(parts[0])
        let path = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let idx = line.firstIndex(of: ":") else { continue }
            let key = line[..<idx].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let bodyStart = range.upperBound
        var body = data.subdata(in: bodyStart..<data.count)
        if let lenStr = headers["content-length"], let declared = Int(lenStr) {
            if body.count < declared { return nil } // wait for the rest
            body = body.prefix(declared)
        }

        return HTTPRequest(
            method: method,
            path: path,
            headers: headers,
            body: body.isEmpty ? nil : body
        )
    }
}
