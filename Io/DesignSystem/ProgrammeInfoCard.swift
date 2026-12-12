import SwiftUI

struct ProgrammeInfoCard<Action: View>: View {
    let title: String
    let metadata: String?
    let lead: String?
    let programme: Programme?
    let playbackStatus: String?
    let action: Action

    init(title: String, metadata: String?, lead: String? = nil, programme: Programme? = nil,
         playbackStatus: String? = nil, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.title = title
        self.metadata = metadata
        self.lead = lead
        self.programme = programme
        self.playbackStatus = playbackStatus
        self.action = action()
    }

    var body: some View {
        let description = Programme.plainDescription(lead)
        let synopsis = description.isEmpty ? (programme?.descriptionText ?? "") : description
        HStack(alignment: .top, spacing: IoDesign.Space.xLarge) {
            ProgrammeArtwork(url: programme?.imageURL) {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "tv").font(IoDesign.sectionTitle).foregroundStyle(.secondary)
                }
            }
            .frame(width: IoDesign.scheduleArtworkWidth, height: IoDesign.scheduleArtworkHeight)
            .clipShape(RoundedRectangle(cornerRadius: IoDesign.scheduleGridCornerRadius))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: IoDesign.Space.medium) {
                VStack(alignment: .leading, spacing: IoDesign.sectionHeadingGap) {
                    Text(title)
                        .font(IoDesign.scheduleDetailTitle)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    if !synopsis.isEmpty {
                        Text(synopsis)
                            .font(IoDesign.body)
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(2)
                            .frame(maxWidth: IoDesign.programmeInfoDescriptionMaxWidth, alignment: .leading)
                    }
                }
                if let metadata, !metadata.isEmpty {
                    Text(metadata)
                        .font(IoDesign.metadata)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let playbackStatus {
                    Text(playbackStatus)
                        .font(IoDesign.metadata)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("guide-playback-status")
                }
                if let availability = programme?.replayAvailabilityLabel() {
                    Text(availability)
                        .font(IoDesign.metadata)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            action
        }
        .padding(IoDesign.programmeInfoContentInset)
        .glassEffect(in: .rect(cornerRadius: IoDesign.cardCornerRadius))
    }
}

struct ProgrammeInfoButton: View {
    var accessibilityID = "player-programme-info"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Title()
        }
        .ioCustomButtonFocus()
        .accessibilityIdentifier(accessibilityID)
        .fixedSize()
        .frame(height: IoDesign.scheduleArtworkHeight)
    }

    private struct Title: View {
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            IoCardActionLabel(title: String(localized: "action.programmeInfo"), systemImage: "info.circle")
                .labelStyle(ProgrammeInfoLabelStyle())
                .foregroundStyle(isFocused ? .black : .white)
                .padding(.horizontal, 30)
                .padding(.vertical, IoDesign.Space.medium + IoDesign.Space.xSmall)
                .background {
                    // Match the guide's neutral capsule over any video backdrop.
                    Capsule()
                        .fill(isFocused ? Color(white: 0.95) : Color(white: 0.28))
                        .padding(isFocused ? -4 : 0)
                }
        }
    }

    private struct ProgrammeInfoLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: IoDesign.Space.medium) {
                configuration.icon
                configuration.title
            }
        }
    }
}
