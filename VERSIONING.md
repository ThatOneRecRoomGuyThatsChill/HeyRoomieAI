# Hey Roomie versioning

## Version numbers

- Keep the visible iOS app version (`CFBundleShortVersionString`) at `0.2` unless the owner explicitly asks to change the label shown in the app.
- Use semantic release tags in the form `vMAJOR.MINOR.PATCH`.
- Small fixes and tweaks increment PATCH: `0.5.1`, then `0.5.2`, and so on.
- A new set of meaningful features increments MINOR and resets PATCH: `0.6.0`.
- A major incompatible redesign or architecture change increments MAJOR: `1.0.0`.
- Increase the numeric iOS build number for every newly built IPA. Do not reuse a build number, even when rebuilding the same patch release.

## Current release

- Release tag: `v0.5.1`
- iOS build number: `501`
- Visible app version: `0.2`
