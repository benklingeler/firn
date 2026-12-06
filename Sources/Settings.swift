import AppKit
import Combine
import SwiftUI

/// The config as the settings window shows it. Changes are handed to `save` once the controls rest.
final class SettingsModel: ObservableObject {
    @Published var config: Config
    // Kept here because @State needs a compiler plugin that the Command Line Tools lack.
    @Published var tab = "snow"
    private var saving: AnyCancellable?

    init(config: Config, save: @escaping (Config) -> Void) {
        self.config = config
        // ponytail: saves 0.15 s after the last change, because every save rebuilds snow and glow.
        saving = $config.dropFirst().removeDuplicates()
            .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
            .sink(receiveValue: save)
    }
}

/// A few controls that describe the look; most set several config values at once (see the
/// extension in Config.swift). Everything finer stays in the config file.
struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $model.tab) {
                ForEach(["snow", "wind", "glow", "general"], id: \.self) { Text($0.capitalized) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 12)
            Group { switch model.tab {
            case "snow": Form {
                Section {
                    Toggle("Snow", isOn: $model.config.enabled)
                    Picker("Weather", selection: $model.config.preset) {
                        ForEach(Config.presetOrder, id: \.self) { Text($0.capitalized) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    slider("Amount", $model.config.density, 0...3, "Light", "Heavy")
                    slider("Flake size", $model.config.size, 0.3...3, "Small", "Large")
                    slider("Fall speed", $model.config.speed, 0.2...3, "Slow", "Fast")
                    slider("Visibility", $model.config.opacity, 0...1, "Faint", "Bold")
                    slider("Depth blur", $model.config.depthBlur, 0...2.5, "Sharp", "Soft",
                           help: "How blurred the far and near flakes are")
                }
                Section {
                    Picker("Flakes", selection: flakeStyle) {
                        Text("Crystals").tag("crystals")
                        Text("Dots").tag("dots")
                        Text("Picture…").tag("picture")
                    }
                    .pickerStyle(.segmented)
                    if model.config.flakeStyle == "picture" {
                        LabeledContent("Picture") {
                            Text(URL(fileURLWithPath: model.config.flakeImage).lastPathComponent)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: 220, alignment: .trailing)
                            Button("Choose…", action: chooseFlakeImage)
                        }
                    }
                    ColorPicker("Colour", selection: tint, supportsOpacity: false)
                }
            }
            case "wind": Form {
                slider("Wind", $model.config.wind, -60...60, "Left", "Right")
                slider("Gusts", $model.config.gusts, 0...1, "Calm", "Stormy",
                       help: "How strong the gusts are and how often they come")
                slider("Cursor push", $model.config.cursorPush, 0...3, "Off", "Strong",
                       help: "How hard and how far flakes swerve away from the cursor")
            }
            case "glow": Form {
                slider("Glow", $model.config.glow, 0...2, "Off", "Strong",
                       help: "Brightness of the wallpaper's lights and how much they colour passing flakes")
                slider("Size", $model.config.bloomRadius, 2...40, "Tight", "Wide")
                slider("Lights", $model.config.lights, 0.01...0.7, "Few", "Many",
                       help: "How bright a spot of the wallpaper must be to glow")
                slider("Flicker", $model.config.bloomFlicker, 0...1, "Steady", "Lively")
            }
            default: Form {
                Picker("Placement", selection: $model.config.placement) {
                    Text("Behind windows").tag("desktop")
                    Text("Above everything").tag("above")
                }
                Section("Pause") {
                    Toggle("In Low Power Mode", isOn: $model.config.pauseInLowPowerMode)
                    Toggle("With Reduce Motion", isOn: $model.config.respectReduceMotion)
                }
                Section {
                    LabeledContent("Every single value") {
                        Button("Open Config File") { NSWorkspace.shared.open(Config.url) }
                    }
                    .help("Sizes, speeds and amounts per depth layer, gust timing, colour variation and more")
                }
            }
            } }
            .formStyle(.grouped)
            // As tall as its rows, so the window fits each section instead of scrolling.
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 480)
    }

    /// A slider between two named ends; the numbers behind it live in the config file.
    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                        _ low: String, _ high: String, help: String = "") -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                end(low, .trailing)
                Slider(value: value, in: range) { Text(title) }
                    .labelsHidden()
                    .frame(width: 180)
                end(high, .leading)
            }
        }
        .help(help)
    }

    private func end(_ name: String, _ alignment: Alignment) -> some View {
        Text(name)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(width: 46, alignment: alignment)
    }

    private var flakeStyle: Binding<String> {
        Binding(
            get: { model.config.flakeStyle },
            set: {
                // The picture style needs a picture first; the panel opens after this update.
                if $0 == "picture" { DispatchQueue.main.async(execute: chooseFlakeImage) } else { model.config.flakeStyle = $0 }
            })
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

    private func chooseFlakeImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.config.flakeImage = url.path
        model.config.flakeStyle = "picture"
    }
}
