import AppKit
import Combine
import SwiftUI

/// The config as the settings window shows it. Changes are handed to `save` once the controls rest.
final class SettingsModel: ObservableObject {
    @Published var config: Config
    // Kept here because @State needs a compiler plugin that the Command Line Tools lack.
    @Published var tab = "snow"
    @Published var layer = ""
    @Published var presetName = ""
    // ponytail: read when the window opens and after each change made here; presets moved in
    // Finder meanwhile show up the next time the window opens.
    @Published var presets = Config.presetNames()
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
                ForEach(["snow", "layers", "wind", "glow", "presets", "general"], id: \.self) { Text($0.capitalized) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 12)
            Group {
                switch model.tab {
                case "snow":
                    Form {
                        Section {
                            Toggle("Snow", isOn: $model.config.enabled)
                            Picker("Weather", selection: $model.config.weather) {
                                ForEach(Config.weatherOrder, id: \.self) { Text($0.capitalized) }
                            }
                            .pickerStyle(.segmented)
                        }
                        Section {
                            slider("Amount", $model.config.density, 0...3, "Light", "Heavy")
                            slider("Flake size", $model.config.size, 0.3...3, "Small", "Large")
                            slider("Fall speed", $model.config.speed, 0.2...3, "Slow", "Fast")
                            slider("Visibility", $model.config.opacity, 0...1, "Faint", "Bold")
                            slider(
                                "Depth blur", $model.config.blur, 0...2.5, "Sharp", "Soft",
                                help: "How blurred the layers are, on top of each layer's own blur")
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
                case "layers":
                    Form {
                        LabeledContent("Layer") {
                            HStack {
                                if !model.config.layers.isEmpty {
                                    Picker("Layer", selection: layer) {
                                        ForEach(model.config.layerNames, id: \.self) { Text($0.capitalized) }
                                    }
                                    .labelsHidden()
                                    .frame(maxWidth: 220, alignment: .trailing)
                                }
                                Button(action: addLayer) { icon("plus") }
                                    .accessibilityLabel("Add layer")
                                    .help("Add a copy of this layer")
                                Button(action: removeLayer) { icon("minus") }
                                    .accessibilityLabel("Remove layer")
                                    .help("Remove this layer")
                                    .disabled(model.config.layers.count < 2)
                            }
                        }
                        .help("Listed from far to near: layers with larger flakes are drawn in front")
                        if !model.config.layers.isEmpty {
                            Section {
                                Picker("Shape", selection: plane.shape) {
                                    Text("Crystal").tag("crystal")
                                    Text("Dot").tag("dot")
                                }
                                .pickerStyle(.segmented)
                                slider("Size", plane.size, 1...60, "Small", "Large")
                                slider("Amount", plane.flakesPerSecond, 0...30, "Few", "Many")
                                slider("Fall speed", plane.fallSpeed, 5...400, "Slow", "Fast")
                                slider("Blur", plane.blur, 0...8, "Sharp", "Soft")
                                slider("Visibility", plane.opacity, 0...1, "Faint", "Bold")
                                slider(
                                    "Wind effect", plane.windFactor, 0...3, "None", "Strong",
                                    help: "How strongly wind and cursor move this layer")
                                slider("Spin", plane.tumble, 0...3, "Still", "Fast")
                            }
                        }
                    }
                case "wind":
                    Form {
                        slider("Wind", $model.config.wind, -60...60, "Left", "Right")
                        slider(
                            "Gusts", $model.config.gusts, 0...1, "Calm", "Stormy",
                            help: "How strong the gusts are and how often they come")
                        slider(
                            "Cursor push", $model.config.cursorPush, 0...3, "Off", "Strong",
                            help: "How hard and how far flakes swerve away from the cursor")
                    }
                case "glow":
                    Form {
                        slider(
                            "Glow", $model.config.glow, 0...2, "Off", "Strong",
                            help: "Brightness of the wallpaper's lights and how much they colour passing flakes")
                        slider("Size", $model.config.bloomRadius, 2...40, "Tight", "Wide")
                        slider(
                            "Lights", $model.config.lights, 0.01...0.7, "Few", "Many",
                            help: "How bright a spot of the wallpaper must be to glow")
                        slider("Flicker", $model.config.bloomFlicker, 0...1, "Steady", "Lively")
                    }
                case "presets":
                    Form {
                        Section {
                            if model.presets.isEmpty {
                                Text("No presets yet").foregroundStyle(.secondary)
                            }
                            ForEach(model.presets, id: \.self) { name in
                                LabeledContent {
                                    HStack(spacing: 12) {
                                        // ponytail: reads the preset file on every redraw of this tab; fine for a handful.
                                        if model.config.applying(presetNamed: name) == model.config {
                                            Label("In use", systemImage: "checkmark").foregroundStyle(.secondary)
                                        } else {
                                            Button("Use") { use(name) }
                                        }
                                        ShareLink(item: Config.presetURL(name)) { icon("square.and.arrow.up") }
                                            .buttonStyle(.borderless)
                                            .accessibilityLabel("Share \(name)")
                                            .help("Share this preset as a file")
                                        Button {
                                            trash(name)
                                        } label: {
                                            icon("trash")
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel("Delete \(name)")
                                        .help("Move this preset to the Trash")
                                    }
                                } label: {
                                    Text(name).lineLimit(1).truncationMode(.middle)
                                }
                            }
                        }
                        Section {
                            LabeledContent("Save current look") {
                                TextField("Preset name", text: $model.presetName, prompt: Text("Name"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                    .multilineTextAlignment(.leading)
                                    .frame(width: 170)
                                    .onSubmit(savePreset)
                                Button("Save", action: savePreset)
                                    .disabled(Config.presetName(model.presetName).isEmpty)
                            }
                            .help("The look without this Mac's own settings: snow on or off, placement and pausing")
                            LabeledContent("Preset from a file") {
                                Button("Import…", action: importPreset)
                            }
                            LabeledContent("Preset files") {
                                Button("Show in Finder", action: showPresets)
                            }
                        }
                    }
                default:
                    Form {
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
                            .help("Gust timing, colour variation, depth planes, variation per layer and more")
                            LabeledContent("All settings") {
                                Button("Reset to Defaults…", action: reset)
                            }
                            LabeledContent("Version", value: Config.version)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            // As tall as its rows, so the window fits each section instead of scrolling.
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 480)
    }

    /// A slider between two named ends; the numbers behind it live in the config file.
    private func slider(
        _ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
        _ low: String, _ high: String, help: String = ""
    ) -> some View {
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

    /// A symbol in a fixed box, so icon buttons in a row are the same size.
    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).frame(width: 16, height: 16)
    }

    private func end(_ name: String, _ alignment: Alignment) -> some View {
        Text(name)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(width: 46, alignment: alignment)
    }

    private func confirmed(_ question: String, _ consequence: String, _ action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = consequence
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func report(_ problem: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = problem
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    private func reset() {
        if confirmed("Reset all settings to their defaults?", "Your presets stay.", "Reset") { model.config = Config() }
    }

    // MARK: Flakes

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

    // MARK: Layers

    /// The layer the controls edit: the chosen one, or the farthest when that one is gone.
    private var chosenLayer: String {
        model.config.layers[model.layer] != nil ? model.layer : model.config.layerNames.first ?? ""
    }

    private var layer: Binding<String> {
        Binding(get: { chosenLayer }, set: { model.layer = $0 })
    }

    private var plane: Binding<LayerConfig> {
        Binding(
            get: { model.config.layers[chosenLayer] ?? Config().layers["mid"]! },
            set: { if model.config.layers[chosenLayer] != nil { model.config.layers[chosenLayer] = $0 } })
    }

    private func addLayer() {
        model.layer = model.config.addLayer(like: chosenLayer)
    }

    private func removeLayer() {
        let name = chosenLayer
        if confirmed("Remove the layer \"\(name.capitalized)\"?", "Its values are gone unless a preset holds them.", "Remove") {
            model.config.layers[name] = nil
        }
    }

    // MARK: Presets

    private func use(_ name: String) {
        do {
            model.config = try model.config.applying(preset: Data(contentsOf: Config.presetURL(name)))
        } catch {
            report("\"\(name)\" is not a preset", error)
        }
    }

    private func savePreset() {
        let name = Config.presetName(model.presetName)
        guard !name.isEmpty else { return }
        if model.presets.contains(name), !confirmed("Replace the preset \"\(name)\"?", "It takes on the current look.", "Replace") {
            return
        }
        do {
            try model.config.save(presetNamed: name)
            model.presetName = ""
        } catch {
            report("The preset was not saved", error)
        }
        model.presets = Config.presetNames()
    }

    private func trash(_ name: String) {
        do {
            try FileManager.default.trashItem(at: Config.presetURL(name), resultingItemURL: nil)
        } catch {
            report("The preset was not deleted", error)
        }
        model.presets = Config.presetNames()
    }

    /// Checks that the file is a preset, keeps a copy with the others and uses it.
    private func importPreset() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let fileName = Config.presetName(url.deletingPathExtension().lastPathComponent)
        let name = fileName.isEmpty ? "Imported" : fileName
        do {
            let file = try Data(contentsOf: url)
            let look = try model.config.applying(preset: file)
            if model.presets.contains(name), url != Config.presetURL(name),
                !confirmed("Replace the preset \"\(name)\"?", "A preset of that name exists already.", "Replace")
            {
                return
            }
            try FileManager.default.createDirectory(at: Config.presetsFolder, withIntermediateDirectories: true)
            if url != Config.presetURL(name) { try file.write(to: Config.presetURL(name), options: .atomic) }
            model.config = look
        } catch {
            report("\"\(url.lastPathComponent)\" is not a preset", error)
        }
        model.presets = Config.presetNames()
    }

    private func showPresets() {
        try? FileManager.default.createDirectory(at: Config.presetsFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(Config.presetsFolder)
    }
}
