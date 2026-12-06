import AppKit
import Combine
import SwiftUI

/// The config as the settings window shows it. Changes are handed to `save` once the controls rest.
final class SettingsModel: ObservableObject {
    @Published var config: Config
    // Kept here because @State needs a compiler plugin that the Command Line Tools lack.
    @Published var tab = "general"
    @Published var layer = "mid"
    private var saving: AnyCancellable?

    init(config: Config, save: @escaping (Config) -> Void) {
        self.config = config
        // ponytail: saves 0.15 s after the last change, because every save rebuilds snow and glow.
        saving = $config.dropFirst().removeDuplicates()
            .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
            .sink(receiveValue: save)
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $model.tab) {
                ForEach(["general", "flakes", "wind", "layers"], id: \.self) { Text($0.capitalized) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 12)
            Group { switch model.tab {
            case "general": Form {
                Section {
                    Toggle("Snow", isOn: $model.config.enabled)
                    Picker("Preset", selection: $model.config.preset) {
                        ForEach(Config.presetOrder, id: \.self) { Text($0.capitalized) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Placement", selection: $model.config.placement) {
                        Text("Behind windows").tag("desktop")
                        Text("Above everything").tag("above")
                    }
                }
                Section("Glow of the wallpaper's lights") {
                    slider("Strength", $model.config.bloom, 0...2)
                    slider("Threshold", $model.config.bloomThreshold, 0.3...0.99,
                           help: "How bright a spot must be to count as a light")
                    slider("Radius", $model.config.bloomRadius, 2...40, digits: 0)
                    slider("Flicker", $model.config.bloomFlicker, 0...1)
                    slider("Colours flakes", $model.config.bloomTint, 0...1)
                }
                Section("Pause") {
                    Toggle("In Low Power Mode", isOn: $model.config.pauseInLowPowerMode)
                    Toggle("With Reduce Motion", isOn: $model.config.respectReduceMotion)
                }
            }
            case "flakes": Form {
                Section {
                    slider("Density", $model.config.density, 0...4)
                    slider("Speed", $model.config.speed, 0.2...3)
                    slider("Size", $model.config.size, 0.3...3)
                    slider("Opacity", $model.config.opacity, 0...1)
                }
                Section {
                    ColorPicker("Tint", selection: tint, supportsOpacity: false)
                    slider("Tint variation", $model.config.tintVariation, 0...0.5)
                    LabeledContent("Flake image") {
                        TextField("Flake image", text: $model.config.flakeImage, prompt: Text("PNG path, empty for drawn crystals"))
                            .labelsHidden()
                        Button("Choose…", action: chooseFlakeImage)
                    }
                }
                Section("Depth") {
                    Stepper("Planes between layers: \(model.config.depthSteps)", value: $model.config.depthSteps, in: 0...6)
                    slider("Randomness", $model.config.randomness, 0...2)
                }
            }
            case "wind": Form {
                Section {
                    slider("Wind", $model.config.wind, -60...60, digits: 0, help: "Points per second, positive blows right")
                    slider("Gust strength", $model.config.gustStrength, 0...100, digits: 0)
                }
                Section("Seconds") {
                    slider("Shortest calm", bound(\.gustEverySeconds, upper: false), 1...120, digits: 0)
                    slider("Longest calm", bound(\.gustEverySeconds, upper: true), 1...120, digits: 0)
                    slider("Shortest gust", bound(\.gustDurationSeconds, upper: false), 0.5...20, digits: 1)
                    slider("Longest gust", bound(\.gustDurationSeconds, upper: true), 0.5...20, digits: 1)
                }
                Section("Cursor") {
                    slider("Push", $model.config.cursorStrength, 0...3)
                    slider("Reach", $model.config.cursorRadius, 20...300, digits: 0)
                }
            }
            default: Form {
                Picker("Layer", selection: $model.layer) {
                    ForEach(Config.layerOrder, id: \.self) { Text($0.capitalized) }
                }
                .pickerStyle(.segmented)
                Section {
                    Picker("Shape", selection: plane.shape) {
                        Text("Crystal").tag("crystal")
                        Text("Dot").tag("dot")
                    }
                    slider("Size", plane.size, 1...60, digits: 0)
                    slider("Size variation", plane.sizeVariation, 0...1)
                    slider("Blur", plane.blur, 0...8, digits: 1)
                    slider("Opacity", plane.opacity, 0...1)
                }
                Section {
                    slider("Flakes per second", plane.flakesPerSecond, 0...30, digits: 1, help: "Per 1000 points of screen width")
                    slider("Fall speed", plane.fallSpeed, 5...400, digits: 0)
                    slider("Speed variation", plane.speedVariation, 0...0.9)
                    slider("Tumble", plane.tumble, 0...3)
                    slider("Wind factor", plane.windFactor, 0...3, help: "How strongly wind moves this layer")
                }
            }
            } }
            .formStyle(.grouped)
        }
        .frame(width: 480, height: 540, alignment: .top)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        digits: Int = 2, help: String = "") -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range) { Text(title) }
                    .labelsHidden()
                    .frame(width: 220)
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(digits))))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
        }
        .help(help)
    }

    private var plane: Binding<LayerConfig> {
        Binding(get: { model.config.layers[model.layer] ?? Config().layers[model.layer]! },
                set: { model.config.layers[model.layer] = $0 })
    }

    private var tint: Binding<Color> {
        Binding(
            get: {
                let c = Config.rgb(model.config.tint)
                return Color(.sRGB, red: c.r, green: c.g, blue: c.b)
            },
            set: {
                guard let c = NSColor($0).usingColorSpace(.sRGB) else { return }
                model.config.tint = Config.hex(c.redComponent, c.greenComponent, c.blueComponent)
            })
    }

    /// One end of a [shortest, longest] pair; moving it past the other end drags that one along.
    private func bound(_ pair: WritableKeyPath<Config, [Double]>, upper: Bool) -> Binding<Double> {
        Binding(
            get: {
                let range = Config.range(model.config[keyPath: pair])
                return upper ? range.upperBound : range.lowerBound
            },
            set: {
                let range = Config.range(model.config[keyPath: pair])
                model.config[keyPath: pair] = upper ? [min(range.lowerBound, $0), $0] : [$0, max(range.upperBound, $0)]
            })
    }

    private func chooseFlakeImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url { model.config.flakeImage = url.path }
    }
}
