import SwiftUI

/// Wherever you are, or any city we've painted. Each painted place shows its own painting
/// for this moment, a small preview of what you'll see there.
struct PlacePicker: View {
    let choice: PlaceChoice
    let onChoose: (PlaceChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(title: "Current location", subtitle: "Wherever you are",
                        isOn: choice.isCurrent) {
                        Image(systemName: "location.fill")
                            .font(.title3)
                            .frame(width: 46, height: 62)
                            .background(.white.opacity(0.08), in: .rect(cornerRadius: 10))
                    } action: { pick(.current) }
                }

                Section("Painted places") {
                    ForEach(Place.painted) { p in
                        row(title: p.name, subtitle: p.subtitle, isOn: choice == .place(p)) {
                            thumbnail(p)
                        } action: { pick(.place(p)) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    private func pick(_ c: PlaceChoice) {
        onChoose(c)
        dismiss()
    }

    private func row<Thumb: View>(title: String, subtitle: String, isOn: Bool,
                                  @ViewBuilder thumb: () -> Thumb,
                                  action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                thumb()
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.title3, design: .serif))
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.white.opacity(0.06))
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    /// The place's painting for right now, in fair weather.
    @ViewBuilder
    private func thumbnail(_ p: Place) -> some View {
        let now = HourSample(date: Date(), airC: 15, humidity: 0.5, windMS: 2, gustMS: 3,
                             cloudCover: 0.3, uvIndex: 3, precipChance: 0, precipMMPerHour: 0,
                             sky: .partlyCloudy)
        if let s = SceneLibrary.scene(for: now, latitude: p.latitude, longitude: p.longitude, timeZone: p.timeZone) {
            Image(uiImage: s.image)
                .resizable()
                .scaledToFill()
                .frame(width: 46, height: 62)
                .clipShape(.rect(cornerRadius: 10))
        } else {
            RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.08)).frame(width: 46, height: 62)
        }
    }
}
