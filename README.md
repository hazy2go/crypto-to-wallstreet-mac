<h1 align="center">Crypto → Wall Street for macOS</h1>

<p align="center">
  <strong>Every tokenized stock SODAX can route into, in your menu bar.</strong><br/>
  50 stocks, ETFs and commodities across 7 networks · 24h sparklines · coin ⇄ stock converter · one click to buy.
</p>

<p align="center">
  <img src="docs/panel.png" width="372" alt="The Crypto → Wall Street panel: a searchable board of tokenized stocks with prices, 24h change and sparklines" />
</p>

## What it does

- **The whole board, live.** Discovers every tokenized stock, ETF and commodity from the public SODAX API: Tesla, Nvidia, Apple, SPY, QQQ, gold, silver and the rest. Nothing is hardcoded; new listings appear on the next refresh.
- **By network.** Chips filter to Robinhood Chain, Solana, Sonic, Hedera, Stellar, XRP Ledger or Ethereum, with a count on each. Search matches ticker or company.
- **Sparklines.** 24 hours of hourly closes from the SODAX oracle candles, green when the day is up and rust when it's down.
- **Detail view.** Price, change, a larger chart, and every chain the stock trades on with a **Buy ↗** that opens the [web swapper](https://crypto-to-wallstreet.vercel.app) pre-filled for that chain.
- **Pin to menu bar.** The pinned ticker's price sits in your menu bar (`TSLA $356.39`).
- **Convert.** Any major coin ⇄ any stock, both directions, at oracle prices.

Read-only and keyless: the widget makes public GET requests to `api.sodax.com` and nothing else. Swapping happens in the web app with your own wallet.

## Install

**Download:** grab `CryptoWallStreet-macOS.zip` from the latest release, unzip, drag `Crypto → Wall Street.app` to Applications. It is ad-hoc signed, so the first launch is right-click → **Open**.

**Build from source** (Command Line Tools are enough, no Xcode):

```bash
git clone https://github.com/hazy2go/crypto-to-wallstreet-mac.git
cd crypto-to-wallstreet-mac
./bundle.sh                       # → dist/Crypto → Wall Street.app + dist/CryptoWallStreet-macOS.zip
open "dist/Crypto → Wall Street.app"
```

For a quick dev loop, `swift run`. To regenerate the README screenshot from live data: `.build/debug/CryptoWallStreet --snapshot docs/panel.png`.

Launch at login: System Settings → General → Login Items → add the app. It has no Dock icon; quit from the `…` menu in the panel footer.

## How it finds the stocks

1. `GET /v1/swaps/tokens` lists every swappable token per chain. A token is a stock when the API marks it `isRwa`.
2. The same instrument on different chains (`TSLAx` on Solana, `TSLA` on Robinhood Chain, Sonic, Hedera, Stellar, XRP) is grouped under one ticker. Each listing carries a `hubAsset`, its representation on the Sonic hub, so one oracle row (`/v1/intent/oracle`, chain 146) prices the instrument everywhere.
3. `/v1/be/oracle/markets` names the candle symbol; `/v1/be/oracle/candles` returns the 24h series.
4. Chain names come from `/v1/be/config/spoke/all-chains-configs`.

Prices refresh every 60 s, candles every 10 min, the catalog every 30 min.

## Layout

| File | Purpose |
| --- | --- |
| `Catalog.swift` | brand palette, API endpoints, swapper URL, refresh cadence |
| `Models.swift` | API types, `Stock` / `Listing`, `StockDetector` |
| `MarketStore.swift` | catalog + oracle + candle loading, grouping, pricing |
| `ContentView.swift` | the panel: board, detail, converter, footer |
| `Sparkline.swift` | sparkline shape and the app mark |
| `App.swift` | `MenuBarExtra` scene, pinned-price label, `--snapshot` |
| `bundle.sh` | release build, `.app` packaging, icon, ad-hoc sign, zip |

Note: the panel uses `ObservableObject` state instead of `@State`, because the SwiftUI macro plugin ships with Xcode, not the Command Line Tools.

Tokenized stocks track, but are not, the underlying shares. Oracle prices can differ from the quote you get at swap time. Not investment advice.

<p align="center"><sub>Built on <a href="https://sodax.com"><b>SODAX</b></a>.</sub></p>
