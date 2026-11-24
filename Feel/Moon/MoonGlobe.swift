import SwiftUI
import SceneKit
import MetalKit

/// The moon as you'd see it looking up: NASA's map of the real surface on a sphere, lit from where
/// the sun actually is. Turned the way it hangs in your sky (a crescent lies on its back near the
/// equator and stands up further north).
struct MoonGlobe: UIViewRepresentable {
    let moment: MoonMoment

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false
        view.rendersContinuously = false

        let scene = SCNScene()
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 128
        let m = sphere.firstMaterial!
        m.lightingModel = .constant                 // the shader below does the lighting
        m.diffuse.contents = UIImage(named: "moon_surface.jpg")
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        // Moon dust doesn't shade like a ball of plaster: a full moon is almost as bright at its
        // edge as in the middle. Lommel–Seeliger gets that right; a little Lambert keeps the
        // terminator soft. Earthshine is the faint glow on the dark part.
        // The ground's own tilt, from NASA's laser-altimeter elevations (art/moon/make_relief.swift):
        // crater walls and mountains catch the light or fall dark, most of all near the terminator.
        // Loaded as plain numbers, not as a colour picture.
        if let device = MTLCreateSystemDefaultDevice(), let relief = UIImage(named: "moon_relief.jpg")?.cgImage,
           let texture = try? MTKTextureLoader(device: device).newTexture(cgImage: relief, options: [
               .SRGB: false, .generateMipmaps: true]) {
            m.setValue(SCNMaterialProperty(contents: texture), forKey: "reliefMap")
            m.setValue(NSNumber(value: 1.0), forKey: "reliefOn")
        } else {
            m.setValue(NSNumber(value: 0.0), forKey: "reliefOn")
        }
        m.shaderModifiers = [.fragment: """
        #pragma arguments
        float3 sunDir;
        float3 northAxis;
        float earthshine;
        float reliefOn;
        texture2d<float, access::sample> reliefMap;
        #pragma body
        constexpr sampler reliefSampler(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
        float3 n = normalize(_surface.normal);
        float3 sun = normalize(sunDir);
        // East and north along the ground at this spot, then the ground's real facing.
        float3 east = normalize(cross(northAxis, n) + float3(1e-5, 0.0, 0.0));
        float3 north = cross(n, east);
        float3 r = reliefMap.sample(reliefSampler, _surface.diffuseTexcoord).xyz * 2.0 - 1.0;
        float mu = max(dot(n, normalize(_surface.view)), 0.001);
        // Seen edge-on at the rim of the disc, relief turns to black speckle: ease it off there.
        r.xy *= mix(0.3, 1.0, smoothstep(0.0, 0.4, mu));
        float3 ground = reliefOn > 0.5 ? normalize(east * r.x + north * r.y + n * max(r.z, 0.05)) : n;
        float smooth0 = dot(n, sun);
        float mu0 = dot(ground, sun);
        float m0 = max(mu0, 0.0);
        float seeliger = 2.0 * m0 / (m0 + mu);
        float lit = mix(m0, seeliger, 0.8) * smoothstep(-0.03, 0.03, smooth0);
        float3 albedo = _output.color.rgb;
        _output.color.rgb = albedo * (lit * 1.55) + albedo * earthshine;
        """]
        let node = SCNNode(geometry: sphere)
        node.name = "moon"
        scene.rootNode.addChildNode(node)

        let cam = SCNCamera()
        cam.usesOrthographicProjection = true
        cam.orthographicScale = 1.04
        let camNode = SCNNode()
        camNode.camera = cam
        camNode.position = SCNVector3(0, 0, 4)
        scene.rootNode.addChildNode(camNode)
        view.scene = scene
        view.pointOfView = camNode
        apply(to: view)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) { apply(to: view) }

    private func apply(to view: SCNView) {
        guard let node = view.scene?.rootNode.childNode(withName: "moon", recursively: false),
              let m = node.geometry?.firstMaterial else { return }
        // The map's middle (0° longitude, the face we always see) turned to the camera, then the
        // whole disc turned so its north leans the way it does in the sky right now.
        node.eulerAngles = SCNVector3(0, Float(MoonGlobe.faceTurn), Float(-moment.northFromUp))
        let i = moment.phaseAngle, a = moment.brightLimbFromUp
        // Towards the sun, as seen from behind the camera: x right, y up, z out of the screen.
        let sun = SCNVector3(Float(-sin(i) * sin(a)), Float(sin(i) * cos(a)), Float(cos(i)))
        m.setValue(NSValue(scnVector3: sun), forKey: "sunDir")
        let q = moment.northFromUp
        m.setValue(NSValue(scnVector3: SCNVector3(Float(sin(q)), Float(cos(q)), 0)), forKey: "northAxis")
        m.setValue(NSNumber(value: 0.012 + 0.03 * (1 - moment.illumination)), forKey: "earthshine")
        view.setNeedsDisplay()
    }

    /// SceneKit already wraps the picture so the middle of the map (the near side) faces the
    /// camera; checked against the map: Tycho low, the dark seas up and to the left.
    static let faceTurn = 0.0
}
