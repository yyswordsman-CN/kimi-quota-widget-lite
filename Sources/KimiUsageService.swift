import Foundation

// MARK: - Usage data model (shared shape with the widget snapshot)

struct KimiUsageWindow: Codable, Equatable {
    let usedPercent: Double
    let windowDurationMins: Int?
    let resetsAt: Date?

    var remainingPercent: Double {
        min(max(100 - usedPercent, 0), 100)
    }
}

struct KimiUsageLimit: Codable, Equatable {
    let id: String
    let name: String
    let planType: String?
    let primary: KimiUsageWindow?
    let secondary: KimiUsageWindow?
}

struct KimiUsageSnapshot: Codable, Equatable {
    let limits: [KimiUsageLimit]
    let resetCredits: Int
    let fetchedAt: Date
}

enum KimiUsageStatus: Equatable {
    case idle
    case loading
    case available(KimiUsageSnapshot)
    case unavailable(String)
}

// MARK: - Kimi usages payload parsing

private struct FlexibleNumber: Decodable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else if let string = try? container.decode(String.self), let number = Double(string) {
            value = number
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected number or numeric string")
        }
    }
}

private struct KimiUsagesPayload: Decodable {
    let usage: KimiUsageDetail?
    let limits: [KimiWindowLimit]?
    let user: KimiUser?
}

private struct KimiUsageDetail: Decodable {
    let limit: FlexibleNumber?
    let remaining: FlexibleNumber?
    let resetTime: String?
}

private struct KimiWindowLimit: Decodable {
    let window: KimiWindow?
    let detail: KimiUsageDetail?
}

private struct KimiWindow: Decodable {
    let duration: Int?
    let timeUnit: String?
}

private struct KimiUser: Decodable {
    let membership: KimiMembership?
}

private struct KimiMembership: Decodable {
    let level: String?
}

private let weeklyWindowMins = 10080
private let fiveHourWindowMins = 300

func makeKimiUsageSnapshot(from data: Data, fetchedAt: Date = Date()) -> KimiUsageSnapshot? {
    guard let payload = try? JSONDecoder().decode(KimiUsagesPayload.self, from: data) else { return nil }

    let planType = payload.user?.membership?.level.map(kimiPlanLabel)
    let primary = payload.limits?
        .first(where: { $0.window?.duration == fiveHourWindowMins && ($0.window?.timeUnit == nil || $0.window?.timeUnit == "TIME_UNIT_MINUTE") })
        .flatMap { $0.detail }
        .flatMap { makeKimiWindow(from: $0, durationMins: fiveHourWindowMins) }
    let secondary = payload.usage.flatMap { makeKimiWindow(from: $0, durationMins: weeklyWindowMins) }

    guard primary != nil || secondary != nil else { return nil }
    let limit = KimiUsageLimit(id: "kimi", name: "Kimi", planType: planType, primary: primary, secondary: secondary)
    return KimiUsageSnapshot(limits: [limit], resetCredits: 0, fetchedAt: fetchedAt)
}

private func makeKimiWindow(from detail: KimiUsageDetail, durationMins: Int) -> KimiUsageWindow? {
    guard let limit = detail.limit?.value, limit > 0, let remaining = detail.remaining?.value else { return nil }
    let remainingPercent = min(max(remaining / limit * 100, 0), 100)
    return KimiUsageWindow(
        usedPercent: 100 - remainingPercent,
        windowDurationMins: durationMins,
        resetsAt: detail.resetTime.flatMap(kimiParseResetTime)
    )
}

private func kimiParseResetTime(_ string: String) -> Date? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: string) { return date }
    return ISO8601DateFormatter().date(from: string)
}

func kimiPlanLabel(_ level: String) -> String {
    let known: [String: String] = [
        "LEVEL_FREE": "Free",
        "LEVEL_BASIC": "Basic",
        "LEVEL_INTERMEDIATE": "Intermediate",
        "LEVEL_ADVANCED": "Advanced",
        "LEVEL_PREMIUM": "Premium"
    ]
    if let label = known[level] { return label }
    return level
        .replacingOccurrences(of: "LEVEL_", with: "")
        .split(separator: "_")
        .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
        .joined(separator: " ")
}

// MARK: - Credential storage

struct KimiCredentials: Codable, Equatable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresAt = "expires_at"
    }
}

enum KimiAuthState: Equatable {
    case cliCredentials(URL)
    case apiKey(String)
    case notLoggedIn
}

enum KimiAPIKeyStore {
    private static let service = "com.makerjackie.kimi-quota-lite"
    private static let account = "api-key"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else { return nil }
        return key
    }

    static func save(_ key: String) {
        let data = Data(key.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes = [kSecValueData as String: data]
        if SecItemUpdate(query as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            SecItemAdd(newItem as CFDictionary, nil)
        }
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Usage service

enum KimiUsageError: Equatable {
    case notLoggedIn
    case unauthorized
    case network(String)
    case malformed

    var message: String {
        switch self {
        case .notLoggedIn: return "Kimi login required"
        case .unauthorized: return "Kimi login expired"
        case let .network(detail): return detail
        case .malformed: return "Usage unavailable"
        }
    }
}

final class KimiUsageService {
    var onChange: (() -> Void)?
    private(set) var status: KimiUsageStatus = .idle
    private(set) var snapshot: KimiUsageSnapshot?

    private let usagesURL = URL(string: "https://api.kimi.com/coding/v1/usages")!
    private let tokenURL = URL(string: "https://auth.kimi.com/api/oauth/token")!
    private let clientID = "17e5f671-d194-4dfb-9706-5516cb48c098"
    private let userAgent = "KimiCLI/1.6"

    private var refreshTimer: Timer?
    private var fetchTask: URLSessionDataTask?
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }()

    func start() {
        guard refreshTimer == nil else { return }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5 * 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refresh()
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        fetchTask?.cancel()
        fetchTask = nil
    }

    func refresh() {
        fetchTask?.cancel()
        switch resolveAuth() {
        case .notLoggedIn:
            updateStatus(.unavailable(KimiUsageError.notLoggedIn.message))
        case let .apiKey(key):
            fetchUsages(token: key, allowRetry: false)
        case let .cliCredentials(url):
            fetchWithCLICredentials(at: url)
        }
    }

    // MARK: Auth resolution

    private func resolveAuth() -> KimiAuthState {
        if let key = KimiAPIKeyStore.load() {
            return .apiKey(key)
        }
        if let url = newestCredentialURL() {
            return .cliCredentials(url)
        }
        return .notLoggedIn
    }

    private func credentialCandidates() -> [URL] {
        let home = realHomeDirectory()
        return [
            home.appendingPathComponent(".kimi-code/credentials/kimi-code.json"),
            home.appendingPathComponent(".kimi/credentials/kimi-code.json")
        ]
    }

    private func newestCredentialURL() -> URL? {
        let fileManager = FileManager.default
        return credentialCandidates()
            .filter { fileManager.fileExists(atPath: $0.path) }
            .max { lhs, rhs in
                modificationDate(of: lhs) < modificationDate(of: rhs)
            }
    }

    private func modificationDate(of url: URL) -> Date {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
    }

    private func realHomeDirectory() -> URL {
        if let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: home), isDirectory: true)
        }
        return URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory(), isDirectory: true)
    }

    // MARK: CLI credential flow

    private func fetchWithCLICredentials(at url: URL) {
        guard let credentials = loadCredentials(from: url) else {
            updateStatus(.unavailable(KimiUsageError.notLoggedIn.message))
            return
        }
        if let expiresAt = credentials.expiresAt,
           expiresAt - Date().timeIntervalSince1970 < 300 {
            refreshCLIToken(credentials: credentials, at: url)
        } else {
            fetchUsages(token: credentials.accessToken, allowRetry: true)
        }
    }

    private func loadCredentials(from url: URL) -> KimiCredentials? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(KimiCredentials.self, from: data)
    }

    private func refreshCLIToken(credentials: KimiCredentials, at url: URL) {
        guard let refreshToken = credentials.refreshToken else {
            updateStatus(.unavailable(KimiUsageError.unauthorized.message))
            return
        }
        updateStatus(.loading)
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let body = [
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]
        request.httpBody = body
            .map { "\($0.key)=\(percentEncode($0.value))" }
            .sorted()
            .joined(separator: "&")
            .data(using: .utf8)

        perform(request) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success((data, httpStatus)) where (200..<300).contains(httpStatus):
                guard let refreshed = try? JSONDecoder().decode(KimiTokenResponse.self, from: data) else {
                    self.updateStatus(.unavailable(KimiUsageError.malformed.message))
                    return
                }
                self.writeBackCredentials(refreshed, to: url)
                self.fetchUsages(token: refreshed.accessToken, allowRetry: false)
            case .success((_, 400)), .success((_, 401)), .success((_, 403)):
                self.updateStatus(.unavailable(KimiUsageError.unauthorized.message))
            case let .success((_, code)):
                self.updateStatus(.unavailable(KimiUsageError.network("HTTP \(code)").message))
            case let .failure(error):
                self.updateStatus(.unavailable(error.localizedDescription))
            }
        }
    }

    private func writeBackCredentials(_ response: KimiTokenResponse, to url: URL) {
        // Re-read the file first so a concurrent CLI refresh never loses fields it wrote.
        let existing = loadCredentials(from: url)
        let merged = KimiCredentials(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken ?? existing?.refreshToken,
            expiresAt: Date().timeIntervalSince1970 + (response.expiresIn ?? 900)
        )
        guard let data = try? JSONEncoder().encode(merged) else { return }
        let tempURL = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).tmp.\(ProcessInfo.processInfo.processIdentifier)")
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: tempURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempURL.path)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tempURL)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
        }
    }

    // MARK: Usages fetch

    private func fetchUsages(token: String, allowRetry: Bool) {
        updateStatus(.loading)
        var request = URLRequest(url: usagesURL)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        perform(request) { [weak self] result in
            guard let self else { return }
            switch result {
            case let .success((data, httpStatus)) where (200..<300).contains(httpStatus):
                guard let snapshot = makeKimiUsageSnapshot(from: data) else {
                    self.updateStatus(.unavailable(KimiUsageError.malformed.message))
                    return
                }
                self.updateStatus(.available(snapshot))
            case .success((_, 401)) where allowRetry:
                if case let .cliCredentials(url) = self.resolveAuth() {
                    if let credentials = self.loadCredentials(from: url) {
                        self.refreshCLIToken(credentials: credentials, at: url)
                        return
                    }
                }
                self.updateStatus(.unavailable(KimiUsageError.unauthorized.message))
            case .success((_, 401)), .success((_, 403)):
                self.updateStatus(.unavailable(KimiUsageError.unauthorized.message))
            case let .success((_, code)):
                self.updateStatus(.unavailable(KimiUsageError.network("HTTP \(code)").message))
            case let .failure(error):
                self.updateStatus(.unavailable(error.localizedDescription))
            }
        }
    }

    // MARK: HTTP plumbing

    private func perform(_ request: URLRequest, completion: @escaping (Result<(Data, Int), Error>) -> Void) {
        let task = session.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                if let error {
                    completion(.failure(error))
                    return
                }
                guard let data, let http = response as? HTTPURLResponse else {
                    completion(.failure(KimiUsageError.malformed))
                    return
                }
                completion(.success((data, http.statusCode)))
            }
        }
        fetchTask = task
        task.resume()
    }

    private func percentEncode(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private func updateStatus(_ newStatus: KimiUsageStatus) {
        status = newStatus
        if case let .available(value) = newStatus {
            snapshot = value
        }
        onChange?()
    }
}

private struct KimiTokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }
}

extension KimiUsageError: LocalizedError {
    var errorDescription: String? { message }
}
