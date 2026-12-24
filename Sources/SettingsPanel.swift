import SwiftUI

/// The controls shown at the top of Twinkle's menu bar menu.
struct SettingsPanel: View {
    @ObservedObject var settings: TwinkleSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            section("Bulbs") {
                Picker("Bulbs", selection: $settings.bulbStyle) {
                    ForEach(BulbStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            section("Colors", detail: settings.theme.title) {
                HStack(spacing: 10) {
                    ForEach(ColorTheme.allCases) { theme in
                        Button { settings.theme = theme } label: {
                            ThemeSwatch(theme: theme, selected: theme == settings.theme)
                        }
                        .buttonStyle(.plain)
                        .help(theme.title)
                        .accessibilityLabel(theme.title)
                    }
                }
            }

            section("Effect") {
                Picker("Effect", selection: $settings.effect) {
                    ForEach(LightEffect.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            section("Brightness") {
                Slider(value: $settings.brightness, in: 0.2...1) {
                    Text("Brightness")
                } minimumValueLabel: {
                    Image(systemName: "sun.min")
                } maximumValueLabel: {
                    Image(systemName: "sun.max.fill")
                }
                .labelsHidden()
            }

            section("Snow", detail: snowLabel) {
                Slider(value: $settings.snowAmount, in: 0...1) {
                    Text("Snow")
                } minimumValueLabel: {
                    Image(systemName: "cloud")
                } maximumValueLabel: {
                    Image(systemName: "cloud.snow.fill")
                }
                .labelsHidden()
            }

            section("Who clears the Dock", detail: settings.clearer.title) {
                Picker("Who clears the Dock", selection: $settings.clearer) {
                    ForEach(Clearer.allCases) { c in
                        if c == .surprise {
                            Image(systemName: "dice").tag(c).help("A different one each time")
                        } else {
                            Text(c.title).tag(c)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(!settings.snowPile)
            }

            section("Show") {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 5) {
                    GridRow {
                        Toggle("Top lights", isOn: $settings.showLights)
                        Toggle("Dock garland", isOn: $settings.showGarland)
                    }
                    GridRow {
                        Toggle("Tree & gifts", isOn: $settings.showTree)
                        Toggle("Santa visits", isOn: $settings.santaVisits)
                    }
                    GridRow {
                        Toggle("Snow on Dock", isOn: $settings.snowPile)
                        Toggle("Snowman", isOn: $settings.showSnowman)
                    }
                }
                .toggleStyle(.checkbox)
            }

            Divider()

            Toggle("Hide in full screen", isOn: $settings.hideInFullScreen)
                .toggleStyle(.switch)
                .controlSize(.small)
            Toggle("Open at Login", isOn: $settings.openAtLogin)
                .toggleStyle(.switch)
                .controlSize(.small)
            if let note = settings.loginNote {
                Text(note).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !settings.dockAccess {
                HStack(alignment: .firstTextBaseline) {
                    Text("Fit the snow, garland and tree to your Dock exactly")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Allow…") { settings.requestDockAccess() }
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 300)
    }

    private var snowLabel: String {
        switch settings.snowAmount {
        case ..<0.02: return "Off"
        case ..<0.34: return "Light"
        case ..<0.67: return "Steady"
        default: return "Heavy"
        }
    }

    private func section<Content: View>(_ title: String, detail: String? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            content()
        }
    }
}

/// A round swatch showing a theme's bulb colours, ringed when selected.
private struct ThemeSwatch: View {
    let theme: ColorTheme
    let selected: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(theme.colors.enumerated()), id: \.offset) { _, c in
                Rectangle().fill(Color(.sRGB, red: c.r, green: c.g, blue: c.b))
            }
        }
        .frame(width: 26, height: 26)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 0.5))
        .padding(3)
        .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 2))
        .contentShape(Circle())
    }
}
