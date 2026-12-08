import SwiftUI

/// Brand: newsprint paper, green-black ink, banknote green / rust for moves,
/// SODAX orange only on the arrow and the coin in the mark. Shared with the web swapper.
extension Color {
  static let paper   = Color(red: 0.953, green: 0.937, blue: 0.898)  // #f3efe5
  static let paper2  = Color(red: 0.922, green: 0.898, blue: 0.843)  // #ebe5d7
  static let paper3  = Color(red: 0.886, green: 0.859, blue: 0.792)  // #e2dbca
  static let card    = Color(red: 0.973, green: 0.961, blue: 0.933)  // #f8f5ee
  static let ink     = Color(red: 0.078, green: 0.125, blue: 0.102)  // #14201a
  static let ink2    = Color(red: 0.231, green: 0.278, blue: 0.251)  // #3b4740
  static let ink3    = Color(red: 0.365, green: 0.404, blue: 0.373)  // #5d675f
  static let rule    = Color(red: 0.804, green: 0.773, blue: 0.698)  // #cdc5b2
  static let up      = Color(red: 0.114, green: 0.353, blue: 0.255)  // #1d5a41
  static let down    = Color(red: 0.612, green: 0.231, blue: 0.165)  // #9c3b2a
  static let sodaxOrange = Color(red: 1.0, green: 0.565, blue: 0.282)  // #ff9048
  static let orangeInk   = Color(red: 0.706, green: 0.322, blue: 0.102) // #b4521a
}

enum API {
  static let base = "https://api.sodax.com"
  /// Every swappable token on every network, with `isRwa` + `hubAsset`. Public GET, no key.
  static let swapTokens = URL(string: "\(base)/v1/swaps/tokens")!
  /// Fallback token list if `/v1/swaps/tokens` is unreachable.
  static let configTokens = URL(string: "\(base)/v1/be/config/swap/tokens")!
  /// Chain display names + types.
  static let chainConfigs = URL(string: "\(base)/v1/be/config/spoke/all-chains-configs")!
  /// The solver oracle: same prices that drive the swap engine.
  static let oracle = URL(string: "\(base)/v1/intent/oracle")!
  /// Which symbols have USD candles.
  static let markets = URL(string: "\(base)/v1/be/oracle/markets")!

  static func candles(symbol: String, interval: String, from: Int, to: Int) -> URL {
    var c = URLComponents(string: "\(base)/v1/be/oracle/candles")!
    c.queryItems = [
      .init(name: "symbol", value: symbol),
      .init(name: "interval", value: interval),
      .init(name: "from", value: String(from)),
      .init(name: "to", value: String(to)),
    ]
    return c.url!
  }
}

/// The web swapper this widget opens for the actual trade.
enum Swapper {
  static let home = URL(string: "https://crypto-to-wallstreet.vercel.app")!

  /// Deep link that preselects a stock on a chain, e.g. `/?to=robinhood:TSLA`.
  static func url(chain: String, symbol: String) -> URL {
    var c = URLComponents(url: home, resolvingAgainstBaseURL: false)!
    c.queryItems = [.init(name: "to", value: "\(chain):\(symbol)")]
    return c.url ?? home
  }
}

/// Price refresh cadence (oracle). Catalog + candles refresh less often.
let PRICE_REFRESH: TimeInterval = 60
let CATALOG_REFRESH: TimeInterval = 30 * 60
let CANDLE_REFRESH: TimeInterval = 10 * 60

/// Coins listed first in the converter. Everything else the oracle prices follows A to Z.
let MAJOR_COINS = ["ETH", "BTC", "SOL", "USDC", "USDT", "BNB", "AVAX", "SUI", "XLM", "XRP", "HBAR", "S", "SODA", "bnUSD"]
