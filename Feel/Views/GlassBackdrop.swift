import SwiftUI

/// The full-screen scene seen through foggy glass. Drag anywhere to wipe the fog.
/// Shows a painting when the library has one for this hour, otherwise paints procedurally.
struct GlassBackdrop: View {
    let target: WeatherLook
    let scene: (name: String, image: UIImage)?

    @State private var smoother = LookSmoother()
    @State private var trail = WipeTrail()
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSince(start)
                let look = smoother.step(toward: target, time: t)
                let shaderTime = Float(reduceMotion ? 0 : t)

                sceneLayer(w: w, h: h, t: reduceMotion ? 0 : t, shaderTime: shaderTime, look: look)
                    .layerEffect(ShaderLibrary.foggyGlass(
                        .float2(w, h), .float(shaderTime),
                        .float(look.fog), .float(look.drops), .float(look.rain), .float(look.frost),
                        .floatArray(trail.shaderValues(at: ctx.date))
                    ), maxSampleOffset: CGSize(width: 24, height: 24))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { trail.add($0.location) })
            // Filming only: a scripted wipe feeds the same trail a finger would.
            .onChange(of: DemoReveal.shared.wipe) { _, p in if let p { trail.add(p) } }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func sceneLayer(w: CGFloat, h: CGFloat, t: Double, shaderTime: Float, look: WeatherLook) -> some View {
        if let scene {
            ZStack {
                Image(uiImage: scene.image)
                    .resizable()
                    .scaledToFill()
                    // Slow drift so the painting never feels frozen.
                    .scaleEffect(1.06)
                    .offset(x: sin(t * 0.035) * 10, y: cos(t * 0.027) * 6)
                    .frame(width: w, height: h)
                    .clipped()
                    .id(scene.name)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.7), value: scene.name)
            .frame(width: w, height: h)
            .layerEffect(ShaderLibrary.paintingAtmosphere(
                .float2(w, h), .float(shaderTime),
                .float(look.daylight), .float(look.mist), .float(look.rain)
            ), maxSampleOffset: .zero)
        } else {
            Rectangle()
                .colorEffect(ShaderLibrary.landscape(
                    .float2(w, h), .float(shaderTime),
                    .float(look.daylight), .float(look.dusk), .float(look.cloud),
                    .float(look.mist), .float(look.rain)
                ))
        }
    }
}
