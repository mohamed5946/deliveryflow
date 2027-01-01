/// Compile-time elite-trial switch.
///
/// True ONLY when the build passes `--dart-define=ELITE_TRIAL=true`
/// (the elite-trial CI workflow does; the production workflow never
/// does). Because it is a const, trial-only UI is tree-shaken out of
/// production builds entirely — it is not merely hidden at runtime.
const bool kEliteTrial = bool.fromEnvironment('ELITE_TRIAL');
