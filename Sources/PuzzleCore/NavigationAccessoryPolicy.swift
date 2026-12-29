import PuzzleMechanics
/// Read-only selection shared by the Classic and native navigation accessories.
public enum NavigationAccessoryPolicy {
    public enum Cue: Equatable, Sendable { case leagueResume, soloResume, discovery }

    public static func choose(playing: Bool, permitted: Bool, activeLeague: Bool,
                              onLeague: Bool, soloResume: Bool, onAtlas: Bool,
                              readyDiscoveries: Int) -> Cue? {
        guard !playing, permitted else { return nil }
        // The running League clock takes precedence. Its own landing already has Resume.
        if activeLeague { return onLeague ? nil : .leagueResume }
        if soloResume { return .soloResume }
        if onAtlas && readyDiscoveries > 0 { return .discovery }
        return nil
    }
}
