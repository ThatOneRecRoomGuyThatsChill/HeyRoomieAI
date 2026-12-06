# Hey Roomie — iOS companion app

Hey Roomie is an independent, fan-inspired companion app with a custom Roomie character. It is not an official Rec Room product and does not connect to Rec Room accounts or servers.

## Current implementation

- Chat with a Roomie-themed assistant using the Gemini API.
- Two interface layouts: the classic layout and an alternate layout with navigation/action buttons at the top and Roomie at the bottom.
- A confirmation step before typed messages and selected photos are sent to Google Gemini.
- Conversations stored locally on the device, with options to rename, reopen and delete them.
- Junior Mode prompt guidance (not a system-level parental filter).
- Web searches opened in the device's default browser; the search query is sent to Google when the user taps Search.
- Camera/photo selection through Apple's permission-based image picker.
- Voice input is staged in the composer; the user must tap Send and confirm before it is sent to Gemini.
- Gemini API key stored in iOS Keychain and sent in the `x-goog-api-key` request header, not in the URL.
- Update checker for public GitHub releases and TrollStore installation links.

## Build and install

- Open `HeyRoomie.xcodeproj` using Xcode on macOS.
- The current deployment target is **iOS 15.0**.
- The current build workflow compiles an unsigned arm64 app and packages a TrollStore-compatible IPA.
- The app has not been verified on every device or iOS version. Test on a real device before relying on it.

## Compatibility limitations

This codebase currently uses SwiftUI, `@StateObject`, async/await and iOS 15 APIs. It does **not** currently support iOS 12, 13 or 14. The iPod touch 6th generation, which cannot run iOS 15, is therefore not supported by this build. Supporting those older systems requires a substantial UIKit/legacy compatibility rewrite, not just changing the deployment target. iPhone 7 and iPod touch 7th generation need real-device validation.

## Privacy notes

- Conversation history is stored in local app storage on the device; there is no Hey Roomie account or Hey Roomie chat server.
- Typed messages and selected photos are not sent to Gemini until the user confirms the send action.
- Confirmed prompts and selected photos are sent to Google Gemini. Google's own data handling, logging and retention terms apply.
- Search terms are sent to Google when the user taps the browser-search button.
- Apple Speech recognition and iOS permission services may process data under Apple's own terms. Voice recognition is not guaranteed to be fully offline.
- The project does not intentionally include analytics, advertising SDKs or behavioural tracking.
- Do not send sensitive personal, medical, financial or children's information to external services.

## Features still requiring work before Hey Roomie 1.0

The richer avatar creator (layered facial features, clothing, hairstyles and accessories), a robust Junior Mode with parental controls, a fully integrated browser/search experience, stronger privacy review, and iOS 12–14 compatibility are not yet complete. The current Junior Mode is a prompt instruction only and must not be treated as a child-safety guarantee.

## API key security

A client-side API key can be extracted from a distributed app even when stored in Keychain. Do not distribute an IPA containing your personal key. For a public release, use a properly secured backend proxy or a per-user key model. Google API quotas and model availability can change; confirm the model is available for your Google AI Studio project.
