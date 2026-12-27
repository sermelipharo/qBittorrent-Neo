/// The system color of each tag category on the cards (`NameChipStyle`).
extension NameRuleCategory {
    var chipTint: NameChipTint {
        switch self {
        case .seasonEpisode, .volume: .red
        case .resolution: .blue
        case .hdr: .orange
        case .source: .purple
        case .videoCodec: .teal
        case .audio: .indigo
        case .audioLanguage: .green
        case .subtitles: .yellow
        case .edition: .brown
        case .platform, .version: .cyan
        case .region: .green
        case .format: .pink
        case .year, .releaseGroup, .hidden: .gray
        case .other: .mint
        }
    }
}
