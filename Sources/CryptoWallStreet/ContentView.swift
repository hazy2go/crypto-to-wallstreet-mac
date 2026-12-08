import SwiftUI
import AppKit

// MARK: - type

private extension View {
  /// New York, the system serif: headings, in the newsprint voice of the web app.
  func serif(_ size: CGFloat, _ weight: Font.Weight = .medium) -> some View {
    font(.system(size: size, weight: weight, design: .serif))
  }
  /// SF Mono with tabular digits: prices, tickers and amounts only.
  func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
    font(.system(size: size, weight: weight, design: .monospaced)).monospacedDigit()
  }
}

private enum Tab: String, CaseIterable { case board = "Board", convert = "Convert" }

/// Transient panel state. An ObservableObject rather than `@State`: the Command Line
/// Tools toolchain ships without the SwiftUI macro plugin that `@State` now expands through.
final class PanelState: ObservableObject {
  @Published var query = ""
  @Published var detail: String?
  @Published var hovered: String?
}

struct ContentView: View {
  @ObservedObject var store: MarketStore
  /// Offscreen render for `--snapshot`: plain stacks, since ImageRenderer skips lazy/scroll content.
  var snapshot = false

  @AppStorage("tab") private var tabRaw = Tab.board.rawValue
  @AppStorage("chain") private var chainFilter = "all"
  @AppStorage("pinned") private var pinned = "TSLA"
  @StateObject private var ui = PanelState()

  private var tab: Tab { Tab(rawValue: tabRaw) ?? .board }

  var body: some View {
    VStack(spacing: 0) {
      header
      Divider().overlay(Color.ink)
      Group {
        if let t = ui.detail, let s = store.stock(t) {
          StockDetail(store: store, stock: s, pinned: $pinned) { withAnimation(.easeOut(duration: 0.18)) { ui.detail = nil } }
            .transition(.move(edge: .trailing).combined(with: .opacity))
        } else if tab == .board {
          board
        } else {
          ConvertView(store: store)
        }
      }
      .frame(maxHeight: .infinity, alignment: .top)
      footer
    }
    .frame(width: 372, height: 560)
    .background(Color.paper)
    .foregroundStyle(Color.ink)
    .environment(\.colorScheme, .light)
  }

  // MARK: header

  private var header: some View {
    HStack(spacing: 8) {
      Mark(size: 20)
      HStack(spacing: 0) {
        Text("Crypto").serif(15, .regular).italic()
        Text(" → ").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.orangeInk)
        Text("Wall Street").serif(15)
      }
      Spacer()
      HStack(spacing: 0) {
        ForEach(Tab.allCases, id: \.self) { t in
          Button { tabRaw = t.rawValue; ui.detail = nil } label: {
            Text(t.rawValue)
              .font(.system(size: 11.5, weight: tab == t ? .semibold : .regular))
              .frame(width: 60, height: 22)
              .foregroundStyle(tab == t ? Color.paper : Color.ink2)
              .background(RoundedRectangle(cornerRadius: 5).fill(tab == t ? Color.ink : Color.clear))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(2)
      .background(RoundedRectangle(cornerRadius: 7).stroke(Color.rule))
    }
    .padding(.horizontal, 14)
    .frame(height: 46)
    .background(Color.card)
  }

  // MARK: board

  private var filtered: [Stock] {
    let q = ui.query.trimmingCharacters(in: .whitespaces).lowercased()
    return store.stocks.filter { s in
      (chainFilter == "all" || s.chains.contains(chainFilter)) &&
        (q.isEmpty || s.ticker.lowercased().contains(q) || s.name.lowercased().contains(q))
    }
  }

  private var board: some View {
    VStack(spacing: 0) {
      VStack(spacing: 8) {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.ink3)
          if snapshot {
            Text("Search \(store.stocks.count) stocks, ETFs and commodities")
              .font(.system(size: 13)).foregroundStyle(Color.ink3)
            Spacer()
          } else {
            TextField("Search \(store.stocks.count) stocks, ETFs and commodities", text: $ui.query)
              .textFieldStyle(.plain)
              .font(.system(size: 13))
          }
          if !ui.query.isEmpty {
            Button { ui.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.ink3) }
              .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.card))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rule))

        if snapshot { Color.clear.frame(height: 22).overlay(alignment: .leading) { chipRow }.clipped() } else {
          ScrollView(.horizontal, showsIndicators: false) { chipRow }
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)

      Divider().overlay(Color.rule)

      if store.stocks.isEmpty {
        emptyState
      } else if filtered.isEmpty {
        Text("Nothing listed as “\(ui.query)” on this network.")
          .font(.system(size: 12.5)).foregroundStyle(Color.ink3)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        if snapshot {
          VStack(spacing: 0) {
            ForEach(filtered.prefix(9)) { s in
              StockRow(stock: s, series: store.series[s.ticker], pinned: s.ticker == pinned, chainFilter: chainFilter, hover: false)
              Divider().overlay(Color.rule.opacity(0.7)).padding(.leading, 12)
            }
          }
        } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(filtered) { s in
              StockRow(stock: s, series: store.series[s.ticker], pinned: s.ticker == pinned, chainFilter: chainFilter, hover: ui.hovered == s.ticker)
                .onHover { inside in
                  if inside { ui.hovered = s.ticker } else if ui.hovered == s.ticker { ui.hovered = nil }
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.easeOut(duration: 0.18)) { ui.detail = s.ticker } }
              Divider().overlay(Color.rule.opacity(0.7)).padding(.leading, 12)
            }
          }
        }
        }
      }
    }
  }

  private var chipRow: some View {
    HStack(spacing: 5) {
      chip("All", count: store.stocks.count, key: "all")
      ForEach(store.chains) { c in
        chip(c.short, count: store.stocks.filter { $0.chains.contains(c.key) }.count, key: c.key)
      }
    }
  }

  private var emptyState: some View {
    VStack(spacing: 8) {
      if let err = store.errorText {
        Image(systemName: "wifi.exclamationmark").font(.system(size: 20)).foregroundStyle(Color.ink3)
        Text(err).font(.system(size: 13, weight: .medium))
        Button("Try again") { Task { await store.refresh(force: true) } }
          .buttonStyle(.link)
      } else {
        ProgressView().controlSize(.small)
        Text("Reading the board from api.sodax.com").font(.system(size: 12.5)).foregroundStyle(Color.ink3)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func chip(_ label: String, count: Int, key: String) -> some View {
    let on = chainFilter == key
    return Button { chainFilter = key } label: {
      HStack(spacing: 4) {
        Text(label).font(.system(size: 11.5, weight: on ? .semibold : .regular))
        Text("\(count)").mono(10).opacity(0.7)
      }
      .padding(.horizontal, 9)
      .frame(height: 22)
      .foregroundStyle(on ? Color.paper : Color.ink2)
      .background(Capsule().fill(on ? Color.ink : Color.clear))
      .overlay(Capsule().stroke(on ? Color.ink : Color.rule))
      .fixedSize()
    }
    .buttonStyle(.plain)
  }

  // MARK: footer

  private var footer: some View {
    HStack(spacing: 10) {
      TimelineView(.periodic(from: .now, by: 5)) { _ in
        Text(store.errorText.map { _ in "Offline" } ?? "Updated \(Fmt.relative(store.lastUpdated))")
          .font(.system(size: 11)).foregroundStyle(Color.ink3)
      }
      Button {
        Task { await store.refresh(force: true) }
      } label: {
        Image(systemName: "arrow.clockwise")
          .font(.system(size: 11, weight: .medium))
          .rotationEffect(.degrees(store.loading ? 360 : 0))
          .animation(store.loading ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: store.loading)
      }
      .buttonStyle(.plain).foregroundStyle(Color.ink3).help("Refresh prices")
      Spacer()
      Button { NSWorkspace.shared.open(Swapper.home) } label: {
        HStack(spacing: 3) {
          Text("Open swapper").font(.system(size: 11.5, weight: .medium))
          Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold))
        }
      }
      .buttonStyle(.plain).foregroundStyle(Color.ink)
      if snapshot {
        Image(systemName: "ellipsis.circle").font(.system(size: 13)).foregroundStyle(Color.ink2)
      } else {
      Menu {
        Button("Open swapper") { NSWorkspace.shared.open(Swapper.home) }
        Button("Source on GitHub") { NSWorkspace.shared.open(URL(string: "https://github.com/hazy2go/crypto-to-wallstreet-mac")!) }
        Divider()
        Button("Quit Crypto → Wall Street") { NSApp.terminate(nil) }.keyboardShortcut("q")
      } label: {
        Image(systemName: "ellipsis.circle").font(.system(size: 13))
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      .foregroundStyle(Color.ink2)
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 34)
    .background(Color.card)
    .overlay(alignment: .top) { Divider().overlay(Color.rule) }
  }
}

// MARK: - row

private struct StockRow: View {
  let stock: Stock
  let series: Series?
  let pinned: Bool
  let chainFilter: String
  let hover: Bool

  var price: Double? {
    chainFilter == "all" ? stock.price : (stock.listing(on: chainFilter)?.price ?? stock.price)
  }

  var body: some View {
    HStack(spacing: 10) {
      Text(String(stock.ticker.prefix(4)))
        .mono(9.5, .semibold)
        .foregroundStyle(Color.paper)
        .frame(width: 30, height: 30)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.ink))
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 4) {
          Text(stock.ticker).mono(12.5, .semibold)
          if pinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(Color.orangeInk) }
        }
        Text(stock.name).font(.system(size: 11)).foregroundStyle(Color.ink3).lineLimit(1)
      }
      Spacer(minLength: 6)
      Sparkline(values: series?.closes ?? []).frame(width: 52, height: 18)
      VStack(alignment: .trailing, spacing: 1) {
        Text(price.map(Fmt.usd) ?? "--").mono(12.5, .medium)
        Text(Fmt.pct(series?.change))
          .mono(10.5)
          .foregroundStyle(series?.change == nil ? Color.ink3 : (series!.change! >= 0 ? Color.up : Color.down))
      }
      .frame(width: 78, alignment: .trailing)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 7)
    .background(hover ? Color.card : Color.clear)
  }
}

// MARK: - detail

private struct StockDetail: View {
  @ObservedObject var store: MarketStore
  let stock: Stock
  @Binding var pinned: String
  let back: () -> Void

  var body: some View {
    let series = store.series[stock.ticker]
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Button(action: back) {
          HStack(spacing: 3) {
            Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
            Text("Board").font(.system(size: 12))
          }
        }
        .buttonStyle(.plain).foregroundStyle(Color.ink2)

        VStack(alignment: .leading, spacing: 2) {
          Text(stock.name).serif(24).lineLimit(2)
          Text(stock.ticker).mono(12, .semibold).foregroundStyle(Color.ink3)
        }

        HStack(alignment: .firstTextBaseline, spacing: 10) {
          Text(stock.price.map(Fmt.usd) ?? "--").mono(28, .medium)
          if let c = series?.change {
            Text(Fmt.pct(c)).mono(13, .medium).foregroundStyle(c >= 0 ? Color.up : Color.down)
            Text("24h").font(.system(size: 11)).foregroundStyle(Color.ink3)
          }
          Spacer()
          Button {
            pinned = stock.ticker
          } label: {
            Label(pinned == stock.ticker ? "Pinned" : "Pin to menu bar", systemImage: pinned == stock.ticker ? "pin.fill" : "pin")
              .font(.system(size: 11.5))
          }
          .buttonStyle(.bordered).controlSize(.small)
          .disabled(pinned == stock.ticker)
        }

        Sparkline(values: series?.closes ?? [], lineWidth: 1.6, fill: true)
          .frame(height: 84)
          .padding(.vertical, 2)

        VStack(alignment: .leading, spacing: 0) {
          Text("Trades on \(stock.listings.count) \(stock.listings.count == 1 ? "network" : "networks")")
            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color.ink2)
            .padding(.bottom, 6)
          ForEach(stock.listings) { l in
            HStack(spacing: 8) {
              VStack(alignment: .leading, spacing: 1) {
                Text(store.chain(l.chain).name).font(.system(size: 12.5, weight: .medium))
                Text("\(l.token.symbol) · \(l.token.name.contains("xStock") ? "xStocks" : "Robinhood token")")
                  .font(.system(size: 10.5)).foregroundStyle(Color.ink3).lineLimit(1)
              }
              Spacer()
              Text(l.price.map(Fmt.usd) ?? "--").mono(12)
              Button {
                NSWorkspace.shared.open(Swapper.url(chain: l.chain, symbol: l.token.symbol))
              } label: {
                HStack(spacing: 2) {
                  Text("Buy").font(.system(size: 11.5, weight: .semibold))
                  Image(systemName: "arrow.up.right").font(.system(size: 8.5, weight: .bold))
                }
                .foregroundStyle(Color.paper)
                .padding(.horizontal, 9).frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.ink))
              }
              .buttonStyle(.plain)
              .help("Open the swapper with \(l.token.symbol) on \(store.chain(l.chain).name)")
            }
            .padding(.vertical, 7)
            .overlay(alignment: .top) { Divider().overlay(Color.rule) }
          }
        }

        Text("Oracle price from the SODAX solver network. Your fill is set by the quote at swap time.")
          .font(.system(size: 10.5)).foregroundStyle(Color.ink3)
      }
      .padding(14)
    }
  }
}

// MARK: - convert

private struct ConvertView: View {
  @ObservedObject var store: MarketStore
  @AppStorage("coin") private var coinSym = "ETH"
  @AppStorage("convertStock") private var stockTicker = "TSLA"
  @AppStorage("amount") private var amount = "1"
  @AppStorage("coinToStock") private var coinToStock = true

  private var coin: Coin? { store.coins.first { $0.symbol == coinSym } ?? store.coins.first }
  private var stock: Stock? { store.stock(stockTicker) ?? store.stocks.first }

  private var converted: Double? {
    guard let cp = coin?.price, let sp = stock?.price, cp > 0, sp > 0 else { return nil }
    let a = amount.asAmount
    return coinToStock ? a * cp / sp : a * sp / cp
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("What does it buy?").serif(20)

      VStack(alignment: .leading, spacing: 6) {
        Text(coinToStock ? "You spend" : "You sell").font(.system(size: 11.5)).foregroundStyle(Color.ink3)
        HStack(spacing: 8) {
          TextField("0", text: $amount)
            .textFieldStyle(.plain)
            .mono(22, .medium)
            .onChange(of: amount) { v in
              let f = v.filter { $0.isNumber || $0 == "." }
              if f != v { amount = f }
            }
          if coinToStock { coinMenu } else { stockMenu }
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.card))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rule))
      }

      HStack {
        Spacer()
        Button { coinToStock.toggle() } label: {
          Image(systemName: "arrow.up.arrow.down").font(.system(size: 11, weight: .semibold))
            .frame(width: 26, height: 26)
            .background(Circle().fill(Color.card))
            .overlay(Circle().stroke(Color.rule))
        }
        .buttonStyle(.plain).foregroundStyle(Color.orangeInk).help("Flip direction")
        Spacer()
      }
      .padding(.vertical, -6)

      VStack(alignment: .leading, spacing: 6) {
        Text("You get about").font(.system(size: 11.5)).foregroundStyle(Color.ink3)
        HStack(spacing: 8) {
          Text(converted.map(Fmt.qty) ?? "--").mono(22, .medium).lineLimit(1).minimumScaleFactor(0.6)
          Spacer()
          if coinToStock { stockMenu } else { coinMenu }
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.paper2))
      }

      if let c = coin, let s = stock, let sp = s.price {
        VStack(alignment: .leading, spacing: 3) {
          Text("1 \(s.ticker) = \(Fmt.qty(sp / c.price)) \(c.symbol)").mono(11)
          Text("\(c.symbol) \(Fmt.usd(c.price))   \(s.ticker) \(Fmt.usd(sp))").mono(11).foregroundStyle(Color.ink3)
        }
      }

      Spacer()

      if let s = stock, let l = s.listings.first(where: { $0.chain == "robinhood" }) ?? s.listings.first {
        Button {
          NSWorkspace.shared.open(Swapper.url(chain: l.chain, symbol: l.token.symbol))
        } label: {
          HStack(spacing: 5) {
            Text("Buy \(s.ticker) in the swapper").font(.system(size: 13, weight: .semibold))
            Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold))
          }
          .frame(maxWidth: .infinity).frame(height: 34)
          .foregroundStyle(Color.paper)
          .background(RoundedRectangle(cornerRadius: 6).fill(Color.ink))
        }
        .buttonStyle(.plain)
      }
    }
    .padding(14)
  }

  private var coinMenu: some View {
    Menu {
      ForEach(store.coins) { c in Button("\(c.symbol)  \(c.name)") { coinSym = c.symbol } }
    } label: {
      pill(coin?.symbol ?? "--")
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
  }

  private var stockMenu: some View {
    Menu {
      ForEach(store.stocks) { s in Button("\(s.ticker)  \(s.name)") { stockTicker = s.ticker } }
    } label: {
      pill(stock?.ticker ?? "--")
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
  }

  private func pill(_ t: String) -> some View {
    HStack(spacing: 4) {
      Text(t).mono(12.5, .semibold).foregroundStyle(Color.ink)
      Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundStyle(Color.ink3)
    }
    .padding(.horizontal, 9).frame(height: 26)
    .background(Capsule().fill(Color.paper))
    .overlay(Capsule().stroke(Color.rule))
  }
}
