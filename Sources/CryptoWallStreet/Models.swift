import Foundation

/// One row of `GET /v1/swaps/tokens` (keyed by chain). `/v1/be/config/swap/tokens`
/// has the same shape minus `isRwa` / `hubAsset`.
struct APIToken: Decodable, Hashable {
  let symbol: String
  let name: String
  let decimals: Int
  let address: String
  let hubAsset: String?
  let isRwa: Bool?
}

struct OracleRow: Decodable {
  let address: String
  let chainId: String
  let symbol: String
  let priceUsd: Double
}

struct ChainInfo: Hashable, Identifiable {
  let key: String     // SODAX chain key, e.g. "robinhood", "0x2105.base"
  let name: String    // "Robinhood Chain"
  let type: String    // "EVM", "SOLANA", ...
  var id: String { key }

  /// Short label for chips. The API names are already short; trim a couple of long ones.
  var short: String {
    switch name {
    case "Robinhood Chain": return "Robinhood"
    case "XRP Ledger": return "XRP"
    case "BNB Chain": return "BNB"
    default: return name
    }
  }
}

/// A stock token as listed on one chain.
struct Listing: Identifiable, Hashable {
  let chain: String
  let token: APIToken
  let price: Double?
  var id: String { chain + ":" + token.address }
}

/// One underlying stock / ETF / tokenized RWA, with every chain it trades on.
struct Stock: Identifiable, Hashable {
  let ticker: String         // "TSLA"
  let name: String           // "Tesla"
  var listings: [Listing]
  var id: String { ticker }

  var chains: [String] { listings.map(\.chain) }

  /// Reference price: median of the per-chain oracle prices.
  var price: Double? {
    let ps = listings.compactMap(\.price).sorted()
    guard !ps.isEmpty else { return nil }
    return ps[ps.count / 2]
  }

  func listing(on chain: String) -> Listing? { listings.first { $0.chain == chain } }
}

/// Something you'd spend: one entry per symbol, first priced chain wins.
struct Coin: Identifiable, Hashable {
  let symbol: String
  let name: String
  let price: Double
  let chainCount: Int
  var id: String { symbol }
}

struct Candle: Decodable {
  let timestamp: Int
  let close: String
}

struct CandleResponse: Decodable {
  let candles: [Candle]
}

struct Series: Equatable {
  let closes: [Double]
  var first: Double? { closes.first }
  var last: Double? { closes.last }
  var change: Double? {
    guard let f = first, let l = last, f > 0 else { return nil }
    return (l - f) / f
  }
}

// MARK: - stock detection (from API data only)

enum StockDetector {
  /// Tokenized stocks come from two issuers today: Robinhood tokens (same hub asset on
  /// sonic, robinhood, hedera, stellar, xrp) and Backed xStocks on Solana. The API flags
  /// all of them with `isRwa`, so that flag is the whole rule. The fallback path (old
  /// config endpoint, no `isRwa`) recognises the two issuer naming schemes instead.
  static func isStock(_ t: APIToken, sonicStockSymbols: Set<String>) -> Bool {
    if let rwa = t.isRwa { return rwa }
    if t.name.contains("xStock") { return true }
    if t.name.contains("Robinhood Token") { return true }
    return sonicStockSymbols.contains(t.symbol)
  }

  /// Normalised ticker: xStocks drop their trailing `x` so TSLAx groups with TSLA.
  static func ticker(_ t: APIToken) -> String {
    if t.name.contains("xStock"), t.symbol.hasSuffix("x") || t.symbol.hasSuffix("X") {
      return String(t.symbol.dropLast()).uppercased()
    }
    return t.symbol.uppercased()
  }

  /// Clean display name: strip issuer suffixes like "• Robinhood Token" and "xStock".
  static func displayName(_ t: APIToken) -> String {
    var n = t.name
    if let r = n.range(of: " • ") { n = String(n[..<r.lowerBound]) }
    n = n.replacingOccurrences(of: " xStock", with: "")
    return n.trimmingCharacters(in: .whitespaces)
  }
}
