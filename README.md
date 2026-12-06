# Hey Roomie — iOS companion app

Hey Roomie is an independent, fan-inspired AI companion app with an original Roomie character. It is not an official Rec Room product and does not connect to Rec Room accounts or servers.

## Two builds are provided

### Modern app — iOS 15 and later
The main SwiftUI application includes:
- Gemini assistant chat through Google's Interactions API, with a confirmation step before typed messages or selected photos are sent to Google. Recent local chat history is replayed with each request, and server-side interaction storage is disabled.
- Two layouts: classic layout and an alternate layout with navigation/action buttons at the top and Roomie at the bottom.
- Conversations saved locally on the device. Users can name, reopen and delete chats.
- A custom 2D game-style avatar creator with selectable skin tones, facial expressions, hairstyles, hair colours, clothing styles, clothing colours and accessories. Avatar choices are saved locally and can be reset.
- Junior Mode settings protected by a parent PIN stored in iOS Keychain.
- Parent settings to enable Junior Mode, use stricter AI prompt guidance, and block web search, photo questions and voice input while Junior Mode is active.
- Web searches opened in the user's default browser; the search query is sent to Google only after the user taps Search.
- A direct website opener for addresses entered by the user.
- A local delete-all-chats control.
- Voice input is placed in the composer for review; the user must tap Send and confirm before it is sent to Gemini.
- Gemini API key stored in iOS Keychain and sent in the `x-goog-api-key` request header, not in the URL. HTTP errors include redirect details when the service returns a redirect.

### Legacy app — iOS 12 and later
A separate UIKit-only build is included for older devices:
- Designed to build with minimum deployment target iOS 12.0, without SwiftUI or Swift concurrency.
- Basic Roomie chat with message confirmation before sending to Gemini.
- Local saved conversations with open, rename and delete actions.
- Customisable avatar with skin tone, hairstyle, hair colour, clothing style/colour and accessories.
- Parent PIN controls to enable Junior Mode and allow/block web search, photo questions and voice input.
- Web search through the device browser.
- Speech recognition puts the transcript into the composer for review; it is not automatically sent.
- Selected photos are sent only after explicit confirmation.

The legacy app is a simpler companion implementation and does not have feature parity with the modern app. Its IPA is unsigned and must be signed/sideloaded with a tool such as AltServer. TrollStore does not support iOS 12. AltServer's direct IPA sideloading supports iOS 9.3 or later, but free-account sideloads need to be reinstalled every 7 days. Physical-device validation is still required, particularly on iPod touch 6th generation.

## iPhone 7 interface

The compact-screen redesign has been reverted. The modern app uses the previous interface again, while retaining the optional top-buttons / Roomie-at-the-bottom layout. The updater selects the modern TrollStore IPA, not the iOS 12 legacy IPA.

## Build and install

- Modern project: `HeyRoomie.xcodeproj`, scheme `HeyRoomie`, deployment target iOS 15.0.
- Legacy project: `Legacy/HeyRoomieLegacy.xcodeproj`, scheme `HeyRoomieLegacy`, deployment target iOS 12.0.
- The GitHub Actions workflow builds both as unsigned arm64 apps. The modern IPA can be installed with TrollStore on supported firmware; the iOS 12 legacy IPA needs ordinary signing/sideloading (for example, AltServer).
- The app has not been physically tested on every supported device or iOS version. A successful simulator/device-targeted build is not proof of runtime behaviour.

## Junior Mode limitations

Parent PIN controls are app-level restrictions. They are not integrated with Apple's Screen Time or Family Controls APIs, do not restrict other apps or device-wide browser access, and cannot guarantee that Gemini will always produce safe or age-appropriate content. Parents should configure the PIN before handing a device to a child and use iOS parental controls as well.

## Privacy notes

- Conversations and avatar settings are stored locally in app storage; there is no Hey Roomie account or Hey Roomie chat server.
- Parent PIN is stored in iOS Keychain.
- Typed prompts and selected photos are not sent to Gemini until the user confirms.
- Confirmed prompts and selected photos are sent to Google Gemini for inference. The Interactions API request sets `store=false`, so it opts out of server-side interaction storage; Google's service processing terms still apply.
- Search terms are sent to Google when the user taps the browser-search button.
- Apple Speech recognition and iOS permission services may process data under Apple's own terms. Voice recognition is not guaranteed to be fully offline.
- The project does not intentionally include analytics, advertising SDKs or behavioural tracking.
- Do not send sensitive personal, medical, financial or children's information to external services.

## Still required before Hey Roomie 1.0

- Physical-device testing on iPhone 7, iPod touch 6th generation and iPod touch 7th generation.
- Further refinement and accessibility testing of both avatar editors.
- Stronger parental safeguards, potentially including Apple's managed parental-control APIs where the distribution model and entitlements permit.
- A full privacy and security review, including local chat-storage protection and API-key distribution strategy.
- End-to-end testing of consent prompts, local chat persistence, avatar persistence, update checks and TrollStore installation.

## API key security

A client-side API key can be extracted from a distributed app even when stored in Keychain. Do not distribute an IPA containing your personal key. For a public release, use a properly secured backend proxy or a per-user key model. Google API quotas and model availability can change; confirm the selected model is available for your Google AI Studio project.
