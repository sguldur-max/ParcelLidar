import SwiftUI
import ARKit

@main
struct ParcelLidarApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

final class MeasureModel: ObservableObject {
    @Published var status = "Once zemini tarayin, sonra artiyi kolinin ustune tutup Olc'e basin."
    weak var arView: ARSCNView?

    func measure() {
        guard let view = arView, let frame = view.session.currentFrame else { return }
        guard let floorY = Measurer.floorY(anchors: frame.anchors) else {
            status = "Zemin bulunamadi. Telefonu zemine dogru yavasca gezdirin."
            return
        }
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        guard let query = view.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .any),
              let hit = view.session.raycast(query).first else {
            status = "Nesne bulunamadi. Artiyi kolinin ustune getirin."
            return
        }
        let t = hit.worldTransform.columns.3
        let seed = SIMD3<Float>(t.x, t.y, t.z)
        let meshes = frame.anchors.compactMap { $0 as? ARMeshAnchor }
        if let r = Measurer.measure(meshAnchors: meshes, seed: seed, floorY: floorY) {
            let l = r.length * 100, w = r.width * 100, h = r.height * 100
            status = String(format: "U: %.1f cm   G: %.1f cm   Y: %.1f cm\nHacim: %.0f cm3", l, w, h, l * w * h)
        } else {
            status = "Olcum basarisiz. Kolinin cevresinde 20 cm bosluk birakip tekrar deneyin."
        }
    }
}

struct ARContainer: UIViewRepresentable {
    let model: MeasureModel

    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView()
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
        }
        view.session.run(config)
        model.arView = view
        return view
    }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

struct ContentView: View {
    @StateObject private var model = MeasureModel()

    var body: some View {
        ZStack {
            ARContainer(model: model).ignoresSafeArea()
            Image(systemName: "plus").font(.system(size: 36)).foregroundColor(.yellow)
            VStack {
                Spacer()
                Text(model.status)
                    .multilineTextAlignment(.center)
                    .padding().background(.black.opacity(0.6)).foregroundColor(.white).cornerRadius(10)
                Button("Olc") { model.measure() }
                    .font(.title2.bold()).padding(.horizontal, 40).padding(.vertical, 12)
                    .background(.yellow).foregroundColor(.black).cornerRadius(12)
                    .padding(.bottom, 30)
            }.padding()
        }
    }
}
