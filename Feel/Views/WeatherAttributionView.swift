import SwiftUI
import WeatherKit

/// The Apple Weather mark, linking to Apple's legal and data-sources page.
/// Required by WeatherKit wherever its data is shown.
struct WeatherAttributionView: View {
    let attribution: WeatherAttribution
    var height: CGFloat = 12

    var body: some View {
        Link(destination: attribution.legalPageURL) {
            HStack(spacing: 6) {
                // The dark-background variant of the combined mark (white "Weather" mark).
                AsyncImage(url: attribution.combinedMarkDarkURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text(attribution.serviceName).font(.caption2.weight(.semibold))
                }
                .frame(height: height)
                Text("Data sources")
                    .font(.caption2)
                    .underline()
            }
            .foregroundStyle(.white.opacity(0.7))
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(attribution.serviceName). Data sources and legal information")
    }
}
