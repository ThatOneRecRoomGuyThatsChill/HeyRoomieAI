import SwiftUI
import Speech
import AVFoundation
import Network
import Security

struct ChatMessage: Identifiable {
    let id = UUID()
    let text: String
    let fromRoomie: Bool
}

final class GeminiKeychain {
    private let service = "com.heyroomie.gemini"
    private let account = "api-key"

    func save(_ key: String) -> Bool {
        let data = Data(key.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func load() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func delete() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
    }
}

final class RoomieAssistant: ObservableObject {
    @Published var messages: [ChatMessage] = [
        ChatMessage(text: "Hey! I'm Roomie. Say ‘Hey Roomie’ or type a message to get started.", fromRoomie: true)
    ]
    @Published var listening = false
    @Published var status = "Checking connection…"
    @Published var isOnline = false
    @Published var hasGeminiKey = false
    @Published var showSettings = false
    @Published var isThinking = false

    private let synthesizer = AVSpeechSynthesizer()
    private let audioEngine = AVAudioEngine()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-GB"))
    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "HeyRoomie.NetworkMonitor")
    private let keychain = GeminiKeychain()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var wakeTriggered = false
    private let model = "gemini-3.1-flash-lite"

    init() {
        hasGeminiKey = !(keychain.load() ?? "").isEmpty
        pathMonitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isOnline = path.status == .satisfied
                self.refreshStatus()
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    func saveGeminiKey(_ key: String) -> Bool {
        let cleaned = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return false }
        let saved = keychain.save(cleaned)
        hasGeminiKey = saved
        refreshStatus()
        return saved
    }

    func removeGeminiKey() {
        keychain.delete()
        hasGeminiKey = false
        refreshStatus()
    }

    private func refreshStatus() {
        if isOnline && hasGeminiKey { status = "Online • Gemini ready" }
        else if isOnline { status = "Wi-Fi available • Add Gemini key in Settings" }
        else { status = "Offline • Local assistant ready" }
    }

    func reply(to input: String) {
        let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !isThinking else { return }
        messages.append(ChatMessage(text: cleaned, fromRoomie: false))
        if isOnline, let key = keychain.load(), !key.isEmpty {
            isThinking = true
            status = "Roomie is thinking…"
            askGemini(cleaned, key: key)
        } else {
            let answer = localResponse(cleaned)
            messages.append(ChatMessage(text: answer, fromRoomie: true))
            speak(answer)
            refreshStatus()
        }
    }

    private func askGemini(_ prompt: String, key: String) {
        var history = Array(messages.dropFirst().suffix(10))
        while history.first?.fromRoomie == true { history.removeFirst() }
        let recent = history.map { message -> [String: Any] in
            ["role": message.fromRoomie ? "model" : "user",
             "parts": [["text": message.text]]]
        }
        let system = "You are Roomie, a friendly, witty, helpful personal AI companion inspired by the playful social gaming atmosphere of Rec Room. Speak naturally, keep answers concise for a mobile voice assistant, and never claim to control a device feature unless the app actually supports it. You are speaking to the user in British English."
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": recent,
            "generationConfig": ["temperature": 0.7, "maxOutputTokens": 350]
        ]
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent"),
              let data = try? JSONSerialization.data(withJSONObject: body) else {
            finishWithLocalFallback(prompt)
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            var answer: String?
            if error == nil, let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let data = data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let candidates = json["candidates"] as? [[String: Any]],
               let content = candidates.first?["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                answer = parts.compactMap { $0["text"] as? String }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            DispatchQueue.main.async {
                self.isThinking = false
                if let answer = answer, !answer.isEmpty {
                    self.messages.append(ChatMessage(text: answer, fromRoomie: true))
                    self.speak(answer)
                    self.refreshStatus()
                } else {
                    self.finishWithLocalFallback(prompt)
                }
            }
        }.resume()
    }

    private func finishWithLocalFallback(_ prompt: String) {
        isThinking = false
        let answer = localResponse(prompt)
        messages.append(ChatMessage(text: answer, fromRoomie: true))
        speak(answer)
        status = "Gemini unavailable • Using local assistant"
    }

    private func localResponse(_ input: String) -> String {
        let text = input.lowercased()
        if text.contains("hello") || text.contains("hi") || text.contains("hey") { return "Hey there! Roomie's here. What shall we do?" }
        if text.contains("time") {
            let formatter = DateFormatter(); formatter.timeStyle = .short
            return "It's \(formatter.string(from: Date()))."
        }
        if text.contains("date") || text.contains("today") {
            let formatter = DateFormatter(); formatter.dateStyle = .full
            return "Today is \(formatter.string(from: Date()))."
        }
        if text.contains("joke") { return "Why did the avatar bring a ladder to the Rec Centre? To reach the next level." }
        if text.contains("who are you") || text.contains("your name") { return "I'm Roomie, your personal companion. I use Gemini when you're online and my local command brain when you're offline." }
        if text.contains("help") { return "When Wi-Fi and your Gemini key are available, I can have a proper AI conversation. Offline, I can still handle a few simple commands such as the time, date and jokes." }
        if text.contains("thank") { return "You're welcome! Happy to help." }
        return "I'm offline at the moment, so I can't answer that with Gemini. Please reconnect to Wi-Fi, or try asking me for the time, date or a joke."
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
                guard let self = self else { return }
                guard auth == .authorized else { self.status = "Speech permission required"; return }
                self.beginRecognition()
            }
        }
    }

    private func beginRecognition() {
        do {
            recognitionTask?.cancel(); recognitionTask = nil
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            request = SFSpeechAudioBufferRecognitionRequest()
            guard let request = request else { return }
            request.shouldReportPartialResults = true
            guard let speechRecognizer = speechRecognizer, speechRecognizer.isAvailable else { status = "Speech recognition unavailable"; return }
            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            audioEngine.prepare(); try audioEngine.start()
            listening = true; status = "Listening for ‘Hey Roomie’"; wakeTriggered = false
            recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self = self else { return }
                if let result = result {
                    let phrase = result.bestTranscription.formattedString
                    if !self.wakeTriggered && phrase.lowercased().contains("hey roomie") {
                        self.wakeTriggered = true
                        DispatchQueue.main.async {
                            self.status = "Roomie heard you — keep talking"
                            self.messages.append(ChatMessage(text: "I'm listening. What do you need?", fromRoomie: true))
                            self.speak("I'm listening. What do you need?")
                        }
                    } else if self.wakeTriggered && result.isFinal {
                        let command = phrase.replacingOccurrences(of: "hey roomie", with: "", options: .caseInsensitive).trimmingCharacters(in: .whitespacesAndNewlines)
                        DispatchQueue.main.async { if !command.isEmpty { self.reply(to: command) }; self.stopListening() }
                    }
                }
                if error != nil { DispatchQueue.main.async { self.stopListening() } }
            }
        } catch { status = "Could not start microphone: \(error.localizedDescription)"; stopListening() }
    }

    func stopListening() {
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio(); recognitionTask?.cancel(); recognitionTask = nil; request = nil
        listening = false
        refreshStatus()
    }
}

struct ContentView: View {
    @StateObject private var roomie = RoomieAssistant()
    @State private var draft = ""

    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: [Color(red: 0.035, green: 0.045, blue: 0.13), Color(red: 0.12, green: 0.055, blue: 0.24)]), startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("HEY ROOMIE").font(.system(size: 25, weight: .black, design: .rounded)).tracking(2).foregroundColor(.white)
                        Text("REC ROOM • PERSONAL COMPANION").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1.5).foregroundColor(Color.cyan.opacity(0.8))
                    }
                    Spacer()
                    Button(action: { roomie.showSettings = true }) { Image(systemName: "gearshape.fill").foregroundColor(.white).padding(10).background(Color.white.opacity(0.1)).cornerRadius(12) }
                    Circle().fill(roomie.isOnline && roomie.hasGeminiKey ? Color.green : Color.orange).frame(width: 10, height: 10).shadow(color: .cyan, radius: 8)
                }.padding(.horizontal)
                ZStack {
                    Circle().stroke(Color.cyan.opacity(0.18), lineWidth: 1).frame(width: 142, height: 142)
                    Circle().stroke(Color.purple.opacity(0.5), lineWidth: 2).frame(width: 112, height: 112)
                    Circle().fill(LinearGradient(colors: [Color.cyan.opacity(0.9), Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 76, height: 76).shadow(color: .cyan.opacity(0.6), radius: 18)
                    Image(systemName: "waveform").font(.system(size: 30, weight: .medium)).foregroundColor(.white)
                }.padding(.top, 4)
                Text(roomie.status).font(.caption).foregroundColor(.white.opacity(0.7))
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(roomie.messages) { message in
                            HStack {
                                if message.fromRoomie { bubble(message.text, mine: false); Spacer(minLength: 30) }
                                else { Spacer(minLength: 30); bubble(message.text, mine: true) }
                            }
                        }
                        if roomie.isThinking { HStack { ProgressView().tint(.cyan); Text("Roomie is thinking…").font(.caption).foregroundColor(.white.opacity(0.65)); Spacer() } }
                    }.padding(.horizontal)
                }
                HStack(spacing: 8) {
                    TextField("Talk to Roomie…", text: $draft).padding(12).background(Color.white.opacity(0.09)).cornerRadius(14).foregroundColor(.white)
                    Button(action: { roomie.listening ? roomie.stopListening() : roomie.startListening() }) {
                        Image(systemName: roomie.listening ? "stop.fill" : "mic.fill").font(.system(size: 18, weight: .bold)).foregroundColor(.white).frame(width: 46, height: 46).background(roomie.listening ? Color.red : Color.purple).cornerRadius(14)
                    }
                    Button(action: { roomie.reply(to: draft); draft = "" }) {
                        Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundColor(.white).frame(width: 46, height: 46).background(Color.cyan.opacity(0.75)).cornerRadius(14)
                    }
                }.padding(.horizontal)
                Text("GEMINI WHEN ONLINE • LOCAL COMMANDS WHEN OFFLINE").font(.system(size: 8, weight: .bold)).tracking(0.8).foregroundColor(.white.opacity(0.45)).padding(.bottom, 4)
            }.padding(.top, 12)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $roomie.showSettings) { GeminiSettingsView(roomie: roomie) }
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        Text(text).font(.system(size: 14)).foregroundColor(.white).padding(12).background(mine ? Color.purple.opacity(0.65) : Color.white.opacity(0.10)).cornerRadius(15).overlay(RoundedRectangle(cornerRadius: 15).stroke(mine ? Color.purple.opacity(0.5) : Color.cyan.opacity(0.2), lineWidth: 1))
    }
}

struct GeminiSettingsView: View {
    @ObservedObject var roomie: RoomieAssistant
    @Environment(\.presentationMode) private var presentationMode
    @State private var apiKey = ""
    @State private var message = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Gemini Free Tier")) {
                    SecureField("Paste your NEW Gemini API key", text: $apiKey)
                    Button("Save API key securely") {
                        if roomie.saveGeminiKey(apiKey) { message = "Key saved in iOS Keychain."; apiKey = "" }
                        else { message = "Could not save the key. Please try again." }
                    }
                    if roomie.hasGeminiKey {
                        Text("A Gemini key is stored on this device.").font(.footnote).foregroundColor(.green)
                        Button("Remove stored key", role: .destructive) { roomie.removeGeminiKey(); message = "Stored key removed." }
                    }
                    if !message.isEmpty { Text(message).font(.footnote) }
                }
                Section(footer: Text("The key is stored in this device's Keychain, but a key used directly in a mobile app can still be extracted by a determined attacker. For a public/shared release, use a private server proxy. Gemini Free Tier has changing usage limits and Google may use submitted content to improve its products.")) {
                    HStack { Text("Model"); Spacer(); Text("Gemini 3.1 Flash-Lite").foregroundColor(.secondary) }
                    HStack { Text("Connection"); Spacer(); Text(roomie.isOnline ? "Wi-Fi available" : "Offline").foregroundColor(.secondary) }
                    HStack { Text("Fallback"); Spacer(); Text("Local commands").foregroundColor(.secondary) }
                }
            }
            .navigationTitle("Roomie Settings")
            .navigationBarItems(trailing: Button("Done") { presentationMode.wrappedValue.dismiss() })
        }
    }
}
