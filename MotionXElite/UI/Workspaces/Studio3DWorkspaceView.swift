import SwiftUI
import SceneKit

/// Workspace 7: Interactive 3D Graphics Workspace powered by SceneKit + Metal.
/// Supports 3D extruded Arabic & English text, 3D camera, PBR metallic/roughness materials,
/// shadows & directional studio lighting, depth fog, and 3D particle emitters.
public struct Studio3DWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager
    private let engine = Studio3DEngine()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Live 3D Metal Viewport
                SceneView(
                    scene: engine.buildScene(from: coordinator.project.scene3DConfig, at: coordinator.previewEngine.currentTime),
                    options: [.allowsCameraControl, .autoenablesDefaultLighting]
                )
                .frame(height: 230)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(StudioTheme.panelBorder, lineWidth: 1))

                Toggle(localization.localized("studio3d.enable"), isOn: binding(\.isEnabled))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(StudioTheme.gold)
                    .tint(StudioTheme.gold)
                    .studioCard()

                // 3D Extruded Text (Arabic & English)
                VStack(alignment: .leading, spacing: 8) {
                    Text(localization.localized("studio3d.text"))
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)

                    TextField("3D Text / نص ثلاثي الأبعاد", text: binding(\.text3DContent))
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(StudioTheme.obsidian)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .foregroundColor(.white)

                    sliderRow("Extrusion", value: binding(\.text3DExtrusionDepth), range: 0.05...2.0)
                    sliderRow("Metallic", value: binding(\.text3DMetallic), range: 0...1)
                    sliderRow("Roughness", value: binding(\.text3DRoughness), range: 0...1)
                }
                .studioCard()

                // 3D Camera Controls
                VStack(alignment: .leading, spacing: 8) {
                    Text(localization.localized("studio3d.camera"))
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                    sliderRow("Camera X", value: binding(\.cameraX), range: -10...10)
                    sliderRow("Camera Y", value: binding(\.cameraY), range: -10...10)
                    sliderRow("Camera Z", value: binding(\.cameraZ), range: 2...22)
                    sliderRow("Camera FOV", value: binding(\.cameraFOV), range: 25...95)
                }
                .studioCard()

                // Studio Lighting, Shadows & 3D Particles
                VStack(alignment: .leading, spacing: 8) {
                    Text(localization.localized("studio3d.lighting"))
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                    sliderRow("Key Light", value: binding(\.keyLightIntensity), range: 100...2500)
                    sliderRow("Depth Fog", value: binding(\.depthFogDensity), range: 0...1)
                    Toggle("Real-Time Shadows", isOn: binding(\.shadowsEnabled)).font(.caption).tint(StudioTheme.gold)
                    Toggle(localization.localized("studio3d.particles"), isOn: binding(\.particleEmitterEnabled)).font(.caption).tint(StudioTheme.gold)
                }
                .studioCard()
            }
            .padding(12)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<Scene3DConfiguration, T>) -> Binding<T> {
        Binding(
            get: { coordinator.project.scene3DConfig[keyPath: keyPath] },
            set: { val in
                coordinator.commitEdit(actionName: "3D Scene") { $0.scene3DConfig[keyPath: keyPath] = val }
            }
        )
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).font(.caption).foregroundColor(StudioTheme.textSecondary).frame(width: 90, alignment: .leading)
            Slider(value: value, in: range).tint(StudioTheme.gold)
            Text(String(format: "%.2f", value.wrappedValue)).font(.system(size: 10, design: .monospaced)).foregroundColor(.white).frame(width: 44, alignment: .trailing)
        }
    }
}
