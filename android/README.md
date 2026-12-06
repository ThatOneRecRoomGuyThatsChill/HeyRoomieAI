# Roomie AI for Android

**Version:** 0.1 (initial project scaffold)

A native Android edition of Roomie AI, maintained separately from the existing iOS app in this repository.

## Character design
- Roomie Assistant uses the creator-supplied original Roomie design.
- Roomie Vision keeps the same rectangular body, antenna and dark side pieces, with larger articulated hands and white glowing eye outlines.
- **Roomie Vision has no nose.** Keep the friendly mouth and original expression.
- Do not fetch character artwork from the web. Use only creator-supplied project assets.

## Planned capabilities
- AI chat and voice assistant.
- Roomie Vision camera experience.
- Multiple AI providers, user-supplied API keys, and selectable models.
- Funny content and humour mode.
- Optional parental controls, off unless enabled.
- Android app launching and supported app interactions.
- Settings and update screen.

## Android implementation
Target stack: Kotlin, Jetpack Compose, AndroidX, Room database and Android Keystore-backed secret storage.

System-level features must follow Android's permission and role model. Holding the power button can be supported through the Android default-assistant role on compatible devices. A triple-power-button gesture is not available to ordinary third-party apps; Roomie Vision should use a supported shortcut/gesture instead.

## Status
This is the 0.1 planning scaffold. Planned capabilities are not represented as completed until implemented and tested. Never commit API keys, signing keys, or local secrets.

## Development
Open the Android module in Android Studio when its Gradle project files are added. Add provider credentials locally through app settings; never commit secrets.

## Versioning
The Android app starts at 0.1 independently of the iOS app's version.