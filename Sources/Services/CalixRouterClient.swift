import Foundation

enum RouterError: LocalizedError, Sendable {
    case invalidURL
    case authenticationFailed
    case serverError(String)
    case decodingFailed(String)
    case httpError(Int)
    case unsupportedFeature(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid router address."
        case .authenticationFailed:
            return "Login failed. Check your username, password, and Wi-Fi connection."
        case .serverError(let msg):
            return CalixErrorDecoder.decode(msg)
        case .decodingFailed(let msg):
            return "Unexpected router response: \(msg)"
        case .httpError(let code):
            return "Gateway returned HTTP \(code)."
        case .unsupportedFeature(let feature):
            return "\(feature) is not supported on this gateway firmware or account."
        }
    }
}

/// Lossless JSON value wrapper for heterogeneous CGI responses (`cgi_parameter_value.cmd`,
/// `ledSuppress.cmd`, `getALGStatus.cmd`) where Calix mixes strings, ints, bools, or nulls.
enum FlexibleJSONValue: Decodable, Sendable, Hashable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else {
            self = .null
        }
    }

    var stringValue: String {
        switch self {
        case .string(let s): return s
        case .int(let i): return String(i)
        case .double(let d): return String(d)
        case .bool(let b): return b ? "1" : "0"
        case .null: return ""
        }
    }

    var intValue: Int? {
        switch self {
        case .int(let i): return i
        case .double(let d): return Int(d)
        case .bool(let b): return b ? 1 : 0
        case .string(let s): return Int(s.trimmingCharacters(in: .whitespacesAndNewlines))
        case .null: return nil
        }
    }

    var boolValue: Bool {
        switch self {
        case .bool(let b): return b
        case .int(let i): return i != 0
        case .double(let d): return d != 0
        case .string(let s):
            let lowered = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return lowered == "1" || lowered == "true" || lowered == "yes"
        case .null: return false
        }
    }
}

actor CalixRouterClient {
    private var baseURL: URL
    private var username: String = ""
    private var password: String = ""
    private let session: URLSession

    /// Matches AngularJS `$httpParamSerializerJQLike` / `encodeUriQuery` unencoded character set
    /// while properly percent-encoding `+`, `&`, `=`, `%`, `#`, `|`, and spaces.
    private static let formAllowedCharacters: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-_.!~*'():,$;@")
        return set
    }()

    init(host: String = "192.168.1.1") {
        let normalized = host.hasPrefix("http") ? host : "http://\(host)"
        self.baseURL = URL(string: normalized) ?? URL(string: "http://192.168.1.1")!

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    var currentHost: String {
        baseURL.host ?? baseURL.absoluteString
    }

    var currentBaseURL: URL {
        baseURL
    }

    func configure(host: String, username: String, password: String) throws {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RouterError.invalidURL }
        let normalized = trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")
            ? trimmed
            : "http://\(trimmed)"
        guard let url = URL(string: normalized) else { throw RouterError.invalidURL }
        self.baseURL = url
        self.username = username
        self.password = password
    }

    func login() async throws {
        let (data, response) = try await rawPost(
            path: "login.cgi",
            params: [("Username", username), ("Password", password)]
        )
        guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
            throw RouterError.authenticationFailed
        }
        let body = String(data: data, encoding: .utf8) ?? ""
        if body.localizedCaseInsensitiveContains("Login Failed")
            || body.contains("Login - Residential Gateway")
            || body.contains("#ERROR_077")
            || body.contains("Invalid user account")
        {
            throw RouterError.authenticationFailed
        }
    }

    func clearSessionCookies() {
        if let cookies = session.configuration.httpCookieStorage?.cookies {
            for cookie in cookies {
                session.configuration.httpCookieStorage?.deleteCookie(cookie)
            }
        }
    }

    // MARK: - Core Status & Shared CGI Helpers

    func fetchConnectionStatus() async throws -> ConnectionStatusResponse {
        try await postJSON("status_connection.cmd", params: ["action": "getStatus"])
    }

    func fetchCGIParameters(
        ejGetVal: [String] = [],
        ejGetOtherVal: [String] = []
    ) async throws -> [String: String] {
        var params: [String: String] = ["action": "get"]
        if !ejGetVal.isEmpty {
            params["ejGetVal"] = ejGetVal.joined(separator: ",")
        }
        if !ejGetOtherVal.isEmpty {
            params["ejGetOtherVal"] = ejGetOtherVal.joined(separator: ",")
        }
        let decoded: [String: FlexibleJSONValue] = try await postJSON("cgi_parameter_value.cmd", params: params)
        return decoded.mapValues(\.stringValue)
    }

    func fetchSessionKey() async throws -> String {
        let values = try await fetchCGIParameters(ejGetOtherVal: ["sessionKey"])
        return values["sessionKey"] ?? ""
    }

    // MARK: - Low-level HTTP Helpers (Internal for Domain Extensions)

    func postJSON<T: Decodable & Sendable>(
        _ path: String,
        params: [String: String] = [:],
        retrying: Bool = true
    ) async throws -> T {
        let pairs = params.sorted(by: { $0.key < $1.key }).map { ($0.key, $0.value) }
        return try await postOrderedJSON(path, params: pairs, retrying: retrying)
    }

    func postOrderedJSON<T: Decodable & Sendable>(
        _ path: String,
        params: [(String, String)],
        retrying: Bool = true
    ) async throws -> T {
        let (data, response) = try await rawPost(path: path, params: params)
        try validateHTTPStatus(response)
        let text = String(data: data, encoding: .utf8) ?? ""

        if isLoginRedirect(text) || text.contains("#ERROR_052") {
            if retrying {
                try await login()
                return try await postOrderedJSON(path, params: params, retrying: false)
            }
            if isLoginRedirect(text) {
                throw RouterError.authenticationFailed
            }
        }

        if CalixErrorDecoder.isErrorResponse(text, ignoreNonFatal: true) {
            throw RouterError.serverError(text)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RouterError.decodingFailed("\(path): \(error.localizedDescription)")
        }
    }

    /// Decodes a JSON array from an endpoint that returns an empty string `""` when no rows exist.
    func postJSONArrayOrEmpty<T: Decodable & Sendable>(
        _ path: String,
        params: [String: String] = [:],
        retrying: Bool = true
    ) async throws -> [T] {
        let text = try await postText(path, params: params, retrying: retrying)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "\"\"" else { return [] }
        guard let data = trimmed.data(using: .utf8) else { return [] }
        do {
            return try JSONDecoder().decode([T].self, from: data)
        } catch {
            throw RouterError.decodingFailed("\(path): \(error.localizedDescription)")
        }
    }

    func postJSONBody<Body: Encodable & Sendable, T: Decodable & Sendable>(
        _ path: String,
        body: Body,
        retrying: Bool = true
    ) async throws -> T {
        let (data, response) = try await rawPostJSON(path: path, body: body)
        try validateHTTPStatus(response)
        let text = String(data: data, encoding: .utf8) ?? ""

        if isLoginRedirect(text) {
            if retrying {
                try await login()
                return try await postJSONBody(path, body: body, retrying: false)
            }
            throw RouterError.authenticationFailed
        }

        if CalixErrorDecoder.isErrorResponse(text, ignoreNonFatal: true) {
            throw RouterError.serverError(text)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw RouterError.decodingFailed("\(path): \(error.localizedDescription)")
        }
    }

    func postJSONBodyText<Body: Encodable & Sendable>(
        _ path: String,
        body: Body,
        retrying: Bool = true
    ) async throws -> String {
        let (data, response) = try await rawPostJSON(path: path, body: body)
        try validateHTTPStatus(response)
        let text = String(data: data, encoding: .utf8) ?? ""

        if isLoginRedirect(text) {
            if retrying {
                try await login()
                return try await postJSONBodyText(path, body: body, retrying: false)
            }
            throw RouterError.authenticationFailed
        }

        if CalixErrorDecoder.isErrorResponse(text, ignoreNonFatal: true) {
            throw RouterError.serverError(text)
        }

        return text
    }

    func postText(
        _ path: String,
        params: [String: String] = [:],
        ignoreNonFatalError122: Bool = true,
        retrying: Bool = true
    ) async throws -> String {
        let pairs = params.sorted(by: { $0.key < $1.key }).map { ($0.key, $0.value) }
        return try await postOrderedText(
            path,
            params: pairs,
            ignoreNonFatalError122: ignoreNonFatalError122,
            retrying: retrying
        )
    }

    func postOrderedText(
        _ path: String,
        params: [(String, String)],
        ignoreNonFatalError122: Bool = true,
        retrying: Bool = true
    ) async throws -> String {
        let (data, response) = try await rawPost(path: path, params: params)
        try validateHTTPStatus(response)
        let text = String(data: data, encoding: .utf8) ?? ""

        if isLoginRedirect(text) {
            if retrying {
                try await login()
                return try await postOrderedText(
                    path,
                    params: params,
                    ignoreNonFatalError122: ignoreNonFatalError122,
                    retrying: false
                )
            }
            throw RouterError.authenticationFailed
        }

        if CalixErrorDecoder.isErrorResponse(text, ignoreNonFatal: ignoreNonFatalError122) {
            throw RouterError.serverError(text)
        }

        return text
    }

    func getRawData(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        retrying: Bool = true
    ) async throws -> Data {
        let (data, response) = try await rawGet(path: path, queryItems: queryItems)
        try validateHTTPStatus(response)

        if let text = String(data: data, encoding: .utf8) {
            if isLoginRedirect(text) {
                if retrying {
                    try await login()
                    return try await getRawData(path, queryItems: queryItems, retrying: false)
                }
                throw RouterError.authenticationFailed
            }
            if CalixErrorDecoder.isErrorResponse(text, ignoreNonFatal: true) {
                throw RouterError.serverError(text)
            }
        }

        return data
    }

    func getText(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        retrying: Bool = true
    ) async throws -> String {
        let data = try await getRawData(path, queryItems: queryItems, retrying: retrying)
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Private Request Builders

    private func isLoginRedirect(_ text: String) -> Bool {
        text.contains("Login - Residential Gateway")
    }

    private func validateHTTPStatus(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<400).contains(http.statusCode) else {
            throw RouterError.httpError(http.statusCode)
        }
    }

    private func rawPost(path: String, params: [(String, String)]) async throws -> (Data, URLResponse) {
        let url = endpointURL(for: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded;charset=utf-8;", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.encodeFormBody(params)
        return try await session.data(for: request)
    }

    private func rawPostJSON<Body: Encodable>(path: String, body: Body) async throws -> (Data, URLResponse) {
        let url = endpointURL(for: path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json;", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await session.data(for: request)
    }

    private func rawGet(path: String, queryItems: [URLQueryItem]) async throws -> (Data, URLResponse) {
        var url = endpointURL(for: path)
        if !queryItems.isEmpty,
           var components = URLComponents(url: url, resolvingAgainstBaseURL: true) {
            components.queryItems = queryItems
            if let composed = components.url {
                url = composed
            }
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        return try await session.data(for: request)
    }

    private func endpointURL(for path: String) -> URL {
        let cleaned = path.hasPrefix("/") ? String(path.dropFirst()) : path
        return baseURL.appendingPathComponent(cleaned)
    }

    private static func encodeFormBody(_ params: [(String, String)]) -> Data? {
        guard !params.isEmpty else { return Data() }
        let encoded = params.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: formAllowedCharacters) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: formAllowedCharacters) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
        return encoded.data(using: .utf8)
    }
}
