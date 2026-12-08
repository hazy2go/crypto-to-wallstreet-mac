import SwiftUI

/// Discovers every stock token on every chain from the SODAX API, prices them from the
/// solver oracle, and lazily loads 24h candles for sparklines. Public GETs only.
@MainActor
final class MarketStore: ObservableObject {
  @Published private(set) var chains: [ChainInfo] = []
  @Published private(set) var stocks: [Stock] = []
  @Published private(set) var coins: [Coin] = []
  @Published private(set) var series: [String: Series] = [:]   // by stock ticker
  @Published private(set) var lastUpdated: Date?
  @Published private(set) var loading = false
  @Published private(set) var errorText: String?

  private var tokens: [String: [APIToken]] = [:]   // chainKey -> tokens
  private var chainOrder: [String] = []
  private var chainNames: [String: ChainInfo] = [:]
  private var marketSymbols: [String: String] = [:]  // UPPER -> canonical
  private var catalogLoadedAt: Date?
  private var candlesLoadedAt: Date?
  private var priceTimer: Timer?
  private var started = false

  // MARK: lifecycle

  init() {
    // Start right away so the menu-bar label has a price before the panel is ever opened.
    Task { @MainActor [weak self] in self?.start() }
  }

  func start() {
    guard !started else { return }
    started = true
    Task { await refresh(force: true) }
    priceTimer = Timer.scheduledTimer(withTimeInterval: PRICE_REFRESH, repeats: true) { [weak self] _ in
      Task { await self?.refresh(force: false) }
    }
  }

  func refresh(force: Bool) async {
    if loading { return }
    loading = true
    defer { loading = false }
    do {
      let catalogStale = catalogLoadedAt.map { Date().timeIntervalSince($0) > CATALOG_REFRESH } ?? true
      if force || catalogStale || tokens.isEmpty {
        try await loadCatalog()
      }
      let oracle: [OracleRow] = try await get(API.oracle)
      rebuild(oracle: oracle)
      lastUpdated = Date()
      errorText = nil
      let candlesStale = candlesLoadedAt.map { Date().timeIntervalSince($0) > CANDLE_REFRESH } ?? true
      if force || candlesStale { Task { await loadAllCandles() } }
    } catch {
      errorText = stocks.isEmpty ? "Can't reach api.sodax.com" : "Offline. Showing last prices."
    }
  }

  // MARK: catalog

  private func loadCatalog() async throws {
    // Chain names (display only). Non-fatal if missing.
    if let raw: [String: ChainConfig] = try? await get(API.chainConfigs) {
      var m: [String: ChainInfo] = [:]
      for (key, cfg) in raw { m[key] = ChainInfo(key: key, name: cfg.chain.name, type: cfg.chain.type) }
      chainNames = m
    }
    // Market symbols for candles. Non-fatal.
    if let mk: Markets = try? await get(API.markets) {
      marketSymbols = Dictionary(mk.symbols.map { ($0.uppercased(), $0) }, uniquingKeysWith: { a, _ in a })
    }
    // Tokens: rich endpoint first, config endpoint as fallback.
    let raw: OrderedTokenMap
    if let t: OrderedTokenMap = try? await get(API.swapTokens) { raw = t }
    else { raw = try await get(API.configTokens) }
    tokens = raw.map
    chainOrder = raw.order
    catalogLoadedAt = Date()
  }

  private func rebuild(oracle: [OracleRow]) {
    // Hub-asset pricing: every spoke token maps to a hub asset on Sonic (chain 146),
    // and the oracle prices that hub asset. Fallback to the symbol.
    var hubPrice: [String: Double] = [:]
    var symPrice: [String: Double] = [:]
    for r in oracle where r.priceUsd > 0 {
      if r.chainId == "146" { hubPrice[r.address.lowercased()] = r.priceUsd }
      if symPrice[r.symbol] == nil { symPrice[r.symbol] = r.priceUsd }
    }
    func price(_ t: APIToken) -> Double? {
      if let h = t.hubAsset?.lowercased(), let p = hubPrice[h] { return p }
      return symPrice[t.symbol]
    }

    let sonicStockSymbols = Set((tokens["sonic"] ?? [])
      .filter { $0.isRwa == true || $0.name.contains("Robinhood Token") }
      .map(\.symbol))

    var byTicker: [String: [Listing]] = [:]
    var names: [String: [String: Int]] = [:]
    var coinAcc: [String: (name: String, price: Double, chains: Set<String>)] = [:]

    for chain in chainOrder {
      for t in tokens[chain] ?? [] {
        if StockDetector.isStock(t, sonicStockSymbols: sonicStockSymbols) {
          let tk = StockDetector.ticker(t)
          byTicker[tk, default: []].append(Listing(chain: chain, token: t, price: price(t)))
          names[tk, default: [:]][StockDetector.displayName(t), default: 0] += 1
        } else if let p = price(t), !isHubReceipt(t.symbol) {
          var e = coinAcc[t.symbol] ?? (t.name, p, [])
          e.chains.insert(chain)
          coinAcc[t.symbol] = e
        }
      }
    }

    // Name = most common clean name across listings (ties: shortest).
    stocks = byTicker.map { tk, ls in
      let n = names[tk]?.max { a, b in a.value != b.value ? a.value < b.value : a.key.count > b.key.count }?.key ?? tk
      return Stock(ticker: tk, name: n, listings: ls)
    }
    .sorted { $0.ticker < $1.ticker }

    let usedChains = Set(stocks.flatMap(\.chains))
    chains = chainOrder.filter(usedChains.contains).map {
      chainNames[$0] ?? ChainInfo(key: $0, name: $0, type: "")
    }

    let majors = Dictionary(uniqueKeysWithValues: MAJOR_COINS.enumerated().map { ($1, $0) })
    coins = coinAcc.map { Coin(symbol: $0.key, name: $0.value.name, price: $0.value.price, chainCount: $0.value.chains.count) }
      .sorted { a, b in
        switch (majors[a.symbol], majors[b.symbol]) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.symbol.lowercased() < b.symbol.lowercased()
        }
      }
  }

  /// Hub vault receipts (sodaETH, lsodaWEETH) aren't something you'd spend from a wallet.
  private func isHubReceipt(_ s: String) -> Bool {
    s.hasPrefix("soda") || s.hasPrefix("lsoda")
  }

  func chain(_ key: String) -> ChainInfo {
    chainNames[key] ?? ChainInfo(key: key, name: key, type: "")
  }

  func stock(_ ticker: String) -> Stock? { stocks.first { $0.ticker == ticker } }

  // MARK: candles

  /// Candle symbol for a stock: the plain ticker if the oracle has a market for it,
  /// else the first listing symbol that has one (HOODx -> "HOODX").
  private func candleSymbol(_ s: Stock) -> String? {
    if let m = marketSymbols[s.ticker] { return m }
    for l in s.listings { if let m = marketSymbols[l.token.symbol.uppercased()] { return m } }
    return nil
  }

  private func loadAllCandles() async {
    let now = Int(Date().timeIntervalSince1970)
    let from = now - 24 * 3600
    let jobs = stocks.compactMap { s in candleSymbol(s).map { (s.ticker, $0) } }
    candlesLoadedAt = Date()
    // Six at a time: polite to the API, still fills the list in a couple of seconds.
    await withTaskGroup(of: (String, Series?).self) { group in
      var it = jobs.makeIterator()
      func add() -> Bool {
        guard let (tk, sym) = it.next() else { return false }
        group.addTask { [weak self] in
          let url = API.candles(symbol: sym, interval: "1h", from: from, to: now)
          let r: CandleResponse? = try? await self?.get(url)
          let closes = r?.candles.compactMap { Double($0.close) } ?? []
          return (tk, closes.count >= 2 ? Series(closes: closes) : nil)
        }
        return true
      }
      for _ in 0..<6 { _ = add() }
      for await (tk, s) in group {
        if let s { series[tk] = s }
        _ = add()
      }
    }
  }

  // MARK: http

  nonisolated private func get<T: Decodable>(_ url: URL) async throws -> T {
    var req = URLRequest(url: url)
    req.timeoutInterval = 15
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    let (data, resp) = try await URLSession.shared.data(for: req)
    guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
}

// MARK: - decoding helpers

private struct ChainConfig: Decodable {
  struct Chain: Decodable { let name: String; let type: String }
  let chain: Chain
}

private struct Markets: Decodable { let symbols: [String] }

/// `{ chainKey: [token] }` decoded while keeping the API's chain order
/// (JSONDecoder dictionaries are unordered).
struct OrderedTokenMap: Decodable {
  let order: [String]
  let map: [String: [APIToken]]

  private struct Key: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Key.self)
    var m: [String: [APIToken]] = [:]
    for k in c.allKeys {
      m[k.stringValue] = (try? c.decode([APIToken].self, forKey: k)) ?? []
    }
    map = m
    // Foundation doesn't promise key order; fall back to a stable, readable order.
    order = c.allKeys.map(\.stringValue).sorted { a, b in
      let ra = Self.rank(a), rb = Self.rank(b)
      return ra != rb ? ra < rb : a < b
    }
  }

  /// Stock venues first, in the order a user scanning for equities expects.
  private static func rank(_ k: String) -> Int {
    ["robinhood": 0, "solana": 1, "sonic": 2, "hedera": 3, "stellar": 4, "xrp": 5, "ethereum": 6][k] ?? 10
  }
}
