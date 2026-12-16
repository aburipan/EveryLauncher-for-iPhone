import SwiftUI

struct WeatherBackgroundView: View {
    let condition: WeatherCondition
    let hour: Int
    var weather: WeatherData? = nil
    var now: Date = Date()

    private enum SkyPhase {
        case night
        case dawn
        case day
        case dusk
    }

    private struct CloudLayerSpec {
        let count: Int
        let yBase: CGFloat
        let scale: CGFloat
        let baseSpeed: Double
        let blurRadius: CGFloat
        let alpha: Double
    }

    /// 日の出・日の入り時刻（取得できない場合は時間帯）から空のフェーズと太陽の進行度(0.0〜1.0)を算出
    private var solarState: (phase: SkyPhase, sunProgress: Double, horizonGlow: Double) {
        if let w = weather, let sunrise = w.sunrise, let sunset = w.sunset, sunset > sunrise {
            let twilightWindow: TimeInterval = 38.0 * 60.0
            let t = now.timeIntervalSince1970
            let sr = sunrise.timeIntervalSince1970
            let ss = sunset.timeIntervalSince1970
            let progress = max(0.0, min(1.0, (t - sr) / (ss - sr)))

            if abs(t - sr) <= twilightWindow {
                let glow = 1.0 - abs(t - sr) / twilightWindow
                return (.dawn, progress, glow)
            } else if abs(t - ss) <= twilightWindow {
                let glow = 1.0 - abs(t - ss) / twilightWindow
                return (.dusk, progress, glow)
            } else if t > sr && t < ss {
                return (.day, progress, 0.0)
            } else {
                return (.night, 0.5, 0.0)
            }
        }

        let cal = Calendar.current
        let minute = cal.component(.minute, from: now)
        let exactHour = Double(hour) + Double(minute) / 60.0

        if exactHour >= 4.75 && exactHour < 6.75 {
            let glow = 1.0 - abs(exactHour - 5.75)
            return (.dawn, max(0.0, (exactHour - 5.5) / 13.0), max(0.2, glow))
        } else if exactHour >= 16.75 && exactHour < 18.75 {
            let glow = 1.0 - abs(exactHour - 17.75)
            return (.dusk, min(1.0, (exactHour - 5.5) / 13.0), max(0.2, glow))
        } else if exactHour >= 6.75 && exactHour < 16.75 {
            let progress = (exactHour - 5.5) / 13.0
            return (.day, max(0.05, min(0.95, progress)), 0.0)
        } else {
            return (.night, 0.5, 0.0)
        }
    }

    private var effectiveCloudCover: Double {
        if let cover = weather?.cloudCover {
            return Double(min(max(cover, 0), 100)) / 100.0
        }
        switch condition {
        case .clear: return 0.06
        case .partlyCloudy: return 0.38
        case .cloudy, .fog: return 0.85
        case .drizzle, .rain, .snow, .storm: return 0.96
        }
    }

    /// 風向と風速から水平方向のドリフト係数を算出（-1.0〜+1.0）
    private var windVector: (speedFactor: Double, directionSign: Double) {
        let speed = weather?.windSpeed ?? 8.0
        let normalizedSpeed = min(max(speed / 28.0, 0.25), 2.4)
        let deg = weather?.windDirection ?? 220.0
        let rad = deg * Double.pi / 180.0
        let sign = sin(rad) >= 0.0 ? -1.0 : 1.0
        return (normalizedSpeed, sign)
    }

    private var skyGradientColors: [Color] {
        let phase = solarState.phase

        switch condition {
        case .storm:
            return phase == .night
                ? [Color(red: 0.03, green: 0.05, blue: 0.09), Color(red: 0.08, green: 0.11, blue: 0.17), Color(red: 0.12, green: 0.15, blue: 0.22)]
                : [Color(red: 0.12, green: 0.16, blue: 0.23), Color(red: 0.20, green: 0.25, blue: 0.33), Color(red: 0.26, green: 0.31, blue: 0.39)]

        case .rain, .drizzle:
            return phase == .night
                ? [Color(red: 0.04, green: 0.07, blue: 0.13), Color(red: 0.09, green: 0.13, blue: 0.21), Color(red: 0.14, green: 0.19, blue: 0.28)]
                : [Color(red: 0.18, green: 0.25, blue: 0.35), Color(red: 0.28, green: 0.36, blue: 0.47), Color(red: 0.38, green: 0.46, blue: 0.56)]

        case .snow:
            return phase == .night
                ? [Color(red: 0.08, green: 0.12, blue: 0.20), Color(red: 0.15, green: 0.20, blue: 0.30), Color(red: 0.22, green: 0.28, blue: 0.38)]
                : [Color(red: 0.44, green: 0.53, blue: 0.64), Color(red: 0.60, green: 0.68, blue: 0.78), Color(red: 0.74, green: 0.80, blue: 0.87)]

        case .cloudy, .fog:
            switch phase {
            case .night:
                return [Color(red: 0.06, green: 0.09, blue: 0.16), Color(red: 0.12, green: 0.16, blue: 0.25), Color(red: 0.18, green: 0.23, blue: 0.32)]
            case .dawn, .dusk:
                return [Color(red: 0.24, green: 0.28, blue: 0.38), Color(red: 0.48, green: 0.44, blue: 0.48), Color(red: 0.64, green: 0.52, blue: 0.48)]
            case .day:
                return [Color(red: 0.29, green: 0.38, blue: 0.49), Color(red: 0.43, green: 0.52, blue: 0.62), Color(red: 0.56, green: 0.64, blue: 0.73)]
            }

        case .clear, .partlyCloudy:
            switch phase {
            case .dawn:
                return [
                    Color(red: 0.11, green: 0.21, blue: 0.44),
                    Color(red: 0.36, green: 0.45, blue: 0.66),
                    Color(red: 0.84, green: 0.52, blue: 0.42),
                    Color(red: 0.96, green: 0.74, blue: 0.50)
                ]
            case .dusk:
                return [
                    Color(red: 0.09, green: 0.14, blue: 0.34),
                    Color(red: 0.34, green: 0.28, blue: 0.52),
                    Color(red: 0.78, green: 0.38, blue: 0.34),
                    Color(red: 0.94, green: 0.60, blue: 0.36)
                ]
            case .night:
                return [
                    Color(red: 0.02, green: 0.04, blue: 0.10),
                    Color(red: 0.05, green: 0.09, blue: 0.20),
                    Color(red: 0.10, green: 0.17, blue: 0.31)
                ]
            case .day:
                return [
                    Color(red: 0.08, green: 0.36, blue: 0.72),
                    Color(red: 0.22, green: 0.54, blue: 0.86),
                    Color(red: 0.46, green: 0.74, blue: 0.95)
                ]
            }
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                drawSky(context: &context, size: size)
                drawCelestialAndAtmosphere(context: &context, size: size, time: t)
                drawClouds(context: &context, size: size, time: t)
                drawPrecipitationAndLightning(context: &context, size: size, time: t)
                drawFogLayers(context: &context, size: size, time: t)
                drawScrim(context: &context, size: size)
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - 1. Sky & Horizon Atmospheric Scattering
    private func drawSky(context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let skyGradient = Gradient(colors: skyGradientColors)
        context.fill(
            Path(rect),
            with: .linearGradient(
                skyGradient,
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )

        let state = solarState
        guard (condition == .clear || condition == .partlyCloudy),
              (state.phase == .dawn || state.phase == .dusk) else {
            return
        }

        let xFactor: CGFloat = state.phase == .dawn ? 0.25 : 0.75
        let horizonCenter = CGPoint(x: size.width * xFactor, y: size.height * 0.88)
        let radius: CGFloat = max(size.width, size.height) * 0.75
        let glowRect = CGRect(
            x: horizonCenter.x - radius,
            y: horizonCenter.y - radius,
            width: radius * 2.0,
            height: radius * 2.0
        )
        let glowStrength = max(0.35, state.horizonGlow)
        let glowColors: [Color] = [
            Color(red: 1.0, green: 0.72, blue: 0.42).opacity(0.38 * glowStrength),
            Color(red: 0.95, green: 0.42, blue: 0.36).opacity(0.16 * glowStrength),
            Color.clear
        ]
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: glowColors),
                center: horizonCenter,
                startRadius: 10,
                endRadius: radius
            )
        )
    }

    // MARK: - 2. Sun Trajectory, God Rays, Moon Phase & Stars
    private func drawCelestialAndAtmosphere(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let state = solarState
        let visibility = max(0.0, 1.0 - effectiveCloudCover * 0.92)

        if state.phase == .night {
            drawNightSky(context: &context, size: size, time: time, visibility: visibility)
        } else {
            drawSunAndRays(context: &context, size: size, time: time, state: state, visibility: visibility)
        }
    }

    private func drawSunAndRays(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        state: (phase: SkyPhase, sunProgress: Double, horizonGlow: Double),
        visibility: Double
    ) {
        guard visibility > 0.05 else { return }

        let p: Double = state.sunProgress
        let arcHeight: Double = sin(p * Double.pi)
        let sunX: CGFloat = size.width * CGFloat(0.14 + 0.72 * p)
        let sunY: CGFloat = size.height * CGFloat(0.46 - 0.32 * arcHeight)
        let sunCenter = CGPoint(x: sunX, y: sunY)

        let isLowSun = (state.phase == .dawn || state.phase == .dusk || arcHeight < 0.32)
        let coreColor = isLowSun
            ? Color(red: 1.0, green: 0.88, blue: 0.66)
            : Color(red: 1.0, green: 0.98, blue: 0.92)
        let coronaColor = isLowSun
            ? Color(red: 1.0, green: 0.62, blue: 0.30)
            : Color(red: 1.0, green: 0.92, blue: 0.68)

        // 外側コロナ（大気の広がり）
        let outerR: CGFloat = max(size.width, size.height) * 0.42
        let coronaRect = CGRect(
            x: sunCenter.x - outerR,
            y: sunCenter.y - outerR,
            width: outerR * 2.0,
            height: outerR * 2.0
        )
        let coronaGradient = Gradient(colors: [
            coronaColor.opacity(0.34 * visibility),
            coronaColor.opacity(0.11 * visibility),
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: coronaRect),
            with: .radialGradient(
                coronaGradient,
                center: sunCenter,
                startRadius: 12,
                endRadius: outerR
            )
        )

        // 淡い太陽光線（ゴッドレイ）
        let rayLen: CGFloat = size.height * 0.72
        context.drawLayer { layerCtx in
            layerCtx.addFilter(.blur(radius: 16))
            for i in 0..<5 {
                let idx = Double(i)
                let angleBase: Double = (Double.pi * 0.28) + idx * 0.22 + sin(time * 0.18 + idx) * 0.03
                drawSingleGodRay(
                    in: &layerCtx,
                    sunCenter: sunCenter,
                    angleBase: angleBase,
                    rayLen: rayLen,
                    coreColor: coreColor,
                    visibility: visibility
                )
            }
        }

        // 太陽本体
        let sunR: CGFloat = isLowSun ? 24.0 : 20.0
        let sunRect = CGRect(
            x: sunCenter.x - sunR,
            y: sunCenter.y - sunR,
            width: sunR * 2.0,
            height: sunR * 2.0
        )
        let sunBodyGradient = Gradient(colors: [
            Color.white.opacity(0.95 * visibility),
            coreColor.opacity(0.75 * visibility),
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: sunRect),
            with: .radialGradient(
                sunBodyGradient,
                center: sunCenter,
                startRadius: 2,
                endRadius: sunR
            )
        )
    }

    private func drawSingleGodRay(
        in layerCtx: inout GraphicsContext,
        sunCenter: CGPoint,
        angleBase: Double,
        rayLen: CGFloat,
        coreColor: Color,
        visibility: Double
    ) {
        let spread: Double = 0.065
        let leftAngle = angleBase - spread
        let rightAngle = angleBase + spread

        let leftPoint = CGPoint(
            x: sunCenter.x + CGFloat(cos(leftAngle)) * rayLen,
            y: sunCenter.y + CGFloat(sin(leftAngle)) * rayLen
        )
        let rightPoint = CGPoint(
            x: sunCenter.x + CGFloat(cos(rightAngle)) * rayLen,
            y: sunCenter.y + CGFloat(sin(rightAngle)) * rayLen
        )
        let endPoint = CGPoint(
            x: sunCenter.x + CGFloat(cos(angleBase)) * rayLen,
            y: sunCenter.y + CGFloat(sin(angleBase)) * rayLen
        )

        var ray = Path()
        ray.move(to: sunCenter)
        ray.addLine(to: leftPoint)
        ray.addLine(to: rightPoint)
        ray.closeSubpath()

        let rayGradient = Gradient(colors: [
            coreColor.opacity(0.12 * visibility),
            Color.clear
        ])
        layerCtx.fill(
            ray,
            with: .linearGradient(
                rayGradient,
                startPoint: sunCenter,
                endPoint: endPoint
            )
        )
    }

    private func drawNightSky(context: inout GraphicsContext, size: CGSize, time: TimeInterval, visibility: Double) {
        guard visibility > 0.05 else { return }

        // 淡い天の川の帯
        let milkyColor = Color(red: 0.55, green: 0.68, blue: 0.95).opacity(0.11 * visibility)
        context.drawLayer { milkyCtx in
            milkyCtx.addFilter(.blur(radius: 36))
            var band = Path()
            band.move(to: CGPoint(x: -40, y: size.height * 0.42))
            band.addLine(to: CGPoint(x: size.width + 40, y: size.height * 0.08))
            milkyCtx.stroke(band, with: .color(milkyColor), lineWidth: 95)
        }

        // 瞬く星空
        for i in 0..<75 {
            drawStar(context: &context, index: i, size: size, time: time, visibility: visibility)
        }

        // 流れ星
        let cycle = time.truncatingRemainder(dividingBy: 8.5)
        if cycle < 1.05 {
            let progress = CGFloat(cycle / 1.05)
            let startX = size.width * 0.78 - progress * size.width * 0.38
            let startY = size.height * 0.11 + progress * size.height * 0.20
            let startPt = CGPoint(x: startX, y: startY)
            let endPt = CGPoint(x: startX + 54, y: startY - 28)

            var shoot = Path()
            shoot.move(to: startPt)
            shoot.addLine(to: endPt)

            let shootAlpha = Double(1.0 - progress) * 0.9 * visibility
            let shootGradient = Gradient(colors: [Color.white.opacity(shootAlpha), Color.clear])
            context.stroke(
                shoot,
                with: .linearGradient(shootGradient, startPoint: startPt, endPoint: endPt),
                lineWidth: 1.8
            )
        }

        // 月齢に応じたリアルな月（地球照＋明暗境界）
        drawMoon(context: &context, size: size, visibility: visibility)
    }

    private func drawStar(
        context: inout GraphicsContext,
        index i: Int,
        size: CGSize,
        time: TimeInterval,
        visibility: Double
    ) {
        let x = CGFloat((i * 89 + 17) % 1000) / 1000.0 * size.width
        let y = CGFloat((i * 53 + 29) % 680) / 1000.0 * size.height
        let speed = 0.9 + Double(i % 5) * 0.35
        let twinkle = (0.30 + 0.70 * abs(sin(time * speed + Double(i) * 1.7))) * visibility
        let r: CGFloat = (i % 7 == 0) ? 2.1 : ((i % 3 == 0) ? 1.4 : 0.95)
        let starColor: Color
        if i % 9 == 0 {
            starColor = Color(red: 0.82, green: 0.90, blue: 1.0)
        } else if i % 11 == 0 {
            starColor = Color(red: 1.0, green: 0.94, blue: 0.82)
        } else {
            starColor = .white
        }

        let rect = CGRect(x: x - r, y: y - r, width: r * 2.0, height: r * 2.0)
        context.fill(Path(ellipseIn: rect), with: .color(starColor.opacity(twinkle)))
    }

    private func drawMoon(context: inout GraphicsContext, size: CGSize, visibility: Double) {
        let moonCenter = CGPoint(x: size.width * 0.80, y: size.height * 0.17)
        let moonRadius: CGFloat = 19.0
        let phase = moonPhaseFraction(date: now)
        let illumination = 1.0 - abs(phase - 0.5) * 2.0

        // 月光ハロー
        let glowR: CGFloat = 85.0
        let glowRect = CGRect(
            x: moonCenter.x - glowR,
            y: moonCenter.y - glowR,
            width: glowR * 2.0,
            height: glowR * 2.0
        )
        let haloGradient = Gradient(colors: [
            Color(red: 0.86, green: 0.92, blue: 1.0).opacity(0.28 * illumination * visibility),
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(haloGradient, center: moonCenter, startRadius: 8, endRadius: glowR)
        )

        // 地球照
        let moonRect = CGRect(
            x: moonCenter.x - moonRadius,
            y: moonCenter.y - moonRadius,
            width: moonRadius * 2.0,
            height: moonRadius * 2.0
        )
        let earthshineColor = Color(red: 0.72, green: 0.78, blue: 0.90).opacity(0.16 * visibility)
        context.fill(Path(ellipseIn: moonRect), with: .color(earthshineColor))

        // 照らされた月面
        if illumination > 0.04 {
            let offset = CGFloat((0.5 - phase) * 2.0) * moonRadius * 1.45
            let litRect = CGRect(
                x: moonCenter.x - moonRadius + offset,
                y: moonCenter.y - moonRadius,
                width: moonRadius * 2.0,
                height: moonRadius * 2.0
            )
            let litColor = Color(red: 0.97, green: 0.96, blue: 0.90).opacity(0.92 * visibility)
            context.drawLayer { moonCtx in
                moonCtx.clip(to: Path(ellipseIn: moonRect))
                moonCtx.fill(Path(ellipseIn: litRect), with: .color(litColor))
            }
        }
    }

    private func moonPhaseFraction(date: Date) -> Double {
        let synodicMonth = 29.530588853 * 86400.0
        let elapsed = date.timeIntervalSince1970 - 947182440.0
        let mod = elapsed.truncatingRemainder(dividingBy: synodicMonth)
        return (mod < 0 ? mod + synodicMonth : mod) / synodicMonth
    }

    // MARK: - 3. Multi-Layer Volumetric Clouds
    private func drawClouds(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cover = effectiveCloudCover
        guard cover > 0.04 else { return }

        let phase = solarState.phase
        let wind = windVector

        let layers: [CloudLayerSpec] = [
            CloudLayerSpec(
                count: max(2, Int(round(cover * 5.0))),
                yBase: 0.08,
                scale: 0.72,
                baseSpeed: 6.0,
                blurRadius: 18,
                alpha: 0.22 * min(1.0, cover * 1.4)
            ),
            CloudLayerSpec(
                count: max(1, Int(round(cover * 6.0))),
                yBase: 0.16,
                scale: 1.0,
                baseSpeed: 11.5,
                blurRadius: 14,
                alpha: 0.34 * min(1.0, cover * 1.2)
            ),
            CloudLayerSpec(
                count: cover > 0.45 ? Int(round(cover * 5.0)) : 0,
                yBase: 0.25,
                scale: 1.28,
                baseSpeed: 17.0,
                blurRadius: 20,
                alpha: 0.40 * cover
            )
        ]

        let topTint: Color
        let shadowTint: Color
        switch (condition, phase) {
        case (.storm, _):
            topTint = Color(red: 0.34, green: 0.39, blue: 0.48)
            shadowTint = Color(red: 0.14, green: 0.17, blue: 0.24)
        case (.rain, _), (.drizzle, _):
            topTint = Color(red: 0.56, green: 0.62, blue: 0.70)
            shadowTint = Color(red: 0.25, green: 0.30, blue: 0.38)
        case (_, .dawn), (_, .dusk):
            topTint = Color(red: 1.0, green: 0.78, blue: 0.64)
            shadowTint = Color(red: 0.42, green: 0.34, blue: 0.46)
        case (_, .night):
            topTint = Color(red: 0.28, green: 0.35, blue: 0.48)
            shadowTint = Color(red: 0.10, green: 0.14, blue: 0.22)
        default:
            topTint = Color.white
            shadowTint = Color(red: 0.64, green: 0.73, blue: 0.84)
        }

        for (layerIdx, layer) in layers.enumerated() {
            guard layer.count > 0 else { continue }
            context.drawLayer { cloudCtx in
                cloudCtx.addFilter(.blur(radius: layer.blurRadius))
                for i in 0..<layer.count {
                    drawSingleCloud(
                        in: &cloudCtx,
                        layer: layer,
                        layerIdx: layerIdx,
                        cloudIdx: i,
                        size: size,
                        time: time,
                        wind: wind,
                        topTint: topTint,
                        shadowTint: shadowTint
                    )
                }
            }
        }
    }

    private func drawSingleCloud(
        in cloudCtx: inout GraphicsContext,
        layer: CloudLayerSpec,
        layerIdx: Int,
        cloudIdx i: Int,
        size: CGSize,
        time: TimeInterval,
        wind: (speedFactor: Double, directionSign: Double),
        topTint: Color,
        shadowTint: Color
    ) {
        let seed = Double(layerIdx * 31 + i * 17)
        let span = Double(size.width) + 380.0
        let velocity = layer.baseSpeed * wind.speedFactor * wind.directionSign
        let raw = (seed * 143.0 + time * velocity).truncatingRemainder(dividingBy: span)
        let wrapped = raw < 0 ? raw + span : raw
        let centerX = CGFloat(wrapped) - 190.0
        let yOffset = CGFloat((i * 3) % 4) * 0.045
        let centerY = size.height * (layer.yBase + yOffset)

        let shadowColor = shadowTint.opacity(layer.alpha * 0.85)
        for p in 0..<5 {
            let dx = CGFloat(p - 2) * 34.0 * layer.scale
            let dy = (8.0 + CGFloat(p % 2) * 4.0) * layer.scale
            let rx = (46.0 - CGFloat(abs(p - 2)) * 6.0) * layer.scale
            let ry = 24.0 * layer.scale
            let rect = CGRect(x: centerX + dx - rx, y: centerY + dy - ry, width: rx * 2.0, height: ry * 2.0)
            cloudCtx.fill(Path(ellipseIn: rect), with: .color(shadowColor))
        }

        let topColor = topTint.opacity(layer.alpha)
        for p in 0..<5 {
            let dx = CGFloat(p - 2) * 32.0 * layer.scale
            let peak: CGFloat = (p == 2) ? 10.0 : CGFloat(p % 2) * 5.0
            let dy = (-6.0 - peak) * layer.scale
            let rx = (44.0 - CGFloat(abs(p - 2)) * 6.0) * layer.scale
            let ry = 26.0 * layer.scale
            let rect = CGRect(x: centerX + dx - rx, y: centerY + dy - ry, width: rx * 2.0, height: ry * 2.0)
            cloudCtx.fill(Path(ellipseIn: rect), with: .color(topColor))
        }
    }

    // MARK: - 4. 3D Depth Precipitation & Realistic Lightning
    private func drawPrecipitationAndLightning(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let wind = windVector

        switch condition {
        case .drizzle, .rain, .storm:
            let baseDrops = condition == .drizzle ? 55 : (condition == .storm ? 140 : 105)
            let baseSpeed = condition == .drizzle ? 420.0 : (condition == .storm ? 840.0 : 690.0)
            let slantFactor = condition == .storm ? 0.24 : 0.14
            let slant = CGFloat(wind.speedFactor * wind.directionSign * slantFactor)

            for i in 0..<baseDrops {
                drawRainDrop(
                    context: &context,
                    index: i,
                    baseSpeed: baseSpeed,
                    slant: slant,
                    windSpeedFactor: wind.speedFactor,
                    size: size,
                    time: time
                )
            }

            if condition == .storm {
                drawLightningIfNeeded(context: &context, size: size, time: time)
            }

        case .snow:
            for i in 0..<85 {
                drawSnowflake(
                    context: &context,
                    index: i,
                    wind: wind,
                    size: size,
                    time: time
                )
            }

        default:
            break
        }
    }

    private func drawRainDrop(
        context: inout GraphicsContext,
        index i: Int,
        baseSpeed: Double,
        slant: CGFloat,
        windSpeedFactor: Double,
        size: CGSize,
        time: TimeInterval
    ) {
        let depthTier = i % 3
        let tierDouble = Double(depthTier)
        let tierCG = CGFloat(depthTier)

        let speed = baseSpeed * (0.72 + tierDouble * 0.26) * max(0.8, windSpeedFactor * 0.7)
        let length: CGFloat = 11.0 + tierCG * 7.0
        let width: CGFloat = 0.8 + tierCG * 0.45
        let opacity = 0.18 + tierDouble * 0.13

        let xNorm = CGFloat((i * 79 + depthTier * 31) % 1000) / 1000.0
        let xSeed = xNorm * (size.width + 160.0) - 80.0
        let ySpan = Double(size.height) + 60.0
        let y = CGFloat((time * speed + Double(i * 47)).truncatingRemainder(dividingBy: ySpan)) - 30.0
        let x = xSeed + y * slant

        var drop = Path()
        drop.move(to: CGPoint(x: x, y: y - length))
        drop.addLine(to: CGPoint(x: x + length * slant, y: y))
        context.stroke(drop, with: .color(Color.white.opacity(opacity)), lineWidth: width)
    }

    private func drawLightningIfNeeded(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let boltCycle = time.truncatingRemainder(dividingBy: 5.8)
        guard boltCycle < 0.24 else { return }

        let flashIntensity: Double
        if boltCycle < 0.08 {
            flashIntensity = 0.34
        } else if boltCycle > 0.14 && boltCycle < 0.20 {
            flashIntensity = 0.24
        } else {
            flashIntensity = 0.06
        }

        let flashCenter = CGPoint(x: size.width * 0.62, y: size.height * 0.22)
        let flashR = max(size.width, size.height) * 0.75
        let flashRect = CGRect(
            x: flashCenter.x - flashR,
            y: flashCenter.y - flashR,
            width: flashR * 2.0,
            height: flashR * 2.0
        )
        let flashGradient = Gradient(colors: [
            Color(red: 0.86, green: 0.92, blue: 1.0).opacity(flashIntensity),
            Color.white.opacity(flashIntensity * 0.35),
            Color.clear
        ])
        context.fill(
            Path(ellipseIn: flashRect),
            with: .radialGradient(flashGradient, center: flashCenter, startRadius: 10, endRadius: flashR)
        )

        if boltCycle < 0.16 {
            var bolt = Path()
            var bx = size.width * 0.64
            var by = size.height * 0.12
            bolt.move(to: CGPoint(x: bx, y: by))
            let offsets: [(CGFloat, CGFloat)] = [(-18, 42), (14, 38), (-22, 46), (10, 44), (-14, 36)]
            for (dx, dy) in offsets {
                bx += dx
                by += dy
                bolt.addLine(to: CGPoint(x: bx, y: by))
            }
            context.stroke(bolt, with: .color(Color.white.opacity(0.85)), lineWidth: 2.0)
        }
    }

    private func drawSnowflake(
        context: inout GraphicsContext,
        index i: Int,
        wind: (speedFactor: Double, directionSign: Double),
        size: CGSize,
        time: TimeInterval
    ) {
        let depthTier = i % 3
        let tierDouble = Double(depthTier)
        let tierCG = CGFloat(depthTier)

        let speed = (38.0 + tierDouble * 24.0) * max(0.75, wind.speedFactor * 0.65)
        let ySpan = Double(size.height) + 30.0
        let y = CGFloat((time * speed + Double(i * 41)).truncatingRemainder(dividingBy: ySpan)) - 15.0

        let swayFreq = 1.1 + tierDouble * 0.4
        let swayAmp = 12.0 + tierDouble * 8.0
        let sway = CGFloat(sin(time * swayFreq + Double(i)) * swayAmp)

        let windDrift = y * CGFloat(wind.speedFactor * wind.directionSign * 0.18)
        let xNorm = CGFloat((i * 67 + depthTier * 23) % 1000) / 1000.0
        let baseX = xNorm * (size.width + 120.0) - 60.0
        let wrapWidth = size.width + 40.0
        let rawX = (baseX + sway + windDrift).truncatingRemainder(dividingBy: wrapWidth)
        let wrappedX = rawX < -20.0 ? rawX + wrapWidth : rawX

        let r: CGFloat = 1.6 + tierCG * 1.15
        let alpha = 0.42 + tierDouble * 0.20
        let rect = CGRect(x: wrappedX - r, y: y - r, width: r * 2.0, height: r * 2.0)
        context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
    }

    // MARK: - 5. Atmospheric Fog Layers
    private func drawFogLayers(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        guard condition == .fog else { return }

        let fogColor = Color.white.opacity(0.18)
        context.drawLayer { fogCtx in
            fogCtx.addFilter(.blur(radius: 32))
            for i in 0..<4 {
                let drift = CGFloat(sin(time * 0.22 + Double(i) * 1.5) * 45.0)
                let y = size.height * (0.45 + CGFloat(i) * 0.13)
                let rect = CGRect(x: -80.0 + drift, y: y, width: size.width + 160.0, height: 110.0)
                fogCtx.fill(Path(ellipseIn: rect), with: .color(fogColor))
            }
        }
    }

    // MARK: - 6. Readability Scrim
    private func drawScrim(context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        let scrimGradient = Gradient(colors: [
            Color.black.opacity(0.16),
            Color.clear,
            Color.black.opacity(0.28)
        ])
        context.fill(
            Path(rect),
            with: .linearGradient(
                scrimGradient,
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )
    }
}
