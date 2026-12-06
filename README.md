# Hey Roomie — iOS 15 / TrollStore starter

A Rec Room-inspired voice assistant starter for iOS 15.8.7. The project targets older devices such as iPhone 7 (A10 Fusion, 2 GB RAM).

## Current features
- SwiftUI neon dashboard and chat interface.
- Voice recognition using Apple's Speech framework; wake phrase: **Hey Roomie**.
- Spoken replies using AVSpeechSynthesizer.
- Network detection using Network.framework.
- Gemini online responses when Wi-Fi is available and a key has been added.
- Offline fallback for a small set of local commands (time, date, greetings, jokes, help).
- Gemini API key entered by the user and stored in iOS Keychain; it is not embedded in source code.

## Gemini setup
1. Revoke any Gemini API key previously pasted into a chat, shared, or committed to source control. Create a replacement in Google AI Studio.
2. Build and install the app, open the gear/settings screen, and paste the **new** key.
3. The app calls `gemini-3.1-flash-lite` using Google's `generateContent` REST endpoint and the `x-goog-api-key` header.
4. With Wi-Fi and a valid key, messages go to Gemini. Without a connection or key, the app uses its local command fallback.

The Gemini Free Tier has model-specific, changeable quotas and rate limits. It is not unlimited. Google states that content submitted on the Free Tier may be used to improve its products; do not send sensitive information. See https://ai.google.dev/gemini-api/docs/pricing.

## API key security
Keychain storage is safer than hardcoding a key in the IPA, but it does **not** make a client-side API key impossible to extract. Do not distribute an IPA containing your personal key. For a public/shared app, put the Gemini call behind a private backend proxy and keep the key on that server. Google recommends not exposing keys in client-side code: https://docs.cloud.google.com/docs/authentication/api-keys-best-practices.

## Build
- Open `HeyRoomie.xcodeproj` in Xcode on a Mac.
- Set the bundle identifier to a unique value you control.
- Set deployment target to iOS 15.0 or later.
- Ensure microphone and speech-recognition usage descriptions remain in `Info.plist`.
- Build for a physical iPhone 7 running iOS 15.8.7, then sign/install using your TrollStore workflow.

## Limitations
- This is source code, not a compiled/tested IPA. Building requires Xcode on macOS and testing on the actual device.
- iOS may suspend apps in the background. Continuous always-on wake-word listening cannot be guaranteed; wake detection is intended while the app is active.
- Offline mode is a command-based fallback, **not** a full local generative language model.
- Apple Speech recognition may use Apple's speech service depending on device settings and availability; it is not guaranteed to be fully offline.
- Internet is required for Gemini responses.
