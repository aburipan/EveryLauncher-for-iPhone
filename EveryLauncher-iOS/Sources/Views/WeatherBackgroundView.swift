import SwiftUI

struct WeatherBackgroundView: View {
    let condition: WeatherCondition
    let hour: Int

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                drawSky(context: &context, size: size)
                drawCelestial(context: &context, size: size, time: t)
                drawClouds(context: &context, size: size, time: t)
                drawPrecipitation(context: &context, size: size, time: t)
                drawScrim(context: &context, size: size)
            }
        }
        .ignoresSafeArea()
    }

    private var skyColors: [Color] {
        let isNight = hour < 5 || hour >= 19
        let isDawn = hour >= 5 && hour < 7
        let isDusk = hour >= 17 && hour < 19

        switch condition {
        case .rain, .drizzle, .storm:
            return isNight
                ? [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.12, green: 0.16, blue: 0.25)]
                : [Color(red: 0.22, green: 0.29, blue: 0.39), Color(red: 0.36, green: 0.44, blue: 0.54)]
        case .snow:
            return isNight
                ? [Color(red: 0.11, green: 0.15, blue: 0.24), Color(red: 0.20, green: 0.26, blue: 0.36)]
                : [Color(red: 0.55, green: 0.64, blue: 0.74), Color(red: 0.74, green: 0.80, blue: 0.87)]
        case .cloudy, .fog:
            return isNight
                ? [Color(red: 0.08, green: 0.11, blue: 0.19), Color(red: 0.16, green: 0.21, blue: 0.30)]
                : [Color(red: 0.36, green: 0.45, blue: 0.56), Color(red: 0.54, green: 0.62, blue: 0.71)]
        case .clear, .partlyCloudy:
            if isDawn {
                return [Color(red: 0.19, green: 0.27, blue: 0.48), Color(red: 0.86, green: 0.55, blue: 0.44)]
            } else if isDusk {
                return [Color(red: 0.17, green: 0.20, blue: 0.42), Color(red: 0.84, green: 0.44, blue: 0.33)]
            } else if isNight {
                return [Color(red: 0.03, green: 0.06, blue: 0.14), Color(red: 0.09, green: 0.15, blue: 0.28)]
            } else {
                return [Color(red: 0.12, green: 0.44, blue: 0.78), Color(red: 0.38, green: 0.68, blue: 0.92)]
            }
        }
    }

    private func drawSky(context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let gradient = Gradient(colors: skyColors)
        context.fill(
            Path(rect),
            with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
        )
    }

    private func drawCelestial(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let isNight = hour < 5 || hour >= 19
        if isNight {
            for i in 0..<45 {
                let x = CGFloat((i * 73) % 100) / 100.0 * size.width
                let y = CGFloat((i * 41) % 60) / 100.0 * size.height
                let twinkle = 0.35 + 0.65 * abs(sin(time * 1.4 + Double(i)))
                let r: CGFloat = (i % 4 == 0) ? 2.0 : 1.2
                let starRect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: starRect), with: .color(.white.opacity(twinkle)))
            }

            let cycle = time.truncatingRemainder(dividingBy: 9.0)
            if cycle < 1.1 {
                let progress = CGFloat(cycle / 1.1)
                let startX = size.width * 0.75 - progress * size.width * 0.35
                let startY = size.height * 0.12 + progress * size.height * 0.18
                var shoot = Path()
                shoot.move(to: CGPoint(x: startX, y: startY))
                shoot.addLine(to: CGPoint(x: startX + 45, y: startY - 22))
                context.stroke(shoot, with: .color(.white.opacity(Double(1.0 - progress) * 0.85)), lineWidth: 1.8)
            }

            if condition == .clear || condition == .partlyCloudy {
                let moonCenter = CGPoint(x: size.width * 0.82, y: size.height * 0.18)
                let glowRect = CGRect(x: moonCenter.x - 65, y: moonCenter.y - 65, width: 130, height: 130)
                context.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [.white.opacity(0.28), .clear]),
                        center: moonCenter,
                        startRadius: 8,
                        endRadius: 65
                    )
                )
                let moonRect = CGRect(x: moonCenter.x - 18, y: moonCenter.y - 18, width: 36, height: 36)
                context.fill(Path(ellipseIn: moonRect), with: .color(Color(red: 0.96, green: 0.96, blue: 0.90)))
            }
        } else if condition == .clear || condition == .partlyCloudy {
            let sunCenter = CGPoint(x: size.width * 0.82, y: size.height * 0.18)
            let glowRect = CGRect(x: sunCenter.x - 130, y: sunCenter.y - 130, width: 260, height: 260)
            context.fill(
                Path(ellipseIn: glowRect),
                with: .radialGradient(
                    Gradient(colors: [Color.yellow.opacity(0.35), .clear]),
                    center: sunCenter,
                    startRadius: 10,
                    endRadius: 130
                )
            )
        }
    }

    private func drawClouds(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count: Int
        let opacity: Double
        switch condition {
        case .clear: count = 0; opacity = 0
        case .partlyCloudy: count = 3; opacity = 0.22
        case .cloudy, .fog: count = 6; opacity = 0.34
        case .rain, .drizzle, .snow, .storm: count = 7; opacity = 0.38
        }

        for i in 0..<count {
            let speed = 10.0 + Double(i % 3) * 6.0
            let span = size.width + 260
            let rawX = (Double(i) * 190.0 + time * speed).truncatingRemainder(dividingBy: span)
            let x = CGFloat(rawX) - 130
            let y = size.height * (0.10 + CGFloat(i % 4) * 0.08)

            for p in 0..<4 {
                let px = x + CGFloat(p) * 38
                let py = y + (p % 2 == 0 ? 0 : -10)
                let r: CGFloat = (p == 1 || p == 2) ? 46 : 34
                let rect = CGRect(x: px - r, y: py - r, width: r * 2, height: r * 1.4)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
            }
        }
    }

    private func drawPrecipitation(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        switch condition {
        case .rain, .drizzle, .storm:
            let dropCount = condition == .drizzle ? 45 : 95
            for i in 0..<dropCount {
                let speed = condition == .drizzle ? 420.0 : 680.0
                let xBase = CGFloat((i * 53) % 100) / 100.0 * (size.width + 80)
                let yOffset = CGFloat((time * speed + Double(i * 37)).truncatingRemainder(dividingBy: Double(size.height + 40)))
                let x = xBase - yOffset * 0.14
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: yOffset - 16))
                drop.addLine(to: CGPoint(x: x - 3, y: yOffset))
                context.stroke(drop, with: .color(.white.opacity(0.38)), lineWidth: 1.3)
            }

            if condition == .storm {
                let boltCycle = time.truncatingRemainder(dividingBy: 5.5)
                if boltCycle < 0.16 {
                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.25)))
                }
            }

        case .snow:
            for i in 0..<65 {
                let speed = 55.0 + Double(i % 4) * 20.0
                let y = CGFloat((time * speed + Double(i * 29)).truncatingRemainder(dividingBy: Double(size.height + 20)))
                let drift = CGFloat(sin(time * 1.6 + Double(i)) * 18.0)
                let x = CGFloat((i * 61) % 100) / 100.0 * size.width + drift
                let r: CGFloat = (i % 3 == 0) ? 3.2 : 2.0
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.75)))
            }

        default:
            break
        }
    }

    private func drawScrim(context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        context.fill(
            Path(rect),
            with: .linearGradient(
                Gradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.28)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
    }
}
