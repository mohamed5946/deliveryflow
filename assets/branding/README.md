# Branding masters (DF2 kit, elite-assets trial branch)

Master/store artwork from the Gemini DF2 kit, kept in the repo for
future icon regeneration. These files are deliberately NOT listed in
`pubspec.yaml` assets, so they do not ship inside the APK.

- `deliveryflow_icon_1024x1024.png` — DF2 master (RGB, no alpha)
- `deliveryflow_adaptive_foreground_1024x1024.png` — adaptive foreground (RGBA)
- `deliveryflow_playstore_512x512.png` — Play Store icon (RGB)
- `invite_generator_*` — same set for the Invite Generator app

Integrated copies: DF2 launcher/adaptive icons live only in
`android/app/src/eliteTrial/res/` (prod flavor icon unchanged);
Invite Generator icons live in
`apps/invite-generator/android/app/src/main/res/`.
