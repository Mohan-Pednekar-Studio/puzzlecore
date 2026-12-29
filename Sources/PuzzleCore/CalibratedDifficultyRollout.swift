import PuzzleMechanics
/// The qualified recipe is available in signed internal native builds only.
/// Callers must also check the native build gate and local authority; these
/// flags do not authorize canonical, public, web or ranked activation.
public enum CalibratedDifficultyRollout {
    public static let localModesEnabled = true
    /// Local internal practice only; never authorizes a ranked provider.
    public static let leaguePreviewEnabled = true
}
