# Hey Roomie — iOS companion app

Hey Roomie is an independent, fan-inspired AI companion app with an original Roomie character. It is not an official Rec Room product and does not connect to Rec Room accounts or servers.

## Included in the current development build

- Gemini assistant chat, with a confirmation step before typed messages or selected photos are sent to Google.
- Two layouts: classic layout and an alternate layout with navigation/action buttons at the top and Roomie at the bottom.
- Conversations saved locally on the device. Users can name, reopen and delete chats.
- A custom 2D game-style avatar creator with selectable skin tones, hairstyles, hair colours, clothing styles, clothing colours and accessories. Avatar choices are saved locally and can be reset.
- Junior Mode settings protected by a parent PIN stored in iOS Keychain.
- Parent settings to enable Junior Mode, use stricter AI prompt guidance, and block web search, photo questions and voice input while Junior Mode is active.
- Web searches opened in the user's default browser; the search query is sent to Google only after the user taps Search.
- Voice input is placed in the composer for review; the user must tap Send and confirm before it is sent to Gemini.
- Gemini API key stored in iOS Keychain and sent in the `x-goog-api-key` request header, not in the URL.
- Public GitHub release checker and TrollStore installation links.

## Build and install

- Open `HeyRoomie.xcodeproj` using Xcode on macOS.
- The current deployment target is **iOS 15.0**.
- The build workflow compiles an unsigned arm64 app and packages a TrollStore-compatible IPA.
- The development build has not been verified on every device or iOS version. Test on a real device before relying on it.

## Compatibility limitations

This codebase uses SwiftUI, `@StateObject`, async/await, and iOS 15 SwiftUI APIs. It does **not** currently support iOS 12, 13 or 14. The iPod touch 6th generation, which cannot run iOS 15, is therefore not supported by this build. Supporting iOS 12–14 requires a separate UIKit/legacy implementation and replacement of newer concurrency and UI APIs; changing only the deployment target would not work. iPhone 7 and iPod touch 7th generation still require physical-device testing.

## Junior Mode limitations

Parent PIN controls are app-level restrictions. They are not integrated with Apple's Screen Time or Family Controls APIs, do not restrict other apps or device-wide browser access, and cannot guarantee that Gemini will always produce safe or age-appropriate content. A child using the device may still access system-level features outside this app. Parents should configure the PIN before handing the device to a child and use iOS parental controls as well.

## Privacy notes

- Conversations and avatar settings are stored locally in app storage; there is no Hey Roomie account or Hey Roomie chat server.
- Parent PIN is stored in iOS Keychain.
- Typed prompts and selected photos are not sent to Gemini until the user confirms.
- Confirmed prompts and selected photos are sent to Google Gemini; Google's own data handling, logging and retention terms apply.
- Search terms are sent to Google when the user taps the browser-search button.
- Apple Speech recognition and iOS permission services may process data under Apple's own terms. Voice recognition is not guaranteed to be fully offline.
- The project does not intentionally include analytics, advertising SDKs or behavioural tracking.
- Do not send sensitive personal, medical, financial or children's information to external services.

## Still required before Hey Roomie 1.0

- A separate, tested iOS 12–14 implementation, including iPod touch 6th generation support.
- Physical-device testing on iPhone 7 and iPod touch 7th generation.
- Further refinement and accessibility testing of the avatar creator.
- Stronger parental safeguards, potentially including Apple's managed parental-control APIs where the distribution model and entitlements permit.
- A full privacy and security review, including local chat-storage protection and API-key distribution strategy.
- End-to-end testing of consent prompts, local chat persistence, avatar persistence, update checks and TrollStore installation.

## API key security

A client-side API key can be extracted from a distributed app even when it is stored in Keychain. Do not distribute an IPA containing your personal key. For a public release, use a properly secured backend proxy or a per-user key model. Google API quotas and model availability can change; confirm the selected model is available for your Google AI Studio project.
