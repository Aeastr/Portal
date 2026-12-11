import Portal
import SwiftUI

struct SharedElementFadeExample: View {
    @Namespace private var elements
    @State private var presented = false
    @State private var mode: SharedElementFade = .always
    @State private var sourceColor: Color = .orange
    @State private var destinationColor: Color = .indigo

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { presented = true } label: {
                        VStack(spacing: 12) {
                            Sun(color: sourceColor)
                                .sharedElementSource(id: "sky", in: elements)
                                .frame(width: 112, height: 112)
                            Text("Open moon").font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } footer: {
                    Text("Watch the sun turn into a moon when it lands. Compare Always with Never.")
                }

                Section("Handoff") {
                    Picker("Fade overlay", selection: $mode) {
                        Text("Always").tag(SharedElementFade.always)
                        Text("On return to sun").tag(SharedElementFade.onSource)
                        Text("On arrival at moon").tag(SharedElementFade.onDestination)
                        Text("Never").tag(SharedElementFade.never)
                    }
                    .pickerStyle(.menu)
                }

                Section("Colours") {
                    ColorPicker("Sun", selection: $sourceColor, supportsOpacity: false)
                    ColorPicker("Moon", selection: $destinationColor, supportsOpacity: false)
                    Button {
                        let previous = sourceColor
                        sourceColor = destinationColor
                        destinationColor = previous
                    } label: {
                        Label("Swap colours", systemImage: "arrow.up.arrow.down")
                    }
                }
            }
            .navigationTitle("Fade")
            .sheet(isPresented: $presented) {
                VStack(spacing: 20) {
                    Button { presented = false } label: {
                        Moon(color: destinationColor)
                            .sharedElementDestination(id: "sky", in: elements)
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: 300, maxHeight: 300)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Return to sun")
                    Text("Tap the moon or drag down to return.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
                .presentationDetents([.fraction(0.7)])
                .presentationDragIndicator(.visible)
            }
        }
        .sharedElementFade(mode)
    }

    // Distinct endpoint types keep the departing artwork intact during movement.
    // Portal reveals the other artwork only at the handoff.
    private struct Sun: View {
        let color: Color
        var body: some View { disc(color, symbol: "sun.max.fill") }
    }

    private struct Moon: View {
        let color: Color
        var body: some View { disc(color, symbol: "moon.stars.fill") }
    }
}

private func disc(_ color: Color, symbol: String) -> some View {
    Circle()
        .fill(color)
        .overlay {
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white)
                .scaleEffect(0.5)
                .accessibilityHidden(true)
        }
}
