import SwiftUI

/// Interactive After Effects-style Cubic Bézier Graph Editor allowing direct dragging
/// of P1 and P2 control handles to author custom animation velocity curves.
public struct GraphEditorView: View {
    @Binding public var curve: CubicBezierCurve

    public init(curve: Binding<CubicBezierCurve>) {
        self._curve = curve
    }

    public var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Background Grid
                Path { path in
                    for i in 1..<4 {
                        let x = w * CGFloat(i) / 4.0
                        let y = h * CGFloat(i) / 4.0
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: h))
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: w, y: y))
                    }
                }
                .stroke(Color.white.opacity(0.08), lineWidth: 1)

                // Tangent Handle Lines
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h))
                    path.addLine(to: CGPoint(x: CGFloat(curve.p1x) * w, y: (1.0 - CGFloat(curve.p1y)) * h))
                    path.move(to: CGPoint(x: w, y: 0))
                    path.addLine(to: CGPoint(x: CGFloat(curve.p2x) * w, y: (1.0 - CGFloat(curve.p2y)) * h))
                }
                .stroke(StudioTheme.gold.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))

                // Evaluated Cubic Bézier Curve
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h))
                    let steps = 40
                    for i in 1...steps {
                        let xNorm = Double(i) / Double(steps)
                        let yNorm = KeyframeEvaluator.solveCubicBezierY(
                            x: xNorm,
                            p1x: curve.p1x, p1y: curve.p1y,
                            p2x: curve.p2x, p2y: curve.p2y
                        )
                        path.addLine(to: CGPoint(x: CGFloat(xNorm) * w, y: CGFloat(1.0 - yNorm) * h))
                    }
                }
                .stroke(StudioTheme.goldGradient, lineWidth: 3)

                // Draggable P1 Handle
                Circle()
                    .fill(StudioTheme.goldBright)
                    .frame(width: 18, height: 18)
                    .position(x: CGFloat(curve.p1x) * w, y: CGFloat(1.0 - curve.p1y) * h)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                curve.p1x = max(0.0, min(1.0, Double(value.location.x / max(1, w))))
                                curve.p1y = max(-0.4, min(1.4, 1.0 - Double(value.location.y / max(1, h))))
                            }
                    )

                // Draggable P2 Handle
                Circle()
                    .fill(StudioTheme.emerald)
                    .frame(width: 18, height: 18)
                    .position(x: CGFloat(curve.p2x) * w, y: CGFloat(1.0 - curve.p2y) * h)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                curve.p2x = max(0.0, min(1.0, Double(value.location.x / max(1, w))))
                                curve.p2y = max(-0.4, min(1.4, 1.0 - Double(value.location.y / max(1, h))))
                            }
                    )
            }
        }
        .frame(height: 150)
        .padding(10)
        .background(StudioTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .environment(\.layoutDirection, .leftToRight)
    }
}
