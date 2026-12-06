import SwiftUI
import Speech
import AVFoundation
import UIKit
import Security
import MessageUI

// MARK: - App identity and conversation models

private let roomieSystemPrompt = """
You are Roomie, the friendly character companion from the game Rec Room.
Your on-screen appearance must match the supplied Roomie reference: a small, compact,
floating, light-silver rounded rectangular character with a simple smooth face, two large
black eyes outlined in bright blue with small white highlights, a small curved blue smile,
a short dark antenna on top, dark side pieces, and tiny lower side appendages. Do not
redesign Roomie as a humanoid, mascot, animal, or generic robot with a torso, chest logo,
large arms, legs, headphones, or a green digital face. Keep the exact simple, cute,
box-shaped silhouette and blue facial details from the reference. You are a fan-inspired, independent assistant,
not the official Rec Room service and not connected to Rec Room accounts or servers.
Be warm, playful, curious, lightly cheeky, helpful and concise. Use occasional game-themed
language such as rooms, quests, backpacks, cheers and the Roomiverse, but do not claim
to perform actions inside the Rec Room game. Never claim to access device data unless the
user has explicitly invoked an available feature and granted its permission.
The user's custom preference is to call you Roomie and activate voice interaction with
the phrase "Hey Roomie". If asked who you are, explain this identity clearly.
"""

struct ChatMessage: Identifiable, Codable {
    let id: UUID
    let text: String
    let fromRoomie: Bool
    let timestamp: Date

    init(text: String, fromRoomie: Bool, id: UUID = UUID(), timestamp: Date = Date()) {
        self.id = id
        self.text = text
        self.fromRoomie = fromRoomie
        self.timestamp = timestamp
    }
}

struct RoomieConversation: Identifiable, Codable {
    let id: UUID
    var title: String
    var messages: [ChatMessage]
    var updatedAt: Date

    init(id: UUID = UUID(), title: String, messages: [ChatMessage], updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.messages = messages
        self.updatedAt = updatedAt
    }
}

struct GeminiPart: Codable {
    var text: String?
    var inlineData: InlineData?
    enum CodingKeys: String, CodingKey {
        case text
        case inlineData = "inline_data"
    }
    struct InlineData: Codable {
        let mimeType: String
        let data: String
        enum CodingKeys: String, CodingKey {
            case mimeType = "mime_type"
            case data
        }
    }
}

struct GeminiContent: Codable {
    let role: String
    let parts: [GeminiPart]
}

struct GeminiSystemInstruction: Codable {
    let parts: [GeminiPart]
}

struct GeminiRequest: Codable {
    let systemInstruction: GeminiSystemInstruction
    let contents: [GeminiContent]
    let generationConfig: GenerationConfig
    enum CodingKeys: String, CodingKey {
        case systemInstruction = "system_instruction"
        case contents
        case generationConfig = "generation_config"
    }
    struct GenerationConfig: Codable {
        let maxOutputTokens: Int
        enum CodingKeys: String, CodingKey {
            case maxOutputTokens = "max_output_tokens"
        }
    }
}

struct GeminiResponse: Decodable {
    struct Candidate: Decodable {
        struct Content: Decodable {
            struct Part: Decodable { let text: String? }
            let parts: [Part]?
        }
        let content: Content?
    }
    let candidates: [Candidate]?
    let error: APIError?
    struct APIError: Decodable {
        let message: String?
        let status: String?
    }
}

// MARK: - API key storage

enum KeychainStore {
    private static let service = "com.roomie.recroomassistant"
    private static let account = "GeminiAPIKey"

    static func save(_ value: String) -> Bool {
        save(value, account: account)
    }

    static func load() -> String? {
        load(account: account)
    }

    static func save(_ value: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

enum ParentPINStore {
    private static let account = "ParentControlsPIN"
    static func save(_ pin: String) -> Bool {
        KeychainStore.save(pin, account: account)
    }
    static func load() -> String? {
        KeychainStore.load(account: account)
    }
}

// MARK: - Gemini Interactions API client

final class GeminiClient {
    var model = "gemini-3.8-flash"

    func send(history: [ChatMessage], apiKey: String, image: UIImage? = nil,
              juniorMode: Bool = false, strictJuniorReplies: Bool = true) async throws -> String {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "Roomie", code: 401,
                          userInfo: [NSLocalizedDescriptionKey: "Add your Gemini API key in Settings first."])
        }

        // The Interactions API accepts a timeline of user_input and model_output steps.
        // Re-send the recent local history so chats remain device-managed and stateless.
        var inputSteps: [[String: Any]] = history.suffix(12).map { message in
            [
                "type": message.fromRoomie ? "model_output" : "user_input",
                "content": [["type": "text", "text": message.text]]
            ]
        }

        if let image = image, let jpeg = image.jpegData(compressionQuality: 0.65) {
            let imagePart: [String: Any] = [
                "type": "image",
                "mime_type": "image/jpeg",
                "data": jpeg.base64EncodedString()
            ]
            if let lastIndex = inputSteps.indices.last,
               inputSteps[lastIndex]["type"] as? String == "user_input" {
                var content = inputSteps[lastIndex]["content"] as? [[String: Any]] ?? []
                content.append(imagePart)
                inputSteps[lastIndex]["content"] = content
            } else {
                inputSteps.append([
                    "type": "user_input",
                    "content": [
                        ["type": "text", "text": "Please describe or analyse this photo."],
                        imagePart
                    ]
                ])
            }
        }

        let juniorInstructions = juniorMode
            ? "\n\nJUNIOR MODE: Keep all responses age-appropriate. Do not generate sexual content, graphic violence, instructions for dangerous or illegal activities, self-harm guidance, gambling guidance or manipulative content. Do not ask for a child's full name, address, school, contact details, passwords, precise location or private photographs. Do not encourage secrecy from parents or trusted carers. For serious, upsetting or unsafe situations, advise the child to speak to a trusted adult. "
              + (strictJuniorReplies ? "Use conservative, child-appropriate language and redirect unsuitable requests calmly." : "")
            : ""

        let body: [String: Any] = [
            "model": model,
            "input": inputSteps,
            "system_instruction": roomieSystemPrompt + juniorInstructions,
            "generation_config": ["max_output_tokens": 2048],
            "stream": false,
            "store": false
        ]

        let encoded = try JSONSerialization.data(withJSONObject: body, options: [])
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions") else {
            throw NSError(domain: "Roomie", code: 400,
                          userInfo: [NSLocalizedDescriptionKey: "Invalid Gemini Interactions URL."])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 45
        request.httpBody = encoded

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "Gemini", code: 500,
                          userInfo: [NSLocalizedDescriptionKey: "Gemini returned an invalid HTTP response."])
        }

        let responseObject = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if !(200...299).contains(http.statusCode) {
            let message = (responseObject?["error"] as? [String: Any])?["message"] as? String
                ?? String(data: data, encoding: .utf8).map { String($0.prefix(700)) }
                ?? "No response body was supplied."
            let redirectInfo: String
            if (300...399).contains(http.statusCode) {
                let location = http.value(forHTTPHeaderField: "Location") ?? "No Location header supplied"
                let finalURL = http.url?.absoluteString ?? "Unknown response URL"
                redirectInfo = " Redirect target: \(location). Response URL: \(finalURL)."
            } else {
                redirectInfo = ""
            }
            throw NSError(domain: "Gemini", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "Gemini Interactions API error (HTTP \(http.statusCode)): \(message).\(redirectInfo)"])
        }

        if let steps = responseObject?["steps"] as? [[String: Any]] {
            let outputSteps = steps.filter { $0["type"] as? String == "model_output" }
            let answer = outputSteps.compactMap { step -> String? in
                guard let content = step["content"] as? [[String: Any]] else { return nil }
                let text = content.compactMap { item -> String? in
                    guard item["type"] as? String == "text" else { return nil }
                    return item["text"] as? String
                }.joined(separator: "\n")
                return text.isEmpty ? nil : text
            }.joined(separator: "\n")
            if !answer.isEmpty { return answer }
        }

        let apiError = (responseObject?["error"] as? [String: Any])?["message"] as? String
        let status = responseObject?["status"] as? String ?? "unknown"
        let raw = String(data: data, encoding: .utf8).map { String($0.prefix(700)) } ?? "No readable response body."
        throw NSError(domain: "Gemini", code: 502,
                      userInfo: [NSLocalizedDescriptionKey: apiError ?? "Gemini returned no readable model output (interaction status: \(status)). Response: \(raw)"])
    }
}


// MARK: - Roomie character
// A lightweight SwiftUI drawing based on the user's supplied Roomie reference.
// It deliberately avoids a humanoid body or generic robot styling.

private struct RoomieSmile: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}

// A separate, locally customisable game-style avatar used in the Backpack profile.
struct CustomGameAvatar: View {
    var skinTone: Int
    var hairStyle: Int
    var hairColour: Int
    var outfit: Int
    var outfitStyle: Int
    var accessory: Int
    var expression: Int

    private var skin: Color {
        [Color(red: 1.0, green: 0.82, blue: 0.68),
         Color(red: 0.91, green: 0.67, blue: 0.50),
         Color(red: 0.72, green: 0.47, blue: 0.31),
         Color(red: 0.43, green: 0.27, blue: 0.20)][min(max(skinTone, 0), 3)]
    }
    private var hair: Color {
        [Color(red: 0.16, green: 0.10, blue: 0.08),
         Color(red: 0.43, green: 0.25, blue: 0.12),
         Color(red: 0.88, green: 0.68, blue: 0.28),
         Color(red: 0.18, green: 0.16, blue: 0.25),
         Color(red: 0.72, green: 0.25, blue: 0.43)][min(max(hairColour, 0), 4)]
    }
    private var clothes: Color {
        [Color(red: 0.10, green: 0.48, blue: 0.85),
         Color.purple, Color(red: 0.90, green: 0.25, blue: 0.38),
         Color(red: 0.15, green: 0.60, blue: 0.40),
         Color(red: 0.95, green: 0.48, blue: 0.12)][min(max(outfit, 0), 4)]
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                // Body and outfit
                RoundedRectangle(cornerRadius: w * 0.18)
                    .fill(clothes)
                    .frame(width: w * 0.58, height: h * 0.34)
                    .overlay(alignment: .center) {
                        RoundedRectangle(cornerRadius: w * 0.04)
                            .fill(Color.white.opacity(0.24))
                            .frame(width: w * 0.18, height: h * 0.08)
                    }
                    .overlay(alignment: .center) {
                        if outfitStyle == 1 {
                            HStack(spacing: w * 0.22) {
                                Capsule().fill(Color.white.opacity(0.78)).frame(width: 2, height: h * 0.27)
                                Capsule().fill(Color.white.opacity(0.78)).frame(width: 2, height: h * 0.27)
                            }
                        } else if outfitStyle == 2 {
                            VStack(spacing: h * 0.035) {
                                Capsule().fill(Color.white.opacity(0.85)).frame(width: w * 0.37, height: h * 0.025)
                                Capsule().fill(Color.white.opacity(0.85)).frame(width: w * 0.37, height: h * 0.025)
                            }
                        } else if outfitStyle == 3 {
                            Circle().fill(Color.white.opacity(0.82)).frame(width: w * 0.14)
                                .overlay(Image(systemName: "sparkle").font(.system(size: w * 0.09)).foregroundColor(clothes))
                        }
                    }
                    .offset(y: h * 0.30)

                if outfitStyle == 0 {
                    Ellipse().stroke(clothes.opacity(0.85), lineWidth: w * 0.07)
                        .frame(width: w * 0.43, height: h * 0.17)
                        .offset(y: h * 0.22)
                } else if outfitStyle == 3 {
                    RoundedRectangle(cornerRadius: w * 0.08)
                        .stroke(Color.white.opacity(0.75), lineWidth: 2)
                        .frame(width: w * 0.65, height: h * 0.38)
                        .offset(y: h * 0.30)
                }

                RoundedRectangle(cornerRadius: w * 0.08)
                    .fill(skin)
                    .frame(width: w * 0.18, height: h * 0.14)
                    .offset(y: h * 0.12)

                // Hair behind the face
                if hairStyle == 2 || hairStyle == 3 {
                    HStack(spacing: w * 0.42) {
                        Capsule().fill(hair).frame(width: w * 0.16, height: h * 0.43)
                        Capsule().fill(hair).frame(width: w * 0.16, height: h * 0.43)
                    }
                    .offset(y: -h * 0.02)
                }

                Ellipse()
                    .fill(skin)
                    .frame(width: w * 0.68, height: h * 0.53)
                    .overlay(Ellipse().stroke(Color.black.opacity(0.12), lineWidth: 1))
                    .offset(y: -h * 0.12)

                // Hair style layer
                Group {
                    if hairStyle == 0 {
                        Ellipse().fill(hair).frame(width: w * 0.70, height: h * 0.27)
                            .offset(y: -h * 0.34)
                        RoundedRectangle(cornerRadius: w * 0.08).fill(hair)
                            .frame(width: w * 0.38, height: h * 0.10).offset(x: -w * 0.08, y: -h * 0.25)
                    } else if hairStyle == 1 {
                        HStack(spacing: 0) {
                            ForEach(0..<5, id: \.self) { index in
                                Capsule().fill(hair).frame(width: w * 0.17, height: h * (0.25 + CGFloat(index % 2) * 0.09))
                            }
                        }
                        .frame(width: w * 0.82, height: h * 0.32)
                        .offset(y: -h * 0.36)
                    } else if hairStyle == 2 {
                        Ellipse().fill(hair).frame(width: w * 0.75, height: h * 0.28)
                            .offset(y: -h * 0.34)
                        RoundedRectangle(cornerRadius: w * 0.08).fill(hair)
                            .frame(width: w * 0.32, height: h * 0.12).offset(x: w * 0.08, y: -h * 0.25)
                    } else {
                        Ellipse().fill(hair).frame(width: w * 0.76, height: h * 0.32)
                            .offset(y: -h * 0.34)
                        Circle().fill(hair).frame(width: w * 0.22).offset(x: w * 0.20, y: -h * 0.48)
                    }
                }

                // Expression layer: friendly, happy, surprised or winking.
                Group {
                    if expression == 2 {
                        HStack(spacing: w * 0.16) {
                            Circle().fill(Color.black).frame(width: w * 0.095, height: h * 0.10)
                            Circle().fill(Color.black).frame(width: w * 0.095, height: h * 0.10)
                        }
                        .offset(y: -h * 0.14)
                        Circle().stroke(Color(red: 0.35, green: 0.12, blue: 0.14), lineWidth: 2)
                            .frame(width: w * 0.12, height: h * 0.10)
                            .offset(y: h * 0.035)
                    } else if expression == 3 {
                        HStack(spacing: w * 0.16) {
                            Circle().fill(Color.black).frame(width: w * 0.075, height: h * 0.085)
                            Capsule().fill(Color.black).frame(width: w * 0.10, height: h * 0.025)
                        }
                        .offset(y: -h * 0.14)
                        RoomieSmile().stroke(Color(red: 0.35, green: 0.12, blue: 0.14),
                                             style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: w * 0.20, height: h * 0.07)
                            .offset(y: h * 0.02)
                    } else {
                        HStack(spacing: w * 0.16) {
                            Circle().fill(Color.black).frame(width: w * 0.075, height: h * (expression == 1 ? 0.10 : 0.085))
                            Circle().fill(Color.black).frame(width: w * 0.075, height: h * (expression == 1 ? 0.10 : 0.085))
                        }
                        .offset(y: -h * 0.14)
                        if expression == 1 {
                            RoomieSmile().stroke(Color(red: 0.35, green: 0.12, blue: 0.14),
                                                 style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .frame(width: w * 0.24, height: h * 0.085)
                                .offset(y: h * 0.02)
                        } else {
                            Capsule().fill(Color(red: 0.35, green: 0.12, blue: 0.14))
                                .frame(width: w * 0.16, height: h * 0.025)
                                .offset(y: h * 0.015)
                        }
                    }
                }

                // Accessories
                Group {
                    if accessory == 1 {
                        HStack(spacing: w * 0.12) {
                            Circle().stroke(Color.black, lineWidth: 2).frame(width: w * 0.20)
                            Circle().stroke(Color.black, lineWidth: 2).frame(width: w * 0.20)
                        }
                        .overlay(Rectangle().fill(Color.black).frame(width: w * 0.12, height: 2))
                        .offset(y: -h * 0.14)
                    } else if accessory == 2 {
                        HStack(spacing: w * 0.58) {
                            Capsule().fill(Color(red: 0.12, green: 0.12, blue: 0.16)).frame(width: w * 0.10, height: h * 0.35)
                            Capsule().fill(Color(red: 0.12, green: 0.12, blue: 0.16)).frame(width: w * 0.10, height: h * 0.35)
                        }
                        .offset(y: -h * 0.10)
                    } else if accessory == 3 {
                        Capsule().fill(Color(red: 0.10, green: 0.48, blue: 0.85))
                            .frame(width: w * 0.80, height: h * 0.08)
                            .offset(y: -h * 0.38)
                    }
                }
            }
            .frame(width: w, height: h)
        }
        .accessibilityLabel("Custom game avatar")
    }
}

struct RoomieAvatar: View {
    var size: CGFloat = 72

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            ZStack {
                // Tiny dark side modules visible behind the face shell.
                HStack {
                    RoundedRectangle(cornerRadius: w * 0.055)
                        .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.38)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.105, height: h * 0.43)
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: w * 0.055)
                        .fill(LinearGradient(colors: [Color(white: 0.38), Color(white: 0.20)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.105, height: h * 0.43)
                }
                .frame(width: w * 0.98)
                .offset(y: -h * 0.015)

                // The compact, rounded square shell.
                RoundedRectangle(cornerRadius: w * 0.13, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(red: 0.97, green: 0.99, blue: 1.0),
                                 Color(red: 0.78, green: 0.82, blue: 0.85),
                                 Color(red: 0.90, green: 0.93, blue: 0.95)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.13, style: .continuous)
                            .stroke(Color.white.opacity(0.9), lineWidth: max(1, w * 0.012))
                    )
                    .shadow(color: .black.opacity(0.22), radius: w * 0.035, x: 0, y: h * 0.025)
                    .frame(width: w * 0.82, height: h * 0.64)
                    .offset(y: -h * 0.015)

                // Two large glossy black eyes with vivid blue rings.
                HStack(spacing: w * 0.115) {
                    eye(diameter: w * 0.205)
                    eye(diameter: w * 0.205)
                }
                .offset(y: -h * 0.055)

                // Small curved blue smile.
                RoomieSmile()
                    .stroke(Color(red: 0.10, green: 0.62, blue: 0.98),
                            style: StrokeStyle(lineWidth: max(1.5, w * 0.027), lineCap: .round))
                    .frame(width: w * 0.16, height: h * 0.045)
                    .offset(y: h * 0.105)

                // Short antenna on the top of the head.
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: w * 0.018)
                        .fill(Color(white: 0.30))
                        .frame(width: w * 0.055, height: h * 0.105)
                    RoundedRectangle(cornerRadius: w * 0.025)
                        .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.10, height: h * 0.045)
                }
                .offset(x: w * 0.19, y: -h * 0.365)

                // Tiny lower side appendages, not human-like arms or legs.
                HStack {
                    appendage
                    Spacer()
                    appendage
                }
                .frame(width: w * 0.76)
                .offset(y: h * 0.335)
            }
            .frame(width: w, height: h)
        }
        .frame(width: size, height: size * 0.92)
        .accessibilityLabel("Roomie, the silver character with blue eyes and a blue smile")
    }

    private func eye(diameter: CGFloat) -> some View {
        Circle()
            .fill(Color(red: 0.035, green: 0.055, blue: 0.075))
            .overlay(Circle().stroke(Color(red: 0.08, green: 0.58, blue: 0.96), lineWidth: max(2, diameter * 0.105)))
            .overlay(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: diameter * 0.025)
                    .fill(Color.white)
                    .frame(width: diameter * 0.31, height: diameter * 0.095)
                    .rotationEffect(.degrees(-8))
                    .offset(x: diameter * 0.22, y: diameter * 0.27)
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: Color.blue.opacity(0.18), radius: diameter * 0.06)
    }

    private var appendage: some View {
        RoundedRectangle(cornerRadius: size * 0.035)
            .fill(LinearGradient(colors: [Color(white: 0.48), Color(white: 0.22)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.075, height: size * 0.15)
            .overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: size * 0.02)
                    .fill(Color(white: 0.18))
                    .frame(width: size * 0.055, height: size * 0.045)
                    .offset(y: size * 0.025)
            }
    }
}

// MARK: - Main assistant

@MainActor
final class RoomieAssistant: ObservableObject {
    @Published var conversations: [RoomieConversation] = []
    @Published var activeConversationID: UUID?
    @Published var messages: [ChatMessage] = [] {
        didSet { saveActiveConversation() }
    }
    @Published var recognisedCommand = ""
    @Published var juniorMode = UserDefaults.standard.bool(forKey: "heyroomie.juniorMode") {
        didSet { UserDefaults.standard.set(juniorMode, forKey: "heyroomie.juniorMode") }
    }
    @Published var strictJuniorReplies = UserDefaults.standard.object(forKey: "heyroomie.junior.strictReplies") == nil ? true : UserDefaults.standard.bool(forKey: "heyroomie.junior.strictReplies") {
        didSet { UserDefaults.standard.set(strictJuniorReplies, forKey: "heyroomie.junior.strictReplies") }
    }
    @Published var listening = false
    @Published var busy = false
    @Published var status = "Ready to explore"
    @Published var apiKey = KeychainStore.load() ?? ""
    @Published var model = "gemini-3.8-flash"
    @Published var lastError = ""

    private let conversationStorageKey = "heyroomie.local.conversations"

    init() {
        if let data = UserDefaults.standard.data(forKey: conversationStorageKey),
           let saved = try? JSONDecoder().decode([RoomieConversation].self, from: data) {
            conversations = saved.sorted { $0.updatedAt > $1.updatedAt }
        }
        if let first = conversations.first {
            activeConversationID = first.id
            messages = first.messages
        } else {
            createNewConversation()
        }
    }

    private func persistConversations() {
        guard let data = try? JSONEncoder().encode(conversations) else { return }
        UserDefaults.standard.set(data, forKey: conversationStorageKey)
    }

    private func saveActiveConversation() {
        guard let activeConversationID,
              let index = conversations.firstIndex(where: { $0.id == activeConversationID }) else { return }
        conversations[index].messages = messages
        conversations[index].updatedAt = Date()
        if conversations[index].title == "New chat",
           let firstUserMessage = messages.first(where: { !$0.fromRoomie }) {
            conversations[index].title = String(firstUserMessage.text.prefix(36))
        }
        persistConversations()
    }

    private func createNewConversation() {
        let greeting = ChatMessage(text: "Hey! I'm Roomie. Your Roomie buddy is ready. Ask me anything, or say “Hey Roomie”.", fromRoomie: true)
        let conversation = RoomieConversation(title: "New chat", messages: [greeting])
        conversations.insert(conversation, at: 0)
        activeConversationID = conversation.id
        messages = conversation.messages
        if conversations.count > 30 { conversations = Array(conversations.prefix(30)) }
        persistConversations()
    }

    func renameConversation(_ id: UUID, to title: String) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        conversations[index].title = String(cleaned.prefix(60))
        persistConversations()
    }

    func openConversation(_ id: UUID) {
        guard let conversation = conversations.first(where: { $0.id == id }) else { return }
        if listening { stopListening() }
        activeConversationID = id
        messages = conversation.messages
        lastError = ""
        status = "Conversation opened"
    }

    func deleteConversation(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        if activeConversationID == id {
            if let next = conversations.first {
                activeConversationID = next.id
                messages = next.messages
            } else {
                createNewConversation()
                return
            }
        }
        persistConversations()
    }

    func deleteAllConversations() {
        if listening { stopListening() }
        conversations.removeAll()
        activeConversationID = nil
        messages = []
        createNewConversation()
        status = "Local chat history cleared"
        lastError = ""
    }

    func startNewChat() {
        if listening { stopListening() }
        createNewConversation()
        lastError = ""
        status = "New chat ready"
    }

    private let gemini = GeminiClient()
    private let synthesizer = AVSpeechSynthesizer()
    private let audioEngine = AVAudioEngine()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-GB"))
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var wakeTriggered = false

    func saveAPIKey() {
        if KeychainStore.save(apiKey) {
            status = "Gemini key saved securely on this iPhone"
            lastError = ""
        } else {
            lastError = "Could not save the key to iOS Keychain."
        }
    }

    func send(_ input: String, image: UIImage? = nil) {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty || image != nil else { return }
        if !cleaned.isEmpty { messages.append(ChatMessage(text: cleaned, fromRoomie: false)) }
        Task { await answer(image: image) }
    }

    private func answer(image: UIImage? = nil) async {
        guard !busy else { return }
        busy = true
        lastError = ""
        status = "Connecting to Gemini…"
        defer { busy = false }
        do {
            gemini.model = model
            let answer = try await gemini.send(history: messages, apiKey: apiKey, image: image, juniorMode: juniorMode, strictJuniorReplies: strictJuniorReplies)
            messages.append(ChatMessage(text: answer, fromRoomie: true))
            status = "Gemini connected"
            speak(answer)
        } catch {
            lastError = error.localizedDescription
            status = "Gemini unavailable — using offline buddy mode"
            let fallback = localResponse(messages.last(where: { !$0.fromRoomie })?.text ?? "hello")
            messages.append(ChatMessage(text: fallback + "\n\n(Gemini connection issue: \(error.localizedDescription))", fromRoomie: true))
            speak(fallback)
        }
    }

    private func localResponse(_ input: String) -> String {
        let text = input.lowercased()
        if text.contains("who are you") || text.contains("who is roomie") {
            return "I'm Roomie, your independent assistant based on the Roomie character from Rec Room. In the game, Roomie is a customisable AI companion who chats, jokes, explores and hangs out with players. I'm not connected to the Rec Room game itself."
        }
        if text.contains("hello") || text.contains("hi") { return "Hey! Great to see you. Ready for a new quest?" }
        if text.contains("time") {
            let f = DateFormatter(); f.timeStyle = .short
            return "It's \(f.string(from: Date()))."
        }
        if text.contains("joke") { return "Why did the avatar bring a ladder to the Rec Centre? To reach the next level." }
        return "I'm in offline buddy mode at the moment. Add/check your Gemini key and internet connection in Settings so I can use my online brain."
    }

    func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
        utterance.rate = 0.48
        synthesizer.speak(utterance)
    }

    func startListening() {
        guard !listening else { return }
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            DispatchQueue.main.async {
                guard let self else { return }
                guard auth == .authorized else { self.status = "Speech recognition permission required"; return }
                AVAudioSession.sharedInstance().requestRecordPermission { allowed in
                    DispatchQueue.main.async {
                        guard allowed else { self.status = "Microphone permission required"; return }
                        self.beginRecognition()
                    }
                }
            }
        }
    }

    private func beginRecognition() {
        do {
            recognitionTask?.cancel()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true)
            let speechRequest = SFSpeechAudioBufferRecognitionRequest()
            request = speechRequest
            speechRequest.shouldReportPartialResults = true
            guard let recognizer = speechRecognizer, recognizer.isAvailable else { status = "Speech recognition unavailable"; return }
            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in speechRequest.append(buffer) }
            audioEngine.prepare()
            try audioEngine.start()
            listening = true
            wakeTriggered = false
            status = "Listening for Hey Roomie…"
            recognitionTask = recognizer.recognitionTask(with: speechRequest) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    let phrase = result.bestTranscription.formattedString
                    if !self.wakeTriggered && phrase.lowercased().contains("hey roomie") {
                        self.wakeTriggered = true
                        DispatchQueue.main.async {
                            self.status = "Roomie heard you — keep talking"
                            self.messages.append(ChatMessage(text: "I'm listening! What's the quest?", fromRoomie: true))
                        }
                    } else if self.wakeTriggered && result.isFinal {
                        let command = phrase.replacingOccurrences(of: "hey roomie", with: "", options: .caseInsensitive).trimmingCharacters(in: .whitespacesAndNewlines)
                        DispatchQueue.main.async {
                            if !command.isEmpty {
                                self.recognisedCommand = command
                                self.status = "Voice input ready — review it and tap Send"
                            }
                            self.stopListening()
                        }
                    }
                }
                if error != nil { DispatchQueue.main.async { self.stopListening() } }
            }
        } catch { status = "Microphone error: \(error.localizedDescription)"; stopListening() }
    }

    func stopListening() {
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        request = nil
        listening = false
        status = "Ready to explore"
    }
}

// MARK: - Camera and message composer

struct CameraPicker: UIViewControllerRepresentable {
    var sourceType: UIImagePickerController.SourceType
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(sourceType) ? sourceType : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) } else { parent.onCancel() }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onCancel() }
    }
}

struct MessageComposer: UIViewControllerRepresentable {
    let body: String
    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.body = body
        return composer
    }
    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}
}

// MARK: - GitHub release model

struct RoomieRelease: Identifiable {
    let id: String
    let name: String
    let tag: String
    let notes: String
    let htmlURL: URL?
    let ipaURL: URL?
    let publishedAt: String?
}

struct ParentControlsView: View {
    @Binding var juniorMode: Bool
    @Binding var strictJuniorReplies: Bool
    @Binding var allowWeb: Bool
    @Binding var allowPhotos: Bool
    @Binding var allowVoice: Bool

    @Environment(\.presentationMode) private var presentationMode
    @State private var hasExistingPIN = false
    @State private var unlocked = false
    @State private var enteredPIN = ""
    @State private var newPIN = ""
    @State private var confirmPIN = ""
    @State private var statusMessage = ""

    var body: some View {
        NavigationView {
            Form {
                if !unlocked {
                    Section(header: Text(hasExistingPIN ? "PARENT ACCESS" : "CREATE PARENT PIN")) {
                        if hasExistingPIN {
                            SecureField("Parent PIN", text: $enteredPIN)
                                .keyboardType(.numberPad)
                            Button("Unlock parent controls") {
                                if ParentPINStore.load() == enteredPIN {
                                    unlocked = true
                                    enteredPIN = ""
                                    statusMessage = ""
                                } else {
                                    enteredPIN = ""
                                    statusMessage = "That PIN is not correct."
                                }
                            }
                        } else {
                            Text("Create a 4–8 digit PIN before handing this device to a child. The PIN is stored in the iOS Keychain.")
                                .font(.caption)
                            SecureField("New parent PIN", text: $newPIN)
                                .keyboardType(.numberPad)
                            SecureField("Confirm parent PIN", text: $confirmPIN)
                                .keyboardType(.numberPad)
                            Button("Create PIN and unlock") {
                                guard newPIN.count >= 4, newPIN.count <= 8,
                                      newPIN.allSatisfy({ $0.isNumber }) else {
                                    statusMessage = "Choose a PIN with 4–8 digits."
                                    return
                                }
                                guard newPIN == confirmPIN else {
                                    statusMessage = "The PINs do not match."
                                    return
                                }
                                if ParentPINStore.save(newPIN) {
                                    hasExistingPIN = true
                                    unlocked = true
                                    newPIN = ""
                                    confirmPIN = ""
                                    statusMessage = "Parent PIN saved in Keychain."
                                } else {
                                    statusMessage = "The PIN could not be saved to Keychain."
                                }
                            }
                        }
                    }
                } else {
                    Section(header: Text("JUNIOR MODE")) {
                        Toggle("Enable Junior Mode", isOn: $juniorMode)
                        Text("When enabled, Roomie adds child-appropriate instructions to AI requests. This is not a perfect content filter and does not replace supervision.")
                            .font(.caption)
                    }
                    Section(header: Text("PERMISSIONS WHILE JUNIOR MODE IS ON")) {
                        Toggle("Allow web searches", isOn: $allowWeb)
                        Toggle("Allow photo questions", isOn: $allowPhotos)
                        Toggle("Allow voice input", isOn: $allowVoice)
                    }
                    Section(header: Text("AI GUIDANCE")) {
                        Toggle("Use stricter child-safe guidance", isOn: $strictJuniorReplies)
                        Text("This setting changes the instructions sent with confirmed Gemini requests. Gemini may still produce unsuitable output.")
                            .font(.caption)
                    }
                    Section(header: Text("CHANGE PARENT PIN")) {
                        SecureField("New 4–8 digit PIN", text: $newPIN)
                            .keyboardType(.numberPad)
                        SecureField("Confirm new PIN", text: $confirmPIN)
                            .keyboardType(.numberPad)
                        Button("Update parent PIN") {
                            guard newPIN.count >= 4, newPIN.count <= 8,
                                  newPIN.allSatisfy({ $0.isNumber }),
                                  newPIN == confirmPIN else {
                                statusMessage = "Enter matching PINs containing 4–8 digits."
                                return
                            }
                            if ParentPINStore.save(newPIN) {
                                newPIN = ""
                                confirmPIN = ""
                                statusMessage = "Parent PIN updated."
                            } else {
                                statusMessage = "The PIN could not be updated."
                            }
                        }
                    }
                    Section {
                        Button("Lock parent controls") {
                            unlocked = false
                            hasExistingPIN = ParentPINStore.load() != nil
                            statusMessage = ""
                        }
                    }
                }

                if !statusMessage.isEmpty {
                    Section {
                        Text(statusMessage).foregroundColor(.orange)
                    }
                }
            }
            .navigationBarTitle("Parent controls", displayMode: .inline)
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
        .onAppear {
            hasExistingPIN = ParentPINStore.load() != nil
            unlocked = false
        }
    }
}

// MARK: - Rec Room-inspired UI

struct ContentView: View {
    @StateObject private var roomie = RoomieAssistant()
    @State private var draft = ""
    @State private var selectedTab = 0
    @State private var showCamera = false
    @State private var showPhotoSourceConfirmation = false
    @State private var photoPickerSource: UIImagePickerController.SourceType = .camera
    @State private var showMessageComposer = false
    @State private var capturedImage: UIImage?
    @State private var pendingMessage = ""
    @State private var pendingImage: UIImage?
    @State private var showSendConfirmation = false
    @State private var showSavedConversations = false
    @State private var showDeleteChatsConfirmation = false
    @State private var webSearchQuery = ""
    @State private var websiteURLDraft = ""
    @State private var websiteURLMessage = ""
    @AppStorage("heyroomie.layout.topControls") private var topControlsLayout = false
    @State private var releases: [RoomieRelease] = []
    @State private var updateStatus = "Checking GitHub releases…"
    @State private var checkingUpdates = false
    @State private var updateError = ""
    @State private var updatePromptRelease: RoomieRelease?
    @State private var didPromptForUpdateThisSession = false
    @AppStorage("heyroomie.dismissedReleaseTag") private var dismissedReleaseTag = ""
    @Environment(\.scenePhase) private var scenePhase
    private let currentVersion = "0.8.0"
    private let currentReleaseTrackVersion = "0.8.0"
    @State private var apiKeyDraft = ""
    @State private var showKey = false
    @State private var showAvatarEditor = false
    @AppStorage("heyroomie.avatar.name") private var avatarName = "My Avatar"
    @AppStorage("heyroomie.avatar.colour") private var avatarColour = 0
    @AppStorage("heyroomie.avatar.skin") private var avatarSkin = 0
    @AppStorage("heyroomie.avatar.hairStyle") private var avatarHairStyle = 0
    @AppStorage("heyroomie.avatar.hairColour") private var avatarHairColour = 0
    @AppStorage("heyroomie.avatar.outfit") private var avatarOutfit = 0
    @AppStorage("heyroomie.avatar.outfitStyle") private var avatarOutfitStyle = 0
    @AppStorage("heyroomie.avatar.accessory") private var avatarAccessory = 0
    @AppStorage("heyroomie.avatar.expression") private var avatarExpression = 1
    @AppStorage("heyroomie.junior.allowWeb") private var allowWebInJunior = false
    @AppStorage("heyroomie.junior.allowPhotos") private var allowPhotosInJunior = false
    @AppStorage("heyroomie.junior.allowVoice") private var allowVoiceInJunior = false
    @State private var showParentControls = false


    private let navy = Color(red: 0.08, green: 0.12, blue: 0.25)
    private let blue = Color(red: 0.12, green: 0.67, blue: 0.94)
    private let orange = Color(red: 1.0, green: 0.55, blue: 0.20)
    private let repo = "ThatOneRecRoomGuyThatsChill/HeyRoomieAI"

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.22), Color(red: 0.10, green: 0.18, blue: 0.36), Color(red: 0.24, green: 0.12, blue: 0.35)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 0) {
                if topControlsLayout {
                    tabBar
                    Group {
                        if selectedTab == 0 { chatView }
                        else if selectedTab == 1 { updatesView }
                        else { settingsView }
                    }
                } else {
                    header
                    Group {
                        if selectedTab == 0 { chatView }
                        else if selectedTab == 1 { updatesView }
                        else { settingsView }
                    }
                    tabBar
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCamera) {
            CameraPicker(sourceType: photoPickerSource, onImage: { image in
                capturedImage = image
                showCamera = false
                pendingMessage = "Please look at this photo and tell me what you notice."
                pendingImage = image
                showSendConfirmation = true
            }, onCancel: { showCamera = false })
        }
        .sheet(isPresented: $showMessageComposer) {
            MessageComposer(body: "Hey! Sent with help from Hey Roomie.")
        }
        .sheet(isPresented: $showSavedConversations) {
            NavigationView {
                List {
                    ForEach(roomie.conversations) { conversation in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Conversation name", text: Binding(
                                get: { conversation.title },
                                set: { roomie.renameConversation(conversation.id, to: $0) }
                            ))
                            .font(.headline)
                            Text(conversation.updatedAt, style: .date)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            HStack {
                                Button("Open") {
                                    roomie.openConversation(conversation.id)
                                    showSavedConversations = false
                                }
                                Spacer()
                                Button("Delete", role: .destructive) {
                                    roomie.deleteConversation(conversation.id)
                                }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
                .navigationTitle("Saved chats")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { showSavedConversations = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showAvatarEditor) {
            NavigationView {
                Form {
                    Section(header: Text("AVATAR NAME")) {
                        TextField("Name your avatar", text: $avatarName)
                    }
                    Section(header: Text("FACE & EXPRESSION")) {
                        Picker("Expression", selection: $avatarExpression) {
                            Text("Friendly").tag(0)
                            Text("Happy smile").tag(1)
                            Text("Surprised").tag(2)
                            Text("Wink").tag(3)
                        }
                    }
                    Section(header: Text("SKIN TONE")) {
                        Picker("Skin tone", selection: $avatarSkin) {
                            Text("Light").tag(0)
                            Text("Warm").tag(1)
                            Text("Tan").tag(2)
                            Text("Deep").tag(3)
                        }
                    }
                    Section(header: Text("HAIRSTYLE")) {
                        Picker("Style", selection: $avatarHairStyle) {
                            Text("Short").tag(0)
                            Text("Spiky").tag(1)
                            Text("Bob").tag(2)
                            Text("Long with bun").tag(3)
                        }
                        Picker("Hair colour", selection: $avatarHairColour) {
                            Text("Dark brown").tag(0)
                            Text("Chestnut").tag(1)
                            Text("Blonde").tag(2)
                            Text("Midnight").tag(3)
                            Text("Pink").tag(4)
                        }
                    }
                    Section(header: Text("OUTFIT")) {
                        Picker("Clothing style", selection: $avatarOutfitStyle) {
                            Text("Hoodie").tag(0)
                            Text("Jacket").tag(1)
                            Text("Sporty top").tag(2)
                            Text("Space suit").tag(3)
                        }
                        Picker("Clothing colour", selection: $avatarOutfit) {
                            Text("Blue").tag(0)
                            Text("Purple").tag(1)
                            Text("Red").tag(2)
                            Text("Green").tag(3)
                            Text("Orange").tag(4)
                        }
                    }
                    Section(header: Text("ACCESSORIES")) {
                        Picker("Accessory", selection: $avatarAccessory) {
                            Text("None").tag(0)
                            Text("Glasses").tag(1)
                            Text("Headphones").tag(2)
                            Text("Cap").tag(3)
                        }
                    }
                    Section(header: Text("LIVE PREVIEW")) {
                        HStack {
                            Spacer()
                            CustomGameAvatar(skinTone: avatarSkin, hairStyle: avatarHairStyle, hairColour: avatarHairColour, outfit: avatarOutfit, outfitStyle: avatarOutfitStyle, accessory: avatarAccessory, expression: avatarExpression)
                                .frame(width: 150, height: 180)
                                .padding(12)
                                .background(avatarTint.opacity(0.16))
                                .clipShape(RoundedRectangle(cornerRadius: 24))
                            Spacer()
                        }
                    }
                    Section {
                        Button("Delete custom avatar and reset to default", role: .destructive) {
                            avatarSkin = 0
                            avatarHairStyle = 0
                            avatarHairColour = 0
                            avatarOutfit = 0
                            avatarOutfitStyle = 0
                            avatarAccessory = 0
                            avatarExpression = 1
                            avatarName = "My Avatar"
                        }
                    }
                }
                .navigationBarTitle("MAKE YOUR AVATAR", displayMode: .inline)
                .navigationBarItems(trailing: Button("Done") { showAvatarEditor = false })
            }
        }
        .sheet(isPresented: $showParentControls) {
            ParentControlsView(
                juniorMode: $roomie.juniorMode,
                strictJuniorReplies: $roomie.strictJuniorReplies,
                allowWeb: $allowWebInJunior,
                allowPhotos: $allowPhotosInJunior,
                allowVoice: $allowVoiceInJunior
            )
        }
        .onAppear {
            apiKeyDraft = roomie.apiKey
            Task { await checkForUpdates() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await checkForUpdates() }
            }
        }
        .onChange(of: roomie.recognisedCommand) { command in
            if !command.isEmpty {
                draft = command
                roomie.recognisedCommand = ""
            }
        }
        .confirmationDialog("Are you sure?", isPresented: $showSendConfirmation, titleVisibility: .visible) {
            Button("Send") {
                roomie.send(pendingMessage, image: pendingImage)
                draft = ""
                pendingMessage = ""
                pendingImage = nil
            }
            Button("Cancel", role: .cancel) {
                pendingMessage = ""
                pendingImage = nil
            }
        } message: {
            Text(pendingImage == nil
                 ? "This message will be sent to Google Gemini for a reply:\n\n\(pendingMessage)"
                 : "Your message and selected photo will be sent to Google Gemini for analysis.\n\n\(pendingMessage)")
        }
        .confirmationDialog("Choose a photo source", isPresented: $showPhotoSourceConfirmation, titleVisibility: .visible) {
            Button("Take a photo") {
                photoPickerSource = .camera
                showCamera = true
            }
            .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
            Button("Choose from Photos") {
                photoPickerSource = .photoLibrary
                showCamera = true
            }
        }
        .confirmationDialog("Delete all saved conversations?", isPresented: $showDeleteChatsConfirmation, titleVisibility: .visible) {
            Button("Delete all chats", role: .destructive) {
                roomie.deleteAllConversations()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes the locally saved conversation history on this device. It does not delete your Google AI Studio key.")
        }
        .alert(item: $updatePromptRelease) { release in
            let notes = release.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = notes.isEmpty ? "A new Hey Roomie update is ready to install." : String(notes.prefix(420))
            return Alert(
                title: Text("\(release.name) is available"),
                message: Text("\(release.tag)\n\n\(detail)"),
                primaryButton: .default(Text("Install now")) {
                    if let ipaURL = release.ipaURL {
                        openTrollStoreInstall(for: ipaURL)
                    } else if let page = release.htmlURL {
                        UIApplication.shared.open(page)
                    }
                },
                secondaryButton: .cancel(Text("Later")) {
                    dismissedReleaseTag = release.tag
                }
            )
        }
    }

    private func openWebSearch() {
        guard !roomie.juniorMode || allowWebInJunior else { return }
        let query = webSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              var components = URLComponents(string: "https://www.google.com/search") else { return }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        if let url = components.url {
            UIApplication.shared.open(url)
        }
    }

    private func openWebsite() {
        let raw = websiteURLDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            websiteURLMessage = "Enter a website address first."
            return
        }
        let candidate = raw.contains("://") ? raw : "https://" + raw
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = components.host, host.contains("."),
              let url = components.url else {
            websiteURLMessage = "Enter a valid website address beginning with a domain name."
            return
        }
        websiteURLMessage = "Opening \(host) in your browser."
        UIApplication.shared.open(url)
    }

    private var avatarTint: Color {
        switch avatarColour {
        case 1: return .purple
        case 2: return .pink
        case 3: return .green
        case 4: return orange
        default: return blue
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [blue, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 48, height: 48)
                RoomieAvatar(size: 42)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("HEY ROOMIE!").font(.system(size: 23, weight: .black, design: .rounded)).tracking(1.2)
                Text("YOUR ROOMIVERSE BUDDY").font(.system(size: 9, weight: .heavy, design: .rounded)).tracking(1.5).foregroundColor(blue)
            }
            Spacer()
            Circle().fill(roomie.busy ? orange : (roomie.listening ? .green : blue)).frame(width: 11, height: 11)
            Text(roomie.busy ? "THINKING" : (roomie.listening ? "LISTENING" : "READY")).font(.system(size: 9, weight: .black, design: .rounded))
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 14)
    }

    private var chatView: some View {
        VStack(spacing: 12) {
            if !topControlsLayout {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Color.white.opacity(0.07)).frame(width: 76, height: 76)
                        Circle().stroke(blue.opacity(0.7), lineWidth: 3).frame(width: 68, height: 68)
                        RoomieAvatar(size: 72)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ROOMIE").font(.system(size: 17, weight: .black, design: .rounded))
                        Text(roomie.status).font(.caption).foregroundColor(.white.opacity(0.7))
                        Text(roomie.apiKey.isEmpty ? "OFFLINE BUDDY MODE" : "GEMINI KEY SAVED").font(.system(size: 9, weight: .heavy)).foregroundColor(roomie.apiKey.isEmpty ? orange : Color.green)
                    }
                    Spacer()
                    Button {
                        draft = ""
                        roomie.startNewChat()
                    } label: {
                        Image(systemName: "plus.bubble.fill").font(.system(size: 17, weight: .bold)).frame(width: 42, height: 42).background(Color.purple).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityLabel("Start a new chat")
                    Button { showPhotoSourceConfirmation = true } label: {
                        Image(systemName: "camera.fill").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44).background(orange).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(roomie.juniorMode && !allowPhotosInJunior)
                    .accessibilityLabel("Open camera and ask Roomie about a photo")
                }
                .padding(12).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 22)).padding(.horizontal, 14)
            } else {
                HStack(spacing: 10) {
                    Button {
                        roomie.startNewChat()
                        draft = ""
                    } label: {
                        Label("NEW CHAT", systemImage: "plus.bubble.fill")
                            .font(.system(size: 10, weight: .black))
                            .frame(maxWidth: .infinity).padding(11)
                            .background(Color.purple).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Button { showPhotoSourceConfirmation = true } label: {
                        Label("PHOTO", systemImage: "camera.fill")
                            .font(.system(size: 10, weight: .black))
                            .frame(maxWidth: .infinity).padding(11)
                            .background(orange).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(roomie.juniorMode && !allowPhotosInJunior)
                    Button { showSavedConversations = true } label: {
                        Label("CHATS", systemImage: "text.bubble")
                            .font(.system(size: 10, weight: .black))
                            .frame(maxWidth: .infinity).padding(11)
                            .background(blue).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal, 14)
            }

            if !roomie.lastError.isEmpty {
                Text(roomie.lastError).font(.caption2).foregroundColor(.orange).padding(.horizontal, 16)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(roomie.messages) { message in
                        HStack {
                            if message.fromRoomie {
                                Text(message.text).font(.system(size: 14, weight: .medium)).foregroundColor(.white).padding(13).background(Color.white.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 17)).overlay(RoundedRectangle(cornerRadius: 17).stroke(blue.opacity(0.35), lineWidth: 1))
                                Spacer(minLength: 35)
                            } else {
                                Spacer(minLength: 35)
                                Text(message.text).font(.system(size: 14, weight: .medium)).foregroundColor(.white).padding(13).background(Color.purple.opacity(0.65)).clipShape(RoundedRectangle(cornerRadius: 17))
                            }
                        }
                    }
                }.padding(.horizontal, 14).padding(.vertical, 6)
            }
            HStack(spacing: 8) {
                TextField("Ask Roomie anything…", text: $draft).padding(13).background(Color.white.opacity(0.10)).clipShape(RoundedRectangle(cornerRadius: 15)).foregroundColor(.white)
                Button { roomie.listening ? roomie.stopListening() : roomie.startListening() } label: {
                    Image(systemName: roomie.listening ? "stop.fill" : "mic.fill").frame(width: 44, height: 44).background(roomie.listening ? Color.red : Color.purple).clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(roomie.juniorMode && !allowVoiceInJunior)
                Button {
                    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    pendingMessage = text
                    pendingImage = nil
                    showSendConfirmation = true
                } label: {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44).background(blue).clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }.padding(.horizontal, 14).padding(.bottom, 10)

            if topControlsLayout {
                HStack(spacing: 12) {
                    RoomieAvatar(size: 66)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ROOMIE").font(.system(size: 16, weight: .black, design: .rounded))
                        Text(roomie.status).font(.caption2).foregroundColor(.white.opacity(0.7))
                        Text(roomie.apiKey.isEmpty ? "OFFLINE BUDDY MODE" : "GEMINI CONNECTED WHEN ONLINE")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundColor(blue)
                    }
                    Spacer()
                    Circle().fill(roomie.busy ? orange : (roomie.listening ? .green : blue)).frame(width: 10, height: 10)
                }
                .padding(10)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        }
    }

    private var updatesView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sectionTitle("ROOMIE UPDATE BOARD", subtitle: "PATCH NOTES FROM THE ROOMIVERSE")
                HStack(spacing: 12) {
                    RoomieAvatar(size: 58)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("INSTALLED VERSION \(currentVersion)").font(.system(size: 13, weight: .black)).foregroundColor(.white)
                        Text("Installed release track \(currentReleaseTrackVersion) · Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown")").font(.caption2).foregroundColor(.white.opacity(0.65))
                    }
                    Spacer()
                }.padding(14).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("GITHUB RELEASES").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                        Spacer()
                        if checkingUpdates { ProgressView().tint(blue) }
                    }
                    Text(updateStatus).font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.9))
                    if !updateError.isEmpty { Text(updateError).font(.caption2).foregroundColor(.orange) }
                    Button { Task { await checkForUpdates() } } label: {
                        HStack { Image(systemName: "arrow.clockwise"); Text("CHECK FOR UPDATES") }
                            .font(.system(size: 12, weight: .black)).frame(maxWidth: .infinity).padding(13).background(orange).foregroundColor(navy).clipShape(RoundedRectangle(cornerRadius: 14))
                    }.disabled(checkingUpdates)
                    Button {
                        if let url = URL(string: "https://github.com/\(repo)/releases") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("OPEN ALL GITHUB RELEASES", systemImage: "safari")
                            .font(.system(size: 10, weight: .black))
                            .foregroundColor(blue)
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                if releases.isEmpty {
                    updateCard(version: "0.2", title: "Roomie Gets a New Room", details: ["Rec Room-inspired dashboard", "Gemini chat and Roomie personality", "Camera photo questions with permission", "Backpack settings and voice controls"])
                    updateCard(version: "0.1", title: "First Steps", details: ["Initial assistant interface", "Voice recognition prototype", "Offline command responses"])
                } else {
                    ForEach(releases) { release in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("\(release.tag)").font(.system(size: 11, weight: .black)).foregroundColor(orange)
                                Spacer()
                                if isNewer(release.tag, than: currentReleaseTrackVersion) {
                                    Text("UPDATE AVAILABLE").font(.system(size: 9, weight: .black)).padding(.horizontal, 8).padding(.vertical, 5).background(Color.green.opacity(0.2)).foregroundColor(.green).clipShape(Capsule())
                                }
                            }
                            Text(release.name).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(.white)
                            Text(release.notes.isEmpty ? "No release notes provided." : release.notes).font(.system(size: 12)).foregroundColor(.white.opacity(0.82))
                            if let ipaURL = release.ipaURL, isNewer(release.tag, than: currentReleaseTrackVersion) {
                                Button { openTrollStoreInstall(for: ipaURL) } label: {
                                    Label("INSTALL WITH TROLLSTORE", systemImage: "arrow.down.app.fill")
                                        .font(.system(size: 11, weight: .black)).frame(maxWidth: .infinity).padding(12).background(blue).foregroundColor(navy).clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            } else if isNewer(release.tag, than: currentReleaseTrackVersion) {
                                Text("This release has no .ipa asset yet. Open the GitHub release to download its files.").font(.caption2).foregroundColor(.orange)
                            }
                            if let page = release.htmlURL {
                                Button { UIApplication.shared.open(page) } label: {
                                    Label("VIEW RELEASE ON GITHUB", systemImage: "safari").font(.system(size: 10, weight: .bold)).foregroundColor(blue)
                                }
                            }
                        }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                }
                Text("Roomie checks public GitHub Releases. When a new IPA is published, tap Install with TrollStore. TrollStore must be installed and its URL scheme enabled. iOS requires your confirmation; Roomie cannot silently replace itself.")
                    .font(.caption2).foregroundColor(.white.opacity(0.58))
            }.padding(16)
        }
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sectionTitle("BACKPACK & SETTINGS", subtitle: "MAKE ROOMIE YOUR OWN")

                VStack(alignment: .leading, spacing: 10) {
                    Text("DISPLAY & LAYOUT").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    Toggle("Buttons at the top · Roomie at the bottom", isOn: $topControlsLayout)
                        .font(.system(size: 13, weight: .semibold))
                    Text(topControlsLayout ? "Top-controls layout is active." : "Classic layout is active.")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("SAVED CONVERSATIONS").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    Text("Chats are stored on this device. They are not uploaded to a Hey Roomie account.")
                        .font(.caption).foregroundColor(.white.opacity(0.68))
                    Button { showSavedConversations = true } label: {
                        Label("OPEN SAVED CHATS (\(roomie.conversations.count))", systemImage: "text.bubble")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(blue).foregroundColor(navy)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("YOUR AVATAR").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    HStack(spacing: 12) {
                        CustomGameAvatar(skinTone: avatarSkin, hairStyle: avatarHairStyle, hairColour: avatarHairColour, outfit: avatarOutfit, outfitStyle: avatarOutfitStyle, accessory: avatarAccessory, expression: avatarExpression)
                            .frame(width: 70, height: 84)
                            .padding(5)
                            .background(avatarTint.opacity(0.25))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(avatarName.isEmpty ? "My Avatar" : avatarName).font(.system(size: 15, weight: .bold))
                            Text("Custom game-style avatar").font(.caption2).foregroundColor(.white.opacity(0.65))
                        }
                        Spacer()
                    }
                    Button { showAvatarEditor = true } label: {
                        Label("MAKE / EDIT AVATAR", systemImage: "person.crop.square.badge.plus")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(blue).foregroundColor(navy)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("JUNIOR MODE & PARENT CONTROLS").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    HStack {
                        Text(roomie.juniorMode ? "Junior Mode is ON" : "Junior Mode is OFF")
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        Image(systemName: roomie.juniorMode ? "lock.shield.fill" : "shield")
                            .foregroundColor(roomie.juniorMode ? .green : orange)
                    }
                    Button { showParentControls = true } label: {
                        Label("OPEN PARENT CONTROLS", systemImage: "lock.fill")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(blue).foregroundColor(navy)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Text("A parent PIN is required to change Junior Mode and its permissions. These are app-level safeguards, not Apple's Screen Time controls or a guarantee that AI content is always safe.")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("WEB SEARCH").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    TextField("Search the web…", text: $webSearchQuery)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .disabled(roomie.juniorMode && !allowWebInJunior)
                    Button {
                        openWebSearch()
                    } label: {
                        Label("SEARCH IN YOUR BROWSER", systemImage: "safari")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(blue).foregroundColor(navy)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(roomie.juniorMode && !allowWebInJunior)
                    if roomie.juniorMode && !allowWebInJunior {
                        Text("Web search is blocked by the parent settings in Junior Mode.")
                            .font(.caption2).foregroundColor(.orange)
                    } else {
                        Text("Your search terms are sent to Google when you tap Search. The browser opens using your iPhone's default browser.")
                            .font(.caption2).foregroundColor(.white.opacity(0.6))
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("OPEN A WEBSITE").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    TextField("example.com", text: $websiteURLDraft)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    Button {
                        openWebsite()
                    } label: {
                        Label("OPEN IN MY BROWSER", systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(Color.purple).foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if !websiteURLMessage.isEmpty {
                        Text(websiteURLMessage)
                            .font(.caption2).foregroundColor(.white.opacity(0.65))
                    }
                    Text("Only the address you enter is opened. The site is handled by your chosen browser, not by Hey Roomie.")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("TIME & PLANNING").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(context.date, style: .time).font(.system(size: 30, weight: .black, design: .rounded))
                                Text(context.date, style: .date).font(.caption).foregroundColor(.white.opacity(0.65))
                            }
                            Spacer()
                            Image(systemName: "clock.fill").font(.system(size: 28)).foregroundColor(orange)
                        }
                    }
                    toolRow("Apple Calendar", detail: "Open your iPhone calendar", icon: "calendar") {
                        if let url = URL(string: "calshow:") { UIApplication.shared.open(url) }
                    }
                    toolRow("TimeTree", detail: "Open the TimeTree website", icon: "person.3.fill") {
                        if let url = URL(string: "https://timetreeapp.com/") { UIApplication.shared.open(url) }
                    }
                    Text("The clock shows your iPhone's local time. Calendar and TimeTree open separately; their private data is not read by Roomie.")
                        .font(.caption2).foregroundColor(.white.opacity(0.58))
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("GEMINI API").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    Text("Add a Google AI Studio key. It is saved in iOS Keychain on this device.")
                        .font(.caption).foregroundColor(.white.opacity(0.7))
                    SecureField("Paste your new Gemini API key", text: $apiKeyDraft).textFieldStyle(.roundedBorder)
                    HStack {
                        Button("SAVE KEY") { roomie.apiKey = apiKeyDraft; roomie.saveAPIKey() }
                            .font(.system(size: 11, weight: .black)).padding(12).background(blue).foregroundColor(.white).clipShape(RoundedRectangle(cornerRadius: 12))
                        Button("TEST GEMINI") {
                        roomie.apiKey = apiKeyDraft
                        roomie.saveAPIKey()
                        pendingMessage = "Reply with: Roomie online and ready!"
                        pendingImage = nil
                        showSendConfirmation = true
                    }
                            .font(.system(size: 11, weight: .black)).padding(12).background(orange).foregroundColor(navy).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Text("Active model: gemini-3.8-flash. Availability and rate limits depend on your Google AI Studio project.")
                        .font(.caption2).foregroundColor(.white.opacity(0.55))
                    Text("Privacy: only messages or photos you explicitly confirm are sent to Google Gemini. Google's own data handling and retention terms apply; do not send sensitive information.")
                        .font(.caption2).foregroundColor(.orange.opacity(0.85))
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("PRIVACY & LOCAL DATA").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    Text("Hey Roomie does not include analytics or advertising trackers. Chats and avatar choices are kept on this device. Messages, selected photos and web searches leave the device only when you choose the relevant external feature.")
                        .font(.caption).foregroundColor(.white.opacity(0.68))
                    Button(role: .destructive) {
                        showDeleteChatsConfirmation = true
                    } label: {
                        Label("DELETE ALL SAVED CHATS", systemImage: "trash")
                            .font(.system(size: 11, weight: .black))
                            .frame(maxWidth: .infinity).padding(12)
                            .background(Color.red.opacity(0.18))
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                VStack(alignment: .leading, spacing: 10) {
                    Text("DEVICE TOOLS").font(.system(size: 11, weight: .black)).foregroundColor(blue)
                    if !roomie.juniorMode || allowPhotosInJunior {
                        toolRow("Camera / Photos", detail: "Take a new photo or choose one", icon: "camera.fill") { showPhotoSourceConfirmation = true }
                    }
                    toolRow("Messages", detail: "Open a message draft for you to review", icon: "message.fill") { showMessageComposer = true }
                    if !roomie.juniorMode || allowVoiceInJunior {
                        toolRow("Voice", detail: "Microphone and speech recognition", icon: "mic.fill") { roomie.startListening() }
                    }
                }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))

                Text("iOS privacy: apps cannot be granted blanket access to every other app. iOS asks permission separately for protected data. Hey Roomie cannot read the Messages database or control other apps; it can open Apple's message composer so you review and send a message yourself. Camera access is requested only when you open the camera.")
                    .font(.caption2).foregroundColor(.white.opacity(0.6))
            }.padding(16)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton("CHAT", icon: "bubble.left.and.bubble.right.fill", index: 0)
            tabButton("UPDATES", icon: "sparkles", index: 1)
            tabButton("BACKPACK", icon: "backpack.fill", index: 2)
        }.padding(.top, 10).padding(.bottom, 8).background(Color.black.opacity(0.22))
    }

    private func tabButton(_ title: String, icon: String, index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 18, weight: .bold))
                Text(title).font(.system(size: 9, weight: .black)).tracking(0.8)
            }.foregroundColor(selectedTab == index ? orange : .white.opacity(0.55)).frame(maxWidth: .infinity)
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 21, weight: .black, design: .rounded)).tracking(0.8)
            Text(subtitle).font(.system(size: 9, weight: .heavy)).tracking(1.4).foregroundColor(blue)
        }
    }

    private func updateCard(version: String, title: String, details: [String]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack { Text("VERSION \(version)").font(.system(size: 10, weight: .black)).foregroundColor(orange); Spacer(); Text("PATCH NOTES").font(.system(size: 8, weight: .bold)).foregroundColor(.white.opacity(0.5)) }
            Text(title).font(.system(size: 17, weight: .heavy, design: .rounded))
            ForEach(details, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) { Image(systemName: "checkmark.circle.fill").foregroundColor(blue); Text(item).font(.system(size: 12)).foregroundColor(.white.opacity(0.85)) }
            }
        }.padding(15).background(Color.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func toolRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18)).foregroundColor(orange).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                    Text(detail).font(.caption2).foregroundColor(.white.opacity(0.6))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.white.opacity(0.5))
            }.padding(10).background(Color.white.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    @MainActor
    private func checkForUpdates() async {
        guard !checkingUpdates else { return }
        checkingUpdates = true
        updateError = ""
        updateStatus = "Looking for published releases…"
        defer { checkingUpdates = false }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases?per_page=10") else {
            updateError = "The GitHub releases address is invalid."
            return
        }
        do {
            var request = URLRequest(url: url)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("HeyRoomie-iOS/0.8.0", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                updateStatus = "No public GitHub releases found yet."
                updateError = "Publish a release with an IPA asset to make updates appear here."
                releases = []
                return
            }
            let payload = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            releases = payload.compactMap { item in
                let tag = item["tag_name"] as? String ?? ""
                let name = item["name"] as? String ?? tag
                let notes = item["body"] as? String ?? ""
                let page = URL(string: item["html_url"] as? String ?? "")
                let published = item["published_at"] as? String
                let assets = item["assets"] as? [[String: Any]] ?? []
                let ipa = assets.first(where: { (($0["name"] as? String ?? "").lowercased()).hasSuffix(".ipa") })
                let ipaURL = URL(string: ipa?["browser_download_url"] as? String ?? "")
                guard !tag.isEmpty else { return nil }
                return RoomieRelease(id: tag, name: name, tag: tag, notes: notes, htmlURL: page, ipaURL: ipaURL, publishedAt: published)
            }
            if let newest = releases.first {
                if isNewer(newest.tag, than: currentReleaseTrackVersion) {
                    updateStatus = "A new version, \(newest.tag), is available!"
                } else {
                    updateStatus = "You're up to date on version \(currentVersion)."
                }
            } else {
                updateStatus = "No published releases yet. Your installed version is \(currentVersion)."
            }

            // Prompt once per release until the user chooses Later or installs a newer build.
            if !didPromptForUpdateThisSession,
               let available = releases.first(where: {
                   isNewer($0.tag, than: currentReleaseTrackVersion) &&
                   $0.ipaURL != nil &&
                   $0.tag != dismissedReleaseTag
               }) {
                didPromptForUpdateThisSession = true
                updatePromptRelease = available
            }
        } catch {
            updateStatus = "Couldn't reach GitHub."
            updateError = error.localizedDescription
        }
    }

    private func isNewer(_ remoteTag: String, than localVersion: String) -> Bool {
        func numbers(_ value: String) -> [Int] {
            value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        }
        let remote = numbers(remoteTag)
        let local = numbers(localVersion)
        for index in 0..<max(remote.count, local.count) {
            let a = index < remote.count ? remote[index] : 0
            let b = index < local.count ? local[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    private func openTrollStoreInstall(for ipaURL: URL) {
        var components = URLComponents()
        components.scheme = "apple-magnifier"
        components.host = "install"
        components.queryItems = [URLQueryItem(name: "url", value: ipaURL.absoluteString)]
        guard let installURL = components.url else {
            updateError = "Could not create the TrollStore installation link."
            return
        }
        UIApplication.shared.open(installURL) { accepted in
            if !accepted {
                updateError = "TrollStore did not open. Check that TrollStore is installed and URL Scheme is enabled in TrollStore Settings."
            }
        }
    }
}
