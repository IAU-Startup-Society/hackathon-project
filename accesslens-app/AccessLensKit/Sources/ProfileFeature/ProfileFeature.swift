/// ProfileFeature — needs profiles (AccessDNA): template picker, editor, profile list and the "For: Me" switcher chip
/// (04 §5.1–5.2, 08 §3–5). Profiles stay on this phone (ADR-014); the model and store live in Domain.
///
/// Entry points for the app target: `ProfilesModel` (inject with `.environment(model)`), `ProfilesView`,
/// `ProfileEditorView`, `ProfileSwitcherChip`.
public enum ProfileFeature {
    public static let isImplemented = true
}
