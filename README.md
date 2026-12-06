# Hey Roomie — Android

Hey Roomie is an AI companion app featuring a Roomie character inspired by the creator's Rec Room Roomie design. This repository now contains the Android edition only.

**Current Android version:** 0.1  
**Platform:** Android  
**Application ID:** `com.heyroomie.android`

## Character design

- Use only character artwork and assets supplied by the creator. Do not download substitute Roomie images from the web.
- Roomie Assistant follows the original Roomie appearance.
- Roomie Vision uses the same rectangular body, antenna and dark side pieces, with larger hands, white glowing outlines around the eyes, a friendly mouth, and **no nose**.

## Planned capabilities

- Roomie Assistant for AI chat and voice interactions.
- Roomie Vision camera experience.
- Multiple AI providers, user-configurable API keys and selectable models.
- Funny content and humour features.
- Optional parental controls, disabled unless the user enables them.
- Ability to open installed Android apps and interact with supported features where Android permissions allow.
- Settings and an update interface.

## Android implementation

The native Android app is built with Kotlin and Jetpack Compose. Android system integrations must follow Android's role, permission and background-execution rules.

On compatible devices, the power-button long press may launch Roomie when the user selects it as the default digital assistant. Ordinary third-party apps cannot universally intercept a triple power-button press; Roomie Vision should use a supported shortcut or gesture.

## Build and install

Open the `android/` project in Android Studio. The GitHub Actions workflow at `.github/workflows/build-android.yml` builds a debug APK and uploads it as the artifact:

`HeyRoomie-Android-v0.1.apk`

A debug APK is suitable for testing and is not a signed production release.

## Current status

Version 0.1 is an initial Android scaffold. The current interface includes Assistant, Vision and Settings screens. AI provider connections, secure API-key management, actual camera analysis, humour features, parental-control enforcement and advanced app interaction still require implementation and testing. Do not treat planned features as completed.

## Privacy and security

- Never commit API keys, signing keys or local secrets to this repository.
- A key embedded in a distributed mobile app can be extracted. For public distribution, use a properly secured backend or a per-user API-key model.
- Camera, microphone and accessibility-related capabilities must request the appropriate Android permissions and explain their use.
- Parental controls are optional and should remain disabled unless explicitly enabled by the user.

## Releases

Android versioning is independent of any previous iOS builds. The Android app starts at **0.1**.
