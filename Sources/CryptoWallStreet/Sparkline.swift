import SwiftUI

/// A close-price line. Green when the range ends higher than it started, rust when lower.
struct Sparkline: View {
  let values: [Double]
  var lineWidth: CGFloat = 1.3
  var fill = false

  var body: some View {
    GeometryReader { geo in
      if values.count >= 2, let lo = values.min(), let hi = values.max() {
        let span = max(hi - lo, .ulpOfOne)
        let up = (values.last ?? 0) >= (values.first ?? 0)
        let color: Color = up ? .up : .down
        let pts: [CGPoint] = values.enumerated().map { i, v in
          CGPoint(
            x: geo.size.width * CGFloat(i) / CGFloat(values.count - 1),
            y: (geo.size.height - 2) - CGFloat((v - lo) / span) * (geo.size.height - 4) + 1
          )
        }
        ZStack {
          if fill {
            Path { p in
              p.move(to: CGPoint(x: pts[0].x, y: geo.size.height))
              pts.forEach { p.addLine(to: $0) }
              p.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: geo.size.height))
              p.closeSubpath()
            }
            .fill(LinearGradient(colors: [color.opacity(0.16), color.opacity(0)], startPoint: .top, endPoint: .bottom))
          }
          Path { p in
            p.move(to: pts[0])
            pts.dropFirst().forEach { p.addLine(to: $0) }
          }
          .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
      } else {
        Rectangle().fill(Color.rule.opacity(0.5)).frame(height: 1).frame(maxHeight: .infinity)
      }
    }
  }
}

/// The brand mark: exchange facade with the orange coin rising behind it.
struct Mark: View {
  var size: CGFloat = 18
  var body: some View {
    Canvas { ctx, sz in
      let s = sz.width / 32
      ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 32 * s, height: 32 * s), cornerRadius: 6 * s), with: .color(.ink))
      ctx.fill(Path(ellipseIn: CGRect(x: 17.5 * s, y: 4.5 * s, width: 10 * s, height: 10 * s)), with: .color(.sodaxOrange))
      var roof = Path()
      roof.move(to: CGPoint(x: 5 * s, y: 13.2 * s))
      roof.addLine(to: CGPoint(x: 16 * s, y: 7 * s))
      roof.addLine(to: CGPoint(x: 27 * s, y: 13.2 * s))
      roof.addLine(to: CGPoint(x: 27 * s, y: 14.5 * s))
      roof.addLine(to: CGPoint(x: 5 * s, y: 14.5 * s))
      roof.closeSubpath()
      ctx.fill(roof, with: .color(.paper))
      for x in [7.2, 14.5, 21.8] {
        ctx.fill(Path(CGRect(x: x * s, y: 16 * s, width: 3 * s, height: 8 * s)), with: .color(.paper))
      }
      ctx.fill(Path(CGRect(x: 5 * s, y: 25 * s, width: 22 * s, height: 2.2 * s)), with: .color(.paper))
    }
    .frame(width: size, height: size)
  }
}
