//
//  ClaudeCodeLiveActivityView.swift
//  boringNotch
//

import SwiftUI

enum ClaudeCodeLiveActivityMetrics {
    static let panelSpacing: CGFloat = 8

    static func logoSize(closedNotchHeight: CGFloat) -> CGFloat {
        max(0, closedNotchHeight - 12)
    }

    static func leftPanelWidth(
        closedNotchHeight: CGFloat,
        dinoActive: Bool
    ) -> CGFloat {
        let size = logoSize(closedNotchHeight: closedNotchHeight)
        return dinoActive ? size * 3.5 : size
    }

    static func separatorWidth(closedNotchWidth: CGFloat) -> CGFloat {
        closedNotchWidth - cornerRadiusInsets.closed.top
    }

    static func rightPanelWidth(action: String) -> CGFloat {
        let textWidth = max(60, CGFloat(action.count) * 6)
        return textWidth + 28
    }

    static func centerOffset(
        closedNotchHeight: CGFloat,
        dinoActive: Bool,
        action: String
    ) -> CGFloat {
        let leftWidth = leftPanelWidth(
            closedNotchHeight: closedNotchHeight,
            dinoActive: dinoActive
        )
        let rightWidth = rightPanelWidth(action: action)

        return (rightWidth - leftWidth) / 2
    }

    static func activityWidth(
        closedNotchWidth: CGFloat,
        closedNotchHeight: CGFloat,
        dinoActive: Bool,
        action: String
    ) -> CGFloat {
        let leftWidth = leftPanelWidth(
            closedNotchHeight: closedNotchHeight,
            dinoActive: dinoActive
        )
        let rightWidth = rightPanelWidth(action: action)
        let separator = separatorWidth(closedNotchWidth: closedNotchWidth)

        return leftWidth + (2 * panelSpacing) + separator + rightWidth
    }
}

// MARK: - Scene components

private struct ClaudeDinoScene: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, cSize in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let cycle = 2.2
                let phase = t.truncatingRemainder(dividingBy: cycle)
                let W = cSize.width
                let H = cSize.height

                let groundY   = H * 0.88
                let logoH     = H * 0.58
                let logoW     = logoH
                let logoX     = W * 0.15

                // Jump: parabola during phase 1.15 → 1.95
                let jumpStart = 1.15, jumpEnd = 1.95
                let jumpMax   = H * 0.62
                var jumpOffset: CGFloat = 0
                if phase >= jumpStart && phase <= jumpEnd {
                    let u = CGFloat((phase - jumpStart) / (jumpEnd - jumpStart))
                    jumpOffset = -jumpMax * 4.0 * u * (1.0 - u)
                }
                let logoY = groundY - logoH + jumpOffset

                // Obstacle scrolls from right to left
                let obstW  = W * 0.065
                let obstH  = H * 0.32
                let obstX  = W * 1.08 - CGFloat(phase / cycle) * (W * 1.22)
                let obstY  = groundY - obstH
                let orange = Color(red: 0.89, green: 0.55, blue: 0.35)

                // Ground line
                var ground = Path()
                ground.move(to: CGPoint(x: 0, y: groundY))
                ground.addLine(to: CGPoint(x: W, y: groundY))
                ctx.stroke(ground, with: .color(.white.opacity(0.2)), lineWidth: 0.5)

                // Obstacle: trunk + left arm
                ctx.fill(Path(CGRect(x: obstX, y: obstY, width: obstW, height: obstH)),
                         with: .color(orange.opacity(0.9)))
                ctx.fill(Path(CGRect(x: obstX - obstW * 0.9, y: obstY + obstH * 0.2,
                                    width: obstW * 0.9, height: obstH * 0.22)),
                         with: .color(orange.opacity(0.9)))

                // Claude logo
                if let img = ctx.resolveSymbol(id: 0) {
                    ctx.draw(img, in: CGRect(x: logoX, y: logoY, width: logoW, height: logoH))
                }
            } symbols: {
                Image("claudecode")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.58, height: size * 0.58)
                    .tag(0)
            }
        }
        .frame(width: size * 3.5, height: size)
        .clipped()
    }
}

private struct ClaudePongScene: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, cSize in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let W = cSize.width
                let H = cSize.height

                // Logo ball — slow linear bouncing
                let bSpeed: Double = 38   // px/s, slow & linear
                let bvx: Double = bSpeed
                let bvy: Double = bSpeed * 0.65
                let logoSize: CGFloat = H * 0.52
                let margin = logoSize / 2

                // Fold = linear bounce (no easing, perfectly linear)
                func fold(_ v: Double, _ span: Double) -> Double {
                    let m = v.truncatingRemainder(dividingBy: span * 2)
                    return m < span ? m : span * 2 - m
                }
                let arenaW = Double(W - logoSize)
                let arenaH = Double(H - logoSize)
                let bx = CGFloat(fold(t * bvx, arenaW)) + margin
                let by = CGFloat(fold(t * bvy, arenaH)) + margin

                let paddleW: CGFloat = H * 0.055
                let paddleH: CGFloat = H * 0.40
                let paddleX_left: CGFloat = 2
                let paddleX_right: CGFloat = W - paddleW - 2

                // Left paddle tracks logo Y
                let leftPaddleY  = max(0, min(H - paddleH, by - paddleH / 2))
                // Right paddle (orange) tracks with slight offset
                let rightPaddleY = max(0, min(H - paddleH, CGFloat(fold(t * bvy * 0.80, Double(H - paddleH)))))

                let orange = Color(red: 0.89, green: 0.55, blue: 0.35)

                // Center dotted line
                let dots = 8
                for i in 0..<dots {
                    let dotY = CGFloat(i) / CGFloat(dots) * H + H / CGFloat(dots) / 2
                    ctx.fill(Path(ellipseIn: CGRect(x: W / 2 - 1.5, y: dotY - 2, width: 3, height: 4)),
                             with: .color(.white.opacity(0.15)))
                }

                // Right paddle (orange)
                var rPaddle = Path()
                rPaddle.addRoundedRect(in: CGRect(x: paddleX_right, y: rightPaddleY, width: paddleW, height: paddleH),
                                       cornerSize: CGSize(width: 2, height: 2))
                ctx.fill(rPaddle, with: .color(orange.opacity(0.85)))

                // Left paddle (white)
                var lPaddle = Path()
                lPaddle.addRoundedRect(in: CGRect(x: paddleX_left, y: leftPaddleY, width: paddleW, height: paddleH),
                                       cornerSize: CGSize(width: 2, height: 2))
                ctx.fill(lPaddle, with: .color(.white.opacity(0.5)))

                // Logo as ball
                if let img = ctx.resolveSymbol(id: 0) {
                    ctx.draw(img, in: CGRect(x: bx - logoSize / 2, y: by - logoSize / 2,
                                            width: logoSize, height: logoSize))
                }
            } symbols: {
                Image("claudecode")
                    .resizable()
                    .scaledToFit()
                    .tag(0)
            }
        }
        .frame(width: size * 3.5, height: size)
        .clipped()
    }
}

private struct ClaudeStarfieldScene: View {
    let size: CGFloat
    private let starCount = 18
    private let angles: [Double]
    private let speeds: [Double]
    private let offsets: [Double]

    init(size: CGFloat) {
        self.size = size
        var a = [Double](), s = [Double](), o = [Double]()
        var rng = SystemRandomNumberGenerator()
        for i in 0..<18 {
            a.append(Double(i) / 18.0 * .pi * 2 + Double.random(in: -0.1...0.1, using: &rng))
            s.append(Double.random(in: 0.4...0.9, using: &rng))
            o.append(Double.random(in: 0...1, using: &rng))
        }
        angles = a; speeds = s; offsets = o
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, cSize in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let cx = cSize.width / 2
                let cy = cSize.height / 2
                let maxR = min(cx, cy) * 0.96

                for i in 0..<starCount {
                    let phase = (t * speeds[i] + offsets[i]).truncatingRemainder(dividingBy: 1.0)
                    let r = CGFloat(phase) * maxR
                    let x = cx + r * CGFloat(cos(angles[i]))
                    let y = cy + r * CGFloat(sin(angles[i]))
                    let starR = CGFloat(phase) * 2.5 + 0.5
                    let alpha = min(1, phase * 2.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: x - starR, y: y - starR, width: starR * 2, height: starR * 2)),
                             with: .color(.white.opacity(alpha * 0.7)))
                }

                // Logo in center
                if let img = ctx.resolveSymbol(id: 0) {
                    let logoS = cSize.height * 0.55
                    ctx.draw(img, in: CGRect(x: cx - logoS / 2, y: cy - logoS / 2, width: logoS, height: logoS))
                }
            } symbols: {
                Image("claudecode")
                    .resizable()
                    .scaledToFit()
                    .tag(0)
            }
        }
        .frame(width: size, height: size)
    }
}

private struct ClaudeEscapeScene: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, cSize in
                let t  = timeline.date.timeIntervalSinceReferenceDate
                let W  = cSize.width
                let H  = cSize.height
                let cycleLen = 7.0
                let p  = t.truncatingRemainder(dividingBy: cycleLen) / cycleLen

                let logoS: CGFloat = H * 0.52
                let half  = logoS / 2
                let gY    = H - half - 3   // ground centre Y

                func lerp(_ a: CGFloat, _ b: CGFloat, _ u: CGFloat) -> CGFloat { a + (b - a) * u }
                func norm(_ v: Double, _ lo: Double, _ hi: Double) -> CGFloat {
                    CGFloat(max(0, min(1, (v - lo) / (hi - lo))))
                }

                let bob = CGFloat(sin(t * 9) * 1.6)

                var x: CGFloat = half
                var y: CGFloat = gY
                var rot: Double = 0
                var sx: CGFloat = 1
                var sy: CGFloat = 1

                if p < 0.33 {
                    // Walk right
                    let u = norm(p, 0, 0.33)
                    x = lerp(half, W - half - 4, u)
                    y = gY + bob
                } else if p < 0.48 {
                    // Scrabble up right wall
                    let u = norm(p, 0.33, 0.48)
                    x = W - half - 4
                    y = lerp(gY, gY - H * 0.38, u)
                    rot = Double(u) * 82
                } else if p < 0.64 {
                    // Slip + spin fall
                    let u = norm(p, 0.48, 0.64)
                    let uf = Double(u)
                    x = lerp(W - half - 4, W * 0.42, u)
                    let top = gY - H * 0.38
                    y = min(gY, top + CGFloat(uf * uf) * (gY - top) * 1.15)
                    rot = 82 + uf * 298
                } else if p < 0.70 {
                    // Land squash
                    let u = norm(p, 0.64, 0.70)
                    x = W * 0.42
                    y = gY
                    rot = 360
                    let sq = CGFloat(sin(Double(u) * .pi))
                    sx = 1 + sq * 0.38
                    sy = 1 - sq * 0.30
                } else {
                    // Walk left (mirrored)
                    let u = norm(p, 0.70, 1.0)
                    x = lerp(W * 0.42, half, u)
                    y = gY + bob
                    sx = -1
                }

                if let img = ctx.resolveSymbol(id: 0) {
                    var tCtx = ctx
                    tCtx.translateBy(x: x, y: y)
                    tCtx.rotate(by: .radians(rot * .pi / 180))
                    tCtx.scaleBy(x: sx, y: sy)
                    tCtx.draw(img, at: .zero)
                }
            } symbols: {
                Image("claudecode")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.52, height: size * 0.52)
                    .tag(0)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Walking Logo

struct ClaudeCodeWalkingLogo: View {
    let size: CGFloat

    enum AnimType: CaseIterable, Equatable {
        case walk, jump, spin, wiggle, float, pulse, dino, pong, starfield, escape

        var flipDuration: Double {
            switch self {
            case .walk:      return 0.28
            case .jump:      return 0.45
            case .spin:      return 0.7
            case .wiggle:    return 0.1
            case .float:     return 1.0
            case .pulse:     return 0.55
            case .dino:      return 0.28
            case .pong:      return 0.28
            case .starfield: return 0.28
            case .escape:    return 0.28
            }
        }
    }

    @State private var current: AnimType
    @State private var flip = false
    @State private var flipTask: Task<Void, Never>?
    @State private var cycleTask: Task<Void, Never>?

    init(size: CGFloat) {
        self.size = size
        _current = State(initialValue: AnimType.allCases.randomElement()!)
    }

    private var offsetY: CGFloat {
        switch current {
        case .walk:  return flip ?  1 : -1
        case .jump:  return flip ? -4 :  1
        case .float: return flip ?  3 : -3
        default:     return 0
        }
    }
    private var offsetX: CGFloat {
        switch current {
        case .wiggle: return flip ?  2 : -2
        default:      return 0
        }
    }
    private var rotation: Double {
        switch current {
        case .walk:   return flip ?  4   : -4
        case .spin:   return flip ?  180 : -180
        case .wiggle: return flip ?  10  : -10
        case .float:  return flip ?  2   : -2
        default:      return 0
        }
    }
    private var scale: CGFloat {
        switch current {
        case .jump:  return flip ? 1.05 : 0.95
        case .pulse: return flip ? 1.18 : 0.9
        default:     return 1.0
        }
    }

    @ViewBuilder
    private var animationContent: some View {
        if current == .dino {
            ClaudeDinoScene(size: size)
        } else if current == .pong {
            ClaudePongScene(size: size)
        } else if current == .starfield {
            ClaudeStarfieldScene(size: size)
        } else if current == .escape {
            ClaudeEscapeScene(size: size)
        } else {
            Image("claudecode")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .scaleEffect(scale)
                .rotationEffect(.degrees(rotation))
                .offset(x: offsetX, y: offsetY)
                .animation(.easeInOut(duration: current.flipDuration), value: flip)
        }
    }

    var body: some View {
        animationContent
            .animation(.smooth(duration: 0.4), value: current)
            .onAppear {
                BoringViewCoordinator.shared.claudeCodeDinoActive = (current == .dino || current == .pong)
                startFlipping()
                scheduleCycle()
            }
            .onDisappear {
                flipTask?.cancel()
                cycleTask?.cancel()
                BoringViewCoordinator.shared.claudeCodeDinoActive = false
            }
            .onChange(of: current) { _, new in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    BoringViewCoordinator.shared.claudeCodeDinoActive = (new == .dino || new == .pong)
                }
            }
    }

    private func startFlipping() {
        flipTask?.cancel()
        flip = false
        flipTask = Task {
            // small delay so the "neutral" reset animates before flipping starts
            try? await Task.sleep(for: .milliseconds(150))
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(current.flipDuration))
                guard !Task.isCancelled else { break }
                await MainActor.run { flip.toggle() }
            }
        }
    }

    private func scheduleCycle() {
        cycleTask?.cancel()
        cycleTask = Task {
            while !Task.isCancelled {
                let delay = Double.random(in: 10...15)
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { break }
                var next = AnimType.allCases.randomElement()!
                while next == current { next = AnimType.allCases.randomElement()! }
                await MainActor.run {
                    current = next
                    startFlipping()
                }
            }
        }
    }
}

// MARK: - Live Activity View

struct ClaudeCodeLiveActivityView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared

    private var logoSize: CGFloat {
        ClaudeCodeLiveActivityMetrics.logoSize(
            closedNotchHeight: vm.effectiveClosedNotchHeight
        )
    }

    private var separatorWidth: CGFloat {
        ClaudeCodeLiveActivityMetrics.separatorWidth(
            closedNotchWidth: vm.closedNotchSize.width
        )
    }

    private var claudeCodeRightWidth: CGFloat {
        ClaudeCodeLiveActivityMetrics.rightPanelWidth(action: coordinator.claudeCodeAction)
    }

    var body: some View {
        HStack(spacing: ClaudeCodeLiveActivityMetrics.panelSpacing) {
            ClaudeCodeWalkingLogo(size: logoSize)

            Rectangle()
                .fill(.black)
                .frame(width: separatorWidth)

            HStack(spacing: 4) {
                if coordinator.claudeCodeComplete {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .scaleEffect(0.5)
                        .frame(width: 12, height: 12)
                    Text(coordinator.claudeCodeAction)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .padding(.leading, 6)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: coordinator.claudeCodeAction)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: coordinator.claudeCodeComplete)
            .frame(
                width: claudeCodeRightWidth,
                height: max(0, vm.effectiveClosedNotchHeight - 12)
            )
        }
        .frame(height: vm.effectiveClosedNotchHeight)
        .clipped()
    }
}
