import UIKit
import Foundation
import AVFoundation
import Speech
import Security

private struct LegacyMessage: Codable {
    var text: String
    var fromRoomie: Bool
}

private struct LegacyConversation: Codable {
    var id: String
    var title: String
    var messages: [LegacyMessage]
    var updatedAt: Date
}

private enum LegacyKeychain {
    static func save(_ value: String, account: String) -> Bool {
        let data = value.data(using: .utf8) ?? Data()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.roomie.recroomassistant.legacy",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.roomie.recroomassistant.legacy",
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

private final class LegacyRoomieAvatar: UIView {
    var skin = 0
    var hairStyle = 0
    var hairColour = 0
    var outfitStyle = 0
    var outfitColour = 0
    var accessory = 0
    var expression = 1

    private var skinColor: UIColor {
        let palette = [UIColor(red: 1.0, green: 0.82, blue: 0.68, alpha: 1),
                       UIColor(red: 0.91, green: 0.67, blue: 0.50, alpha: 1),
                       UIColor(red: 0.72, green: 0.47, blue: 0.31, alpha: 1),
                       UIColor(red: 0.43, green: 0.27, blue: 0.20, alpha: 1)]
        return palette[min(max(skin, 0), palette.count - 1)]
    }

    private var hairColor: UIColor {
        let palette = [UIColor(red: 0.16, green: 0.10, blue: 0.08, alpha: 1),
                       UIColor(red: 0.43, green: 0.25, blue: 0.12, alpha: 1),
                       UIColor(red: 0.88, green: 0.68, blue: 0.28, alpha: 1),
                       UIColor(red: 0.18, green: 0.16, blue: 0.25, alpha: 1),
                       UIColor(red: 0.72, green: 0.25, blue: 0.43, alpha: 1)]
        return palette[min(max(hairColour, 0), palette.count - 1)]
    }

    private var outfitColor: UIColor {
        let palette = [UIColor(red: 0.10, green: 0.48, blue: 0.85, alpha: 1),
                       .purple, UIColor(red: 0.90, green: 0.25, blue: 0.38, alpha: 1),
                       UIColor(red: 0.15, green: 0.60, blue: 0.40, alpha: 1),
                       UIColor(red: 0.95, green: 0.48, blue: 0.12, alpha: 1)]
        return palette[min(max(outfitColour, 0), palette.count - 1)]
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        context.saveGState()
        // Clothing and body
        outfitColor.setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.20, y: h * 0.62, width: w * 0.60, height: h * 0.34), cornerRadius: w * 0.15).fill()
        if outfitStyle == 1 {
            UIColor.white.withAlphaComponent(0.8).setStroke()
            let zipper = UIBezierPath()
            zipper.move(to: CGPoint(x: w * 0.5, y: h * 0.65))
            zipper.addLine(to: CGPoint(x: w * 0.5, y: h * 0.93))
            zipper.lineWidth = 2
            zipper.stroke()
        } else if outfitStyle == 2 {
            UIColor.white.withAlphaComponent(0.8).setFill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.31, y: h * 0.73, width: w * 0.38, height: h * 0.025), cornerRadius: 2).fill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.31, y: h * 0.79, width: w * 0.38, height: h * 0.025), cornerRadius: 2).fill()
        } else if outfitStyle == 3 {
            UIColor.white.withAlphaComponent(0.8).setStroke()
            UIBezierPath(roundedRect: CGRect(x: w * 0.18, y: h * 0.61, width: w * 0.64, height: h * 0.35), cornerRadius: w * 0.14).stroke()
        }

        // Neck and face
        skinColor.setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.42, y: h * 0.46, width: w * 0.16, height: h * 0.20), cornerRadius: w * 0.05).fill()
        UIBezierPath(ovalIn: CGRect(x: w * 0.16, y: h * 0.12, width: w * 0.68, height: h * 0.52)).fill()

        // Hairstyle layers
        hairColor.setFill()
        let cap = UIBezierPath(ovalIn: CGRect(x: w * 0.13, y: h * 0.04, width: w * 0.74, height: h * 0.32))
        cap.fill()
        if hairStyle == 1 {
            for index in 0..<5 {
                let x = w * (0.18 + CGFloat(index) * 0.15)
                UIBezierPath(roundedRect: CGRect(x: x, y: h * (0.03 + CGFloat(index % 2) * -0.045), width: w * 0.13, height: h * 0.20), cornerRadius: w * 0.06).fill()
            }
        } else if hairStyle == 2 || hairStyle == 3 {
            UIBezierPath(roundedRect: CGRect(x: w * 0.10, y: h * 0.25, width: w * 0.15, height: h * 0.40), cornerRadius: w * 0.07).fill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.75, y: h * 0.25, width: w * 0.15, height: h * 0.40), cornerRadius: w * 0.07).fill()
            if hairStyle == 3 {
                UIBezierPath(ovalIn: CGRect(x: w * 0.58, y: h * 0.0, width: w * 0.24, height: h * 0.19)).fill()
            }
        }

        // Face expressions
        UIColor.black.setFill()
        let leftEye = CGRect(x: w * 0.32, y: h * 0.34, width: w * 0.08, height: expression == 2 ? h * 0.10 : h * 0.07)
        let rightEye = CGRect(x: w * 0.60, y: h * 0.34, width: w * 0.08, height: expression == 2 ? h * 0.10 : h * 0.07)
        UIBezierPath(ovalIn: leftEye).fill()
        if expression == 3 {
            UIBezierPath(roundedRect: CGRect(x: w * 0.59, y: h * 0.37, width: w * 0.10, height: h * 0.025), cornerRadius: 2).fill()
        } else {
            UIBezierPath(ovalIn: rightEye).fill()
        }
        UIColor(red: 0.35, green: 0.12, blue: 0.14, alpha: 1).setStroke()
        let mouth = UIBezierPath()
        if expression == 2 {
            mouth.append(UIBezierPath(ovalIn: CGRect(x: w * 0.44, y: h * 0.46, width: w * 0.12, height: h * 0.12)))
        } else if expression == 0 {
            mouth.move(to: CGPoint(x: w * 0.43, y: h * 0.49))
            mouth.addLine(to: CGPoint(x: w * 0.57, y: h * 0.49))
        } else {
            mouth.move(to: CGPoint(x: w * 0.42, y: h * 0.47))
            mouth.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.47), controlPoint: CGPoint(x: w * 0.50, y: h * 0.56))
        }
        mouth.lineWidth = 2
        mouth.stroke()

        // Optional accessories
        if accessory == 1 {
            UIColor.black.setStroke()
            let glasses = UIBezierPath(ovalIn: CGRect(x: w * 0.23, y: h * 0.31, width: w * 0.22, height: h * 0.13))
            glasses.append(UIBezierPath(ovalIn: CGRect(x: w * 0.55, y: h * 0.31, width: w * 0.22, height: h * 0.13)))
            glasses.lineWidth = 2
            glasses.stroke()
        } else if accessory == 2 {
            UIColor.darkGray.setFill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.08, y: h * 0.22, width: w * 0.09, height: h * 0.35), cornerRadius: w * 0.04).fill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.83, y: h * 0.22, width: w * 0.09, height: h * 0.35), cornerRadius: w * 0.04).fill()
        } else if accessory == 3 {
            UIColor(red: 0.10, green: 0.48, blue: 0.85, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: w * 0.13, y: h * 0.08, width: w * 0.74, height: h * 0.09), cornerRadius: w * 0.04).fill()
        }
        context.restoreGState()
    }
}

@UIApplicationMain
class LegacyAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = LegacyRoomieViewController()
        window.backgroundColor = UIColor(red: 0.05, green: 0.10, blue: 0.22, alpha: 1)
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

private final class LegacyRoomieViewController: UIViewController, UITextFieldDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let navy = UIColor(red: 0.05, green: 0.10, blue: 0.22, alpha: 1)
    private let blue = UIColor(red: 0.12, green: 0.67, blue: 0.94, alpha: 1)
    private let orange = UIColor(red: 1.0, green: 0.55, blue: 0.20, alpha: 1)
    private let storageKey = "heyroomie.legacy.conversations"
    private var conversations: [LegacyConversation] = []
    private var activeID = UUID().uuidString
    private var messages: [LegacyMessage] = []
    private var juniorMode = UserDefaults.standard.bool(forKey: "legacy.junior")
    private var allowWeb = UserDefaults.standard.bool(forKey: "legacy.allowWeb")
    private var allowPhotos = UserDefaults.standard.bool(forKey: "legacy.allowPhotos")
    private var allowVoice = UserDefaults.standard.bool(forKey: "legacy.allowVoice")
    private var strictJunior = UserDefaults.standard.object(forKey: "legacy.strictJunior") == nil ? true : UserDefaults.standard.bool(forKey: "legacy.strictJunior")
    private var topLayout = UserDefaults.standard.bool(forKey: "legacy.topLayout")
    private var apiKey = LegacyKeychain.load(account: "GeminiAPIKey") ?? ""
    private var pendingPhoto: UIImage?
    private var avatarSkin = UserDefaults.standard.integer(forKey: "legacy.avatar.skin")
    private var avatarHair = UserDefaults.standard.integer(forKey: "legacy.avatar.hair")
    private var avatarHairColour = UserDefaults.standard.integer(forKey: "legacy.avatar.hairColour")
    private var avatarOutfitStyle = UserDefaults.standard.integer(forKey: "legacy.avatar.outfitStyle")
    private var avatarOutfitColour = UserDefaults.standard.integer(forKey: "legacy.avatar.outfitColour")
    private var avatarAccessory = UserDefaults.standard.integer(forKey: "legacy.avatar.accessory")
    private var avatarExpression = UserDefaults.standard.integer(forKey: "legacy.avatar.expression")

    private let rootStack = UIStackView()
    private let header = UILabel()
    private let status = UILabel()
    private let messageView = UITextView()
    private let input = UITextField()
    private let topButtons = UIStackView()
    private let bottomButtons = UIStackView()
    private let avatarView = LegacyRoomieAvatar()
    private let roomieBottomLabel = UILabel()
    private var speechEngine = AVAudioEngine()
    private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
    private var speechTask: SFSpeechRecognitionTask?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = navy
        loadChats()
        buildInterface()
        renderMessages()
        updateAvatar()
    }

    private func buildInterface() {
        header.text = "HEY ROOMIE!"
        header.font = UIFont.boldSystemFont(ofSize: 24)
        header.textColor = .white
        header.textAlignment = .center

        status.text = "Your Roomiverse buddy"
        status.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        status.textColor = blue
        status.textAlignment = .center

        messageView.backgroundColor = UIColor.white.withAlphaComponent(0.08)
        messageView.textColor = .white
        messageView.font = UIFont.systemFont(ofSize: 15)
        messageView.isEditable = false
        messageView.layer.cornerRadius = 14

        input.placeholder = "Ask Roomie anything…"
        input.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        input.textColor = .white
        input.tintColor = blue
        input.borderStyle = .roundedRect
        input.delegate = self
        input.returnKeyType = .send
        input.autocorrectionType = .yes

        let send = makeButton("SEND", color: blue, action: #selector(confirmSend))
        let photo = makeButton("PHOTO", color: orange, action: #selector(openPhotoPicker))
        let voice = makeButton("VOICE", color: UIColor.purple, action: #selector(startVoice))
        let composer = UIStackView(arrangedSubviews: [input, send, photo, voice])
        composer.axis = .horizontal
        composer.spacing = 7
        composer.distribution = .fill
        input.setContentHuggingPriority(.defaultLow, for: .horizontal)
        send.widthAnchor.constraint(equalToConstant: 58).isActive = true
        photo.widthAnchor.constraint(equalToConstant: 58).isActive = true
        voice.widthAnchor.constraint(equalToConstant: 58).isActive = true

        configureButtons(topButtons)
        configureButtons(bottomButtons)
        let navNames = [("CHAT", 0), ("CHATS", 1), ("AVATAR", 2), ("PARENT", 3), ("WEB", 4), ("KEY", 5), ("LAYOUT", 6)]
        for item in navNames {
            let top = makeButton(item.0, color: blue, action: #selector(navigationTapped(_:)))
            top.tag = item.1
            topButtons.addArrangedSubview(top)
            let bottom = makeButton(item.0, color: blue, action: #selector(navigationTapped(_:)))
            bottom.tag = item.1
            bottomButtons.addArrangedSubview(bottom)
        }

        avatarView.backgroundColor = UIColor.white.withAlphaComponent(0.07)
        avatarView.layer.cornerRadius = 18
        roomieBottomLabel.text = "ROOMIE"
        roomieBottomLabel.textColor = blue
        roomieBottomLabel.font = UIFont.boldSystemFont(ofSize: 11)
        roomieBottomLabel.textAlignment = .center

        rootStack.axis = .vertical
        rootStack.spacing = 10
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            rootStack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            rootStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            rootStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
        rootStack.addArrangedSubview(header)
        rootStack.addArrangedSubview(status)
        rootStack.addArrangedSubview(topButtons)
        rootStack.addArrangedSubview(avatarView)
        avatarView.heightAnchor.constraint(equalToConstant: 94).isActive = true
        rootStack.addArrangedSubview(messageView)
        messageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        rootStack.addArrangedSubview(composer)
        rootStack.addArrangedSubview(roomieBottomLabel)
        rootStack.addArrangedSubview(bottomButtons)
        updateLayout()
    }

    private func configureButtons(_ stack: UIStackView) {
        stack.axis = .horizontal
        stack.spacing = 4
        stack.distribution = .fillEqually
    }

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.boldSystemFont(ofSize: 10)
        button.backgroundColor = color
        button.layer.cornerRadius = 9
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func updateLayout() {
        if let currentIndex = rootStack.arrangedSubviews.firstIndex(of: avatarView) {
            rootStack.removeArrangedSubview(avatarView)
            avatarView.removeFromSuperview()
            let destination = topLayout ? max(0, rootStack.arrangedSubviews.count - 2) : min(3, rootStack.arrangedSubviews.count)
            rootStack.insertArrangedSubview(avatarView, at: destination)
        }
        topButtons.isHidden = !topLayout
        bottomButtons.isHidden = topLayout
        avatarView.isHidden = false
        roomieBottomLabel.isHidden = !topLayout
        status.text = topLayout ? "Buttons at the top · Roomie at the bottom" : "Your Roomiverse buddy"
    }

    private func loadChats() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([LegacyConversation].self, from: data) {
            conversations = saved
        }
        if let first = conversations.first {
            activeID = first.id
            messages = first.messages
        } else {
            messages = [LegacyMessage(text: "Hey! I'm Roomie. Ask me anything or start a new quest.", fromRoomie: true)]
            saveConversation()
        }
    }

    private func persistChats() {
        if let data = try? JSONEncoder().encode(conversations) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func saveConversation() {
        let defaultTitle = messages.first(where: { !$0.fromRoomie })?.text ?? "New chat"
        let title = String(defaultTitle.prefix(36))
        if let index = conversations.firstIndex(where: { $0.id == activeID }) {
            conversations[index].messages = messages
            conversations[index].updatedAt = Date()
            if conversations[index].title == "New chat" && !title.isEmpty {
                conversations[index].title = title
            }
        } else {
            conversations.insert(LegacyConversation(id: activeID, title: title.isEmpty ? "New chat" : title, messages: messages, updatedAt: Date()), at: 0)
        }
        conversations.sort { $0.updatedAt > $1.updatedAt }
        if conversations.count > 30 { conversations = Array(conversations.prefix(30)) }
        persistChats()
    }

    private func renderMessages() {
        let text = messages.map { ($0.fromRoomie ? "ROOMIE: " : "YOU: ") + $0.text }.joined(separator: "\n\n")
        messageView.text = text
        if !text.isEmpty {
            messageView.scrollRangeToVisible(NSRange(location: (text as NSString).length - 1, length: 1))
        }
    }

    @objc private func navigationTapped(_ sender: UIButton) {
        switch sender.tag {
        case 0:
            status.text = juniorMode ? "Junior Mode is on" : "Ready to explore"
            renderMessages()
        case 1: showSavedChats()
        case 2: showAvatarEditor()
        case 3: showParentControls()
        case 4: showWebSearch()
        case 5: showAPIKeyEntry()
        case 6:
            topLayout.toggle()
            UserDefaults.standard.set(topLayout, forKey: "legacy.topLayout")
            updateLayout()
        default: break
        }
    }

    private func showSavedChats() {
        let alert = UIAlertController(title: "Saved conversations", message: "Stored locally on this device", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "New chat", style: .default) { _ in
            self.activeID = UUID().uuidString
            self.messages = [LegacyMessage(text: "A new chat. What shall we explore?", fromRoomie: true)]
            self.saveConversation()
            self.renderMessages()
        })
        alert.addAction(UIAlertAction(title: "Delete all saved chats", style: .destructive) { _ in
            let confirm = UIAlertController(title: "Delete all chats?",
                                             message: "This removes the locally saved conversations from this device.",
                                             preferredStyle: .alert)
            confirm.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            confirm.addAction(UIAlertAction(title: "Delete all", style: .destructive) { _ in
                self.conversations.removeAll()
                self.activeID = UUID().uuidString
                self.messages = [LegacyMessage(text: "Your local chat history was cleared. Start a new conversation.", fromRoomie: true)]
                self.saveConversation()
                self.renderMessages()
            })
            self.present(confirm, animated: true)
        })
        for chat in conversations {
            let title = chat.title.isEmpty ? "Saved chat" : chat.title
            alert.addAction(UIAlertAction(title: title, style: .default) { _ in
                self.activeID = chat.id
                self.messages = chat.messages
                self.renderMessages()
                self.presentChatActions(chatID: chat.id)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        presentPopoverSafe(alert)
    }

    private func presentChatActions(chatID: String) {
        let alert = UIAlertController(title: "Conversation", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Rename", style: .default) { _ in self.renameChat(chatID) })
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { _ in
            self.conversations.removeAll { $0.id == chatID }
            if self.activeID == chatID {
                self.activeID = UUID().uuidString
                self.messages = [LegacyMessage(text: "A new chat. What shall we explore?", fromRoomie: true)]
            }
            self.persistChats()
            self.saveConversation()
            self.renderMessages()
        })
        alert.addAction(UIAlertAction(title: "Done", style: .cancel))
        presentPopoverSafe(alert)
    }

    private func renameChat(_ id: String) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        let alert = UIAlertController(title: "Rename conversation", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.text = self.conversations[index].title }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in
            let value = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !value.isEmpty {
                self.conversations[index].title = String(value.prefix(60))
                self.persistChats()
            }
        })
        present(alert, animated: true)
    }

    private func showAvatarEditor() {
        let alert = UIAlertController(title: "Custom avatar", message: "Choose a feature to customise. Your avatar is saved locally.", preferredStyle: .actionSheet)
        let choices: [(String, Int, [String])] = [
            ("Skin tone", 0, ["Light", "Warm", "Tan", "Deep"]),
            ("Hairstyle", 1, ["Short", "Spiky", "Bob", "Long with bun"]),
            ("Hair colour", 2, ["Dark brown", "Chestnut", "Blonde", "Midnight", "Pink"]),
            ("Outfit style", 3, ["Hoodie", "Jacket", "Sporty top", "Space suit"]),
            ("Outfit colour", 4, ["Blue", "Purple", "Red", "Green", "Orange"]),
            ("Accessory", 5, ["None", "Glasses", "Headphones", "Cap"]),
            ("Facial expression", 6, ["Friendly", "Smiling", "Surprised", "Wink"])
        ]
        for choice in choices {
            alert.addAction(UIAlertAction(title: choice.0, style: .default) { _ in
                self.chooseAvatarValue(title: choice.0, key: choice.1, options: choice.2)
            })
        }
        alert.addAction(UIAlertAction(title: "Reset avatar", style: .destructive) { _ in
            self.avatarSkin = 0; self.avatarHair = 0; self.avatarHairColour = 0
            self.avatarOutfitStyle = 0; self.avatarOutfitColour = 0; self.avatarAccessory = 0
            self.avatarExpression = 1
            self.saveAvatar()
            self.showAvatarEditor()
        })
        alert.addAction(UIAlertAction(title: "Done", style: .cancel))
        presentPopoverSafe(alert)
    }

    private func chooseAvatarValue(title: String, key: Int, options: [String]) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for (index, option) in options.enumerated() {
            alert.addAction(UIAlertAction(title: option, style: .default) { _ in
                switch key {
                case 0: self.avatarSkin = index
                case 1: self.avatarHair = index
                case 2: self.avatarHairColour = index
                case 3: self.avatarOutfitStyle = index
                case 4: self.avatarOutfitColour = index
                case 5: self.avatarAccessory = index
                case 6: self.avatarExpression = index
                default: break
                }
                self.saveAvatar()
                self.avatarView.setNeedsDisplay()
                self.showAvatarEditor()
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in self.showAvatarEditor() })
        presentPopoverSafe(alert)
    }

    private func saveAvatar() {
        UserDefaults.standard.set(avatarSkin, forKey: "legacy.avatar.skin")
        UserDefaults.standard.set(avatarHair, forKey: "legacy.avatar.hair")
        UserDefaults.standard.set(avatarHairColour, forKey: "legacy.avatar.hairColour")
        UserDefaults.standard.set(avatarOutfitStyle, forKey: "legacy.avatar.outfitStyle")
        UserDefaults.standard.set(avatarOutfitColour, forKey: "legacy.avatar.outfitColour")
        UserDefaults.standard.set(avatarAccessory, forKey: "legacy.avatar.accessory")
        UserDefaults.standard.set(avatarExpression, forKey: "legacy.avatar.expression")
        updateAvatar()
    }

    private func updateAvatar() {
        avatarView.skin = avatarSkin
        avatarView.hairStyle = avatarHair
        avatarView.hairColour = avatarHairColour
        avatarView.outfitStyle = avatarOutfitStyle
        avatarView.outfitColour = avatarOutfitColour
        avatarView.accessory = avatarAccessory
        avatarView.expression = avatarExpression
        avatarView.setNeedsDisplay()
    }

    private func showParentControls() {
        let existing = LegacyKeychain.load(account: "ParentPIN") != nil
        let alert = UIAlertController(title: existing ? "Parent access" : "Create parent PIN",
                                      message: existing ? "Enter your parent PIN to change Junior Mode." : "Create a 4–8 digit PIN before handing the device to a child.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = existing ? "Parent PIN" : "New 4–8 digit PIN"
            field.isSecureTextEntry = true
            field.keyboardType = .numberPad
        }
        if !existing {
            alert.addTextField { field in
                field.placeholder = "Confirm PIN"
                field.isSecureTextEntry = true
                field.keyboardType = .numberPad
            }
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: existing ? "Unlock" : "Create PIN", style: .default) { _ in
            let first = alert.textFields?.first?.text ?? ""
            if existing {
                guard LegacyKeychain.load(account: "ParentPIN") == first else {
                    self.status.text = "Incorrect parent PIN"
                    return
                }
                self.openParentSettings()
            } else {
                let second = alert.textFields?.last?.text ?? ""
                guard first.count >= 4 && first.count <= 8 && first.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil && first == second else {
                    self.status.text = "PINs must match and contain 4–8 digits"
                    return
                }
                if LegacyKeychain.save(first, account: "ParentPIN") { self.openParentSettings() }
            }
        })
        present(alert, animated: true)
    }

    private func openParentSettings() {
        let alert = UIAlertController(title: "Parent settings",
                                      message: "These restrictions apply inside Hey Roomie only. They do not replace iOS Screen Time or guarantee safe AI output.",
                                      preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Junior Mode: " + (juniorMode ? "ON" : "OFF"), style: .default) { _ in
            self.juniorMode.toggle()
            UserDefaults.standard.set(self.juniorMode, forKey: "legacy.junior")
            self.openParentSettings()
        })
        alert.addAction(UIAlertAction(title: "Strict AI guidance: " + (strictJunior ? "ON" : "OFF"), style: .default) { _ in
            self.strictJunior.toggle()
            UserDefaults.standard.set(self.strictJunior, forKey: "legacy.strictJunior")
            self.openParentSettings()
        })
        alert.addAction(UIAlertAction(title: "Allow web searches: " + (allowWeb ? "YES" : "NO"), style: .default) { _ in
            self.allowWeb.toggle()
            UserDefaults.standard.set(self.allowWeb, forKey: "legacy.allowWeb")
            self.openParentSettings()
        })
        alert.addAction(UIAlertAction(title: "Allow photo questions: " + (allowPhotos ? "YES" : "NO"), style: .default) { _ in
            self.allowPhotos.toggle()
            UserDefaults.standard.set(self.allowPhotos, forKey: "legacy.allowPhotos")
            self.openParentSettings()
        })
        alert.addAction(UIAlertAction(title: "Allow voice input: " + (allowVoice ? "YES" : "NO"), style: .default) { _ in
            self.allowVoice.toggle()
            UserDefaults.standard.set(self.allowVoice, forKey: "legacy.allowVoice")
            self.openParentSettings()
        })
        alert.addAction(UIAlertAction(title: "Change parent PIN", style: .default) { _ in self.changeParentPIN() })
        alert.addAction(UIAlertAction(title: "Done", style: .cancel))
        presentPopoverSafe(alert)
    }

    private func changeParentPIN() {
        let alert = UIAlertController(title: "Change parent PIN", message: "Choose a new 4–8 digit PIN.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "New PIN"; $0.isSecureTextEntry = true; $0.keyboardType = .numberPad }
        alert.addTextField { $0.placeholder = "Confirm PIN"; $0.isSecureTextEntry = true; $0.keyboardType = .numberPad }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in self.openParentSettings() })
        alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in
            let one = alert.textFields?.first?.text ?? ""
            let two = alert.textFields?.last?.text ?? ""
            guard one.count >= 4 && one.count <= 8 && one == two && one.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil else {
                self.status.text = "Invalid PIN"
                return
            }
            _ = LegacyKeychain.save(one, account: "ParentPIN")
            self.openParentSettings()
        })
        present(alert, animated: true)
    }

    private func showWebSearch() {
        guard !juniorMode || allowWeb else {
            status.text = "Web search is blocked by Junior Mode parent settings"
            return
        }
        let alert = UIAlertController(title: "Web search", message: "Your search terms will be sent to Google.", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Search the web" }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Search Google", style: .default) { _ in
            let query = alert.textFields?.first?.text ?? ""
            if var parts = URLComponents(string: "https://www.google.com/search") {
                parts.queryItems = [URLQueryItem(name: "q", value: query)]
                if let url = parts.url { UIApplication.shared.open(url, options: [:], completionHandler: nil) }
            }
        })
        alert.addAction(UIAlertAction(title: "Open a website", style: .default) { _ in
            self.promptWebsiteAddress()
        })
        present(alert, animated: true)
    }

    private func promptWebsiteAddress() {
        let alert = UIAlertController(title: "Open a website",
                                      message: "Enter a website address. It will open in your chosen browser.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "example.com"
            field.keyboardType = .URL
            field.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Open", style: .default) { _ in
            let raw = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let candidate = raw.contains("://") ? raw : "https://" + raw
            guard let parts = URLComponents(string: candidate),
                  let scheme = parts.scheme?.lowercased(),
                  ["http", "https"].contains(scheme),
                  let host = parts.host, host.contains("."),
                  let url = parts.url else {
                self.status.text = "Enter a valid website address"
                return
            }
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        })
        present(alert, animated: true)
    }

    private func showAPIKeyEntry() {
        let alert = UIAlertController(title: "Gemini API key", message: "The key is stored in this app's iOS Keychain. Google receives only messages you confirm sending.", preferredStyle: .alert)
        alert.addTextField { field in field.placeholder = "Paste API key"; field.isSecureTextEntry = true }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in
            let value = alert.textFields?.first?.text ?? ""
            if LegacyKeychain.save(value, account: "GeminiAPIKey") {
                self.apiKey = value
                self.status.text = "Gemini key saved"
            }
        })
        present(alert, animated: true)
    }

    @objc private func confirmSend() {
        let text = input.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty || pendingPhoto != nil else { return }
        let alert = UIAlertController(title: "Are you sure?",
                                      message: pendingPhoto == nil ? "Send this message to Google Gemini?\n\n\(text)" : "Send this selected photo and prompt to Google Gemini?",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Send", style: .default) { _ in
            self.sendConfirmed(text: text, photo: self.pendingPhoto)
            self.input.text = ""
            self.pendingPhoto = nil
        })
        present(alert, animated: true)
    }

    private func sendConfirmed(text: String, photo: UIImage?) {
        let cleaned = text.isEmpty && photo != nil ? "Please describe this selected photo." : text
        messages.append(LegacyMessage(text: cleaned, fromRoomie: false))
        saveConversation()
        renderMessages()
        guard !apiKey.isEmpty else {
            addRoomieReply(localReply(for: cleaned))
            return
        }

        status.text = "Sending confirmed message to Gemini…"
        let historyMessages = photo == nil ? Array(messages.suffix(12)) : Array(messages.dropLast().suffix(11))
        var inputSteps: [[String: Any]] = historyMessages.map { message in
            [
                "type": message.fromRoomie ? "model_output" : "user_input",
                "content": [["type": "text", "text": message.text]]
            ]
        }

        if let photo = photo, let data = photo.jpegData(compressionQuality: 0.65) {
            var content: [[String: Any]] = [["type": "text", "text": cleaned]]
            content.append([
                "type": "image",
                "mime_type": "image/jpeg",
                "data": data.base64EncodedString()
            ])
            inputSteps.append(["type": "user_input", "content": content])
        }

        let systemText = "You are Roomie, an independent playful companion. Keep answers concise and friendly."
            + (juniorMode ? " JUNIOR MODE: use age-appropriate language, avoid sexual content, graphic violence, dangerous instructions, self-harm guidance and requests for personal information. Encourage a child to speak with a trusted adult about serious problems. " + (strictJunior ? "Use conservative child-safe guidance." : "") : "")
        let body: [String: Any] = [
            "model": "gemini-3.8-flash",
            "input": inputSteps,
            "system_instruction": systemText,
            "generation_config": ["max_output_tokens": 1024],
            "stream": false,
            "store": false
        ]

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions"),
              let encoded = try? JSONSerialization.data(withJSONObject: body, options: []) else {
            addRoomieReply("I couldn't prepare the Gemini Interactions request.")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = encoded
        request.timeoutInterval = 45

        URLSession.shared.dataTask(with: request) { data, response, error in
            var answer = ""
            if let error = error {
                answer = "I couldn't connect to Gemini: \(error.localizedDescription)"
            } else if let data = data, let http = response as? HTTPURLResponse {
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                if !(200...299).contains(http.statusCode) {
                    let message = (object?["error"] as? [String: Any])?["message"] as? String
                        ?? String(data: data, encoding: .utf8).map { String($0.prefix(500)) }
                        ?? "No response body was supplied."
                    let location = http.value(forHTTPHeaderField: "Location")
                    answer = "Gemini Interactions API error (HTTP \(http.statusCode)): \(message)"
                    if (300...399).contains(http.statusCode) {
                        answer += " Redirect target: \(location ?? "No Location header supplied")."
                    }
                } else if let steps = object?["steps"] as? [[String: Any]] {
                    let outputSteps = steps.filter { $0["type"] as? String == "model_output" }
                    answer = outputSteps.compactMap { step -> String? in
                        guard let content = step["content"] as? [[String: Any]] else { return nil }
                        let text = content.compactMap { item -> String? in
                            guard item["type"] as? String == "text" else { return nil }
                            return item["text"] as? String
                        }.joined(separator: "\n")
                        return text.isEmpty ? nil : text
                    }.joined(separator: "\n")
                    if answer.isEmpty {
                        let state = object?["status"] as? String ?? "unknown"
                        answer = "Gemini returned no readable model output (interaction status: \(state))."
                    }
                } else {
                    answer = "Gemini returned an unexpected response: " + (String(data: data, encoding: .utf8).map { String($0.prefix(500)) } ?? "No readable response.")
                }
            } else {
                answer = "Gemini returned an invalid HTTP response."
            }

            DispatchQueue.main.async {
                self.addRoomieReply(answer)
                self.status.text = "Ready to explore"
            }
        }.resume()
    }

    private func addRoomieReply(_ text: String) {
        messages.append(LegacyMessage(text: text, fromRoomie: true))
        saveConversation()
        renderMessages()
    }

    private func localReply(for text: String) -> String {
        let value = text.lowercased()
        if value.contains("time") {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            return "It's \(formatter.string(from: Date()))."
        }
        if value.contains("hello") || value.contains("hi") { return "Hey! Ready for a new quest?" }
        if value.contains("joke") { return "Why did the avatar bring a ladder? To reach the next level." }
        return "I'm in offline buddy mode. Add a Gemini API key in the Key section to enable online replies."
    }

    @objc private func openPhotoPicker() {
        guard !juniorMode || allowPhotos else {
            status.text = "Photo questions are blocked by Junior Mode parent settings"
            return
        }
        let choice = UIAlertController(title: "Choose a photo source",
                                       message: "Select one image to show Roomie. Nothing is shared until you confirm Send.",
                                       preferredStyle: .actionSheet)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            choice.addAction(UIAlertAction(title: "Take a photo", style: .default) { _ in
                self.presentPhotoPicker(source: .camera)
            })
        }
        if UIImagePickerController.isSourceTypeAvailable(.photoLibrary) {
            choice.addAction(UIAlertAction(title: "Choose from Photos", style: .default) { _ in
                self.presentPhotoPicker(source: .photoLibrary)
            })
        }
        choice.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        presentPopoverSafe(choice)
    }

    private func presentPhotoPicker(source: UIImagePickerController.SourceType) {
        guard UIImagePickerController.isSourceTypeAvailable(source) else { return }
        let picker = UIImagePickerController()
        picker.sourceType = source
        picker.delegate = self
        present(picker, animated: true)
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        pendingPhoto = info[.originalImage] as? UIImage
        dismiss(animated: true) {
            self.input.text = "Please look at this photo and tell me what you notice."
            self.status.text = "Photo selected — tap Send to review and confirm before sharing"
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        dismiss(animated: true, completion: nil)
    }

    @objc private func startVoice() {
        guard !juniorMode || allowVoice else {
            status.text = "Voice input is blocked by Junior Mode parent settings"
            return
        }
        SFSpeechRecognizer.requestAuthorization { auth in
            guard auth == .authorized else {
                DispatchQueue.main.async { self.status.text = "Speech permission is required" }
                return
            }
            AVAudioSession.sharedInstance().requestRecordPermission { allowed in
                guard allowed else { return }
                DispatchQueue.main.async { self.beginVoiceRecognition() }
            }
        }
    }

    private func beginVoiceRecognition() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-GB")), recognizer.isAvailable else {
            status.text = "Speech recognition is unavailable"
            return
        }
        speechTask?.cancel()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let speech = SFSpeechAudioBufferRecognitionRequest()
            speechRequest = speech
            speech.shouldReportPartialResults = true
            let node = speechEngine.inputNode
            node.removeTap(onBus: 0)
            node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in
                speech.append(buffer)
            }
            speechEngine.prepare()
            try speechEngine.start()
            status.text = "Listening…"
            speechTask = recognizer.recognitionTask(with: speech) { result, error in
                if let result = result, result.isFinal {
                    let transcript = result.bestTranscription.formattedString
                    DispatchQueue.main.async {
                        self.input.text = transcript
                        self.status.text = "Voice input ready — review it and tap Send"
                        self.stopVoice()
                    }
                } else if error != nil {
                    DispatchQueue.main.async { self.stopVoice() }
                }
            }
        } catch {
            status.text = "Microphone error: \(error.localizedDescription)"
            stopVoice()
        }
    }

    private func stopVoice() {
        if speechEngine.isRunning { speechEngine.stop() }
        speechEngine.inputNode.removeTap(onBus: 0)
        speechRequest?.endAudio()
        speechTask?.cancel()
        speechTask = nil
        speechRequest = nil
        status.text = "Ready to explore"
    }

    @objc private func confirmSendFromKeyboard() -> Bool {
        confirmSend()
        return false
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        confirmSend()
        return false
    }

    private func presentPopoverSafe(_ alert: UIAlertController) {
        if let popover = alert.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        present(alert, animated: true)
    }
}
