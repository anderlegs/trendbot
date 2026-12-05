import Foundation

// MARK: - Хранилище настроек (общее с виджетом)

enum Store {
    static let groupId = "group.com.anderlegs.trendbot"
    static var defaults: UserDefaults {
        if let d = UserDefaults(suiteName: groupId) { return d }
        return .standard
    }
    static var server: String {
        get { defaults.string(forKey: "server") ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "server") }
    }
    static var token: String {
        get { defaults.string(forKey: "token") ?? "" }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "token") }
    }
    static var lastStatus: Status? {
        get {
            guard let d = defaults.data(forKey: "lastStatus") else { return nil }
            return try? API.decoder.decode(Status.self, from: d)
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "lastStatus") }
    }
}

// MARK: - Модели

struct Position: Codable, Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let dir: Int
    let entry: Double
    let price: Double
    let qty: Double
    let upnl: Double
    let stop: Double
    let tp: Double
    let liq: Double
    let leverage: Double
    let roe: Double
    let move: Double
    let bot: Bool
    let manual: Bool
    let opened: String
}

struct Zone: Codable, Hashable {
    let lo: Double
    let hi: Double
    let mid: Double
    let touches: Int
}

struct Levels: Codable {
    let symbol: String
    let price: Double
    let supports: [Zone]
    let resistances: [Zone]
}

struct SignalInfo: Codable, Identifiable, Hashable {
    var id: String { symbol }
    let symbol: String
    let price: Double
    let side: String
    let level: Double
    let dist: Double
}

struct Status: Codable {
    let mode: String
    let paused: Bool
    let equity: Double
    let regime: Int
    let risk: Double
    let leverage: Int
    let maxPositions: Int
    let shorts: Bool
    let symbols: [String]
    let breakoutLen: Int
    let exitLen: Int
    let atrStopMult: Double
    let dailyEma: Int
    let ai: Bool
    let hasKeys: Bool?
    let positions: [Position]
    let signals: [SignalInfo]
    let tradesCount: Int
    let wins: Int
    let pnlTotal: Double
    let updated: String
    let strategy: String?
    let strategyName: String?

    enum CodingKeys: String, CodingKey {
        case mode, paused, equity, regime, risk, leverage, shorts, symbols, ai, positions, signals, wins, updated, strategy
        case strategyName = "strategy_name"
        case hasKeys = "has_keys"
        case maxPositions = "max_positions", breakoutLen = "breakout_len", exitLen = "exit_len"
        case atrStopMult = "atr_stop_mult", dailyEma = "daily_ema", tradesCount = "trades_count", pnlTotal = "pnl_total"
    }
}

struct Trade: Codable, Identifiable, Hashable {
    var id: String { symbol + closed + String(entry) }
    let symbol: String
    let dir: Int?
    let entry: Double
    let exit: Double
    let qty: Double
    let pnl: Double
    let why: String
    let opened: String
    let closed: String
}

struct BotEvent: Codable, Identifiable, Hashable {
    let id: Int
    let time: String
    let text: String
}

struct StrategyInfo: Codable, Identifiable, Hashable {
    var id: String { key }
    let key: String
    let name: String
    let desc: String
    let stats: String
    let active: Bool
}

struct LabRow: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    let cagr: Double
    let mdd: Double
    let perYear: Double
    let trades: Int
    let wins: Int
    enum CodingKeys: String, CodingKey { case name, cagr, mdd, trades, wins; case perYear = "per_year" }
}

struct BacktestResult: Codable {
    let years: Double
    let trades: Int
    let wins: Int
    let final: Double
    let cagr: Double
    let mdd: Double
    let yearly: [String: Double]
    let perYear: Double
    enum CodingKeys: String, CodingKey { case years, trades, wins, final, cagr, mdd, yearly; case perYear = "per_year" }
}

struct Reply: Codable { let reply: String }

struct APIError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Клиент

enum API {
    static let decoder = JSONDecoder()

    static func base() throws -> String {
        var s = Store.server
        if s.isEmpty { throw APIError(message: "Укажи адрес бота в Настройках") }
        if !s.hasPrefix("http") { s = "http://" + s }
        if !s.dropFirst(7).contains(":") { s += ":8787" }
        return s.hasSuffix("/") ? String(s.dropLast()) : s
    }

    static func request(_ path: String, method: String = "GET", body: [String: Any]? = nil, timeout: Double = 60) async throws -> Data {
        guard let url = URL(string: try base() + path) else { throw APIError(message: "Неверный адрес") }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue(Store.token, forHTTPHeaderField: "X-Token")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw APIError(message: "Неверный токен (смотри APP_TOKEN в settings.env)") }
        if code != 200 {
            let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw APIError(message: msg ?? "Ошибка сервера \(code)")
        }
        return data
    }

    static func status() async throws -> Status {
        let s = try decoder.decode(Status.self, from: try await request("/api/status", timeout: 20))
        Store.lastStatus = s
        return s
    }
    static func trades() async throws -> [Trade] { try decoder.decode([Trade].self, from: try await request("/api/trades")) }
    static func events(since: Int = -1) async throws -> [BotEvent] {
        try decoder.decode([BotEvent].self, from: try await request("/api/events?since=\(since)"))
    }
    static func chart(_ symbol: String) async throws -> Data { try await request("/api/chart?symbol=\(symbol)", timeout: 40) }
    static func analyze(_ symbol: String) async throws -> String {
        try decoder.decode(Reply.self, from: try await request("/api/analyze", method: "POST", body: ["symbol": symbol], timeout: 180)).reply
    }
    static func chat(_ text: String, image: Data? = nil) async throws -> String {
        var b: [String: Any] = ["text": text]
        if let image { b["image"] = image.base64EncodedString() }
        return try decoder.decode(Reply.self, from: try await request("/api/chat", method: "POST", body: b, timeout: 180)).reply
    }
    static func command(_ c: String) async throws -> String {
        try decoder.decode(Reply.self, from: try await request("/api/command", method: "POST", body: ["command": c])).reply
    }
    static func pause(_ p: Bool) async throws {
        _ = try await request("/api/pause", method: "POST", body: ["paused": p])
    }
    static func strategies() async throws -> [StrategyInfo] {
        try decoder.decode([StrategyInfo].self, from: try await request("/api/strategies"))
    }
    static func setStrategy(_ key: String) async throws {
        _ = try await request("/api/strategy", method: "POST", body: ["key": key])
    }
    static func setDemoBalance(_ amount: Double) async throws -> Double {
        let d = try await request("/api/demo_balance", method: "POST", body: ["amount": amount])
        return ((try? JSONSerialization.jsonObject(with: d) as? [String: Any])?["equity"] as? Double) ?? amount
    }
    static func lab() async throws -> [LabRow] {
        try decoder.decode([LabRow].self, from: try await request("/api/lab", method: "POST", body: [:], timeout: 600))
    }
    static func backtest() async throws -> BacktestResult {
        try decoder.decode(BacktestResult.self, from: try await request("/api/backtest", method: "POST", body: [:], timeout: 600))
    }
    static func positions() async throws -> [Position] { try decoder.decode([Position].self, from: try await request("/api/positions")) }
    static func levels(_ symbol: String) async throws -> Levels {
        try decoder.decode(Levels.self, from: try await request("/api/levels?symbol=\(symbol)", timeout: 30))
    }
    /// tp/sl: nil — не трогать, 0 — снять
    static func setTPSL(_ symbol: String, tp: Double?, sl: Double?) async throws {
        var b: [String: Any] = ["symbol": symbol]
        if let tp { b["tp"] = tp }
        if let sl { b["sl"] = sl }
        _ = try await request("/api/position/tpsl", method: "POST", body: b)
    }
    static func close(_ symbol: String, fraction: Double) async throws {
        _ = try await request("/api/position/close", method: "POST", body: ["symbol": symbol, "fraction": fraction])
    }
    static func giveToBot(_ symbol: String) async throws {
        _ = try await request("/api/position/auto", method: "POST", body: ["symbol": symbol])
    }
    static func advice(_ symbol: String) async throws -> String {
        try decoder.decode(Reply.self, from: try await request("/api/position/advice", method: "POST", body: ["symbol": symbol], timeout: 180)).reply
    }
    static func connect(mode: String, key: String, secret: String) async throws -> String {
        let d = try await request("/api/keys", method: "POST", body: ["mode": mode, "key": key, "secret": secret], timeout: 60)
        let j = (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
        let eq = (j["equity"] as? Double) ?? 0
        return "✅ Режим \(mode.uppercased()), баланс \(String(format: "%.2f", eq)) $"
    }
    static func resetChat() async throws { _ = try await request("/api/reset_chat", method: "POST", body: [:]) }
}

// MARK: - Форматирование

func fmtPrice(_ v: Double) -> String {
    if v >= 1000 { return String(format: "%.0f", v) }
    if v >= 10 { return String(format: "%.2f", v) }
    if v >= 1 { return String(format: "%.3f", v) }
    return String(format: "%.5f", v)
}

func fmtUSD(_ v: Double, sign: Bool = false) -> String {
    (sign && v > 0 ? "+" : "") + String(format: "%.2f", v) + " $"
}

func coin(_ s: String) -> String { s.replacingOccurrences(of: "USDT", with: "") }

func parseNum(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
}
