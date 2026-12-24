import Foundation

// MARK: - AI Auto-Allow settings

enum AIAutoApproveMode: String, Codable, CaseIterable, Identifiable {
    /// Always press the plain "Allow" (or "Allow once") button.
    case allow
    /// Press "Always allow" when the popup has one; otherwise press "Allow".
    case alwaysAllow

    var id: String { rawValue }

    var label: String {
        switch self {
        case .allow: return "Allow"
        case .alwaysAllow: return "Always Allow"
        }
    }

    var explanation: String {
        switch self {
        case .allow:
            return "Clicks the normal Allow button on AI permission popups."
        case .alwaysAllow:
            return "Clicks Always Allow when the popup has that button. If it doesn't, it clicks Allow."
        }
    }
}

struct AIAutoApproveConfig: Codable, Equatable {
    /// Off until the user turns it on.
    var enabled: Bool = false
    /// True once the AI Auto-Allow tile has been added to the button grid (so removing it sticks).
    var buttonPlaced: Bool = false

    enum CodingKeys: String, CodingKey { case enabled, buttonPlaced }

    init(enabled: Bool = false, buttonPlaced: Bool = false) {
        self.enabled = enabled
        self.buttonPlaced = buttonPlaced
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        buttonPlaced = try c.decodeIfPresent(Bool.self, forKey: .buttonPlaced) ?? false
    }
}

// MARK: - Button labels

enum PermissionButtonRole: Equatable {
    case deny
    case allow
    case alwaysAllow
    /// "Cancel" used as the refusal button in some Claude dialogs. Only counts when there is no Deny.
    case cancel
}

enum PermissionButtonMatcher {
    static func normalize(_ s: String) -> String {
        var t = s.lowercased()
        for (a, b) in [("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{00A0}", " "), ("\u{2026}", "")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        t = t.replacingOccurrences(of: "[^a-z0-9' ]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Classifies a button label. Returns nil for anything that isn't a permission answer button.
    static func role(for label: String) -> PermissionButtonRole? {
        let t = normalize(label)
        guard !t.isEmpty, t.count <= 48 else { return nil }

        let denyExact: Set<String> = ["deny", "don't allow", "dont allow", "do not allow", "reject", "decline",
                                      "no", "block", "deny once", "never allow", "don't allow this time", "refuse",
                                      "no deny", "deny esc"]
        if denyExact.contains(t) { return .deny }
        if t == "cancel" || t == "not now" { return .cancel }
        if t.hasPrefix("deny ") || t.hasPrefix("don't allow") || t.hasPrefix("do not allow") || t.hasPrefix("reject ") {
            return .deny
        }

        if t.hasPrefix("always allow") || t.hasPrefix("allow always") || t.hasPrefix("always approve")
            || t == "yes and don't ask again" || t == "allow and don't ask again" || t == "yes don't ask again" {
            return .alwaysAllow
        }

        let allowExact: Set<String> = ["allow", "allow once", "allow this time", "allow for this chat",
                                       "allow for this session", "allow for this task", "allow for this conversation",
                                       "yes", "approve", "accept", "yes allow", "allow access", "yes allow once",
                                       "allow for now", "yes proceed", "allow this", "yes allow for this chat"]
        if allowExact.contains(t) { return .allow }
        if t.hasPrefix("allow once") || t.hasPrefix("allow this time") || t.hasPrefix("yes allow")
            || t.hasPrefix("allow for this") { return .allow }
        // Claude Code style numbered options: "1 yes", "2 yes allow all edits", "3 no and tell claude..."
        if t.range(of: "^[0-9] ", options: .regularExpression) != nil {
            let rest = String(t.dropFirst(2))
            if rest.hasPrefix("no") { return .deny }
            if rest.hasPrefix("yes") && rest.contains("don't ask again") { return .alwaysAllow }
            if rest.hasPrefix("yes") { return .allow }
        }
        return nil
    }
}

// MARK: - Which apps / pages count as AI apps

enum AIAppMatcher {
    /// Bundle identifier prefixes of native AI apps.
    static let aiBundlePrefixes: [String] = [
        "com.anthropic.",            // Claude
        "com.openai.",               // ChatGPT, Codex
        "com.todesktop.230313mzl4w4u92", // Cursor
        "com.google.gemini",
        "ai.perplexity.",
        "com.microsoft.copilot", "com.microsoft.m365copilot",
        "com.xai.", "ai.x.grok", "com.grok.", "com.anysphere.",
        "com.exafunction.windsurf", "com.windsurf.",
        "dev.zed.zed", "com.lmstudio.", "ai.elementlabs.lmstudio",
        "com.electron.ollama", "com.mistral", "com.deepseek",
        "com.google.antigravity", "com.trae."
    ]

    static let aiNameWords: [String] = [
        "claude", "chatgpt", "codex", "cursor", "gemini", "grok", "perplexity", "copilot",
        "windsurf", "ollama", "lm studio", "deepseek", "mistral", "antigravity", "poe"
    ]

    static let browserBundleIDs: Set<String> = [
        "com.apple.safari", "com.apple.safaritechnologypreview",
        "com.google.chrome", "com.google.chrome.beta", "com.google.chrome.canary", "com.google.chrome.dev",
        "com.microsoft.edgemac", "com.brave.browser", "company.thebrowser.browser", "company.thebrowser.dia",
        "org.mozilla.firefox", "com.operasoftware.opera", "com.vivaldi.vivaldi", "org.chromium.chromium",
        "com.sigmaos.sigmaos.macos", "ai.perplexity.comet", "com.kagi.orion"
    ]

    static let aiSiteMarkers: [String] = [
        "claude.ai", "claude", "chatgpt.com", "chatgpt", "chat.openai.com", "openai",
        "gemini.google.com", "gemini", "grok.com", "grok", "perplexity.ai", "perplexity",
        "copilot.microsoft.com", "copilot", "cursor.com", "cursor agents", "chat.deepseek.com", "deepseek",
        "poe.com", "chat.mistral.ai", "mistral", "huggingface.co/chat", "meta.ai",
        "aistudio.google.com", "notebooklm", "github copilot", "lovable", "bolt.new", "replit"
    ]

    /// Apps that must never be touched (system permission / password dialogs, Hub itself).
    static let excludedBundleIDs: Set<String> = [
        "com.codie.quicklaunch",
        "com.apple.securityagent", "com.apple.usernotificationcenter", "com.apple.tcc",
        "com.apple.coreservicesuiagent", "com.apple.systempreferences", "com.apple.loginwindow",
        "com.apple.authorizationhost", "com.apple.keychainaccess",
        "com.apple.finder", "com.apple.installer", "com.apple.dock", "com.apple.spotlight",
        "com.apple.appstore", "com.apple.storekitagent"
    ]

    static func isExcluded(bundleID: String?) -> Bool {
        guard let b = bundleID?.lowercased() else { return true }
        if excludedBundleIDs.contains(b) { return true }
        if b.hasPrefix("com.apple.security") || b.hasPrefix("com.apple.usernotifications") { return true }
        return false
    }

    static func isBrowser(bundleID: String?) -> Bool {
        guard let b = bundleID?.lowercased() else { return false }
        return browserBundleIDs.contains(b)
    }

    static func isNativeAIApp(bundleID: String?, name: String?) -> Bool {
        if let b = bundleID, aiBundlePrefixes.contains(where: { b.lowercased().hasPrefix($0.lowercased()) }) {
            return true
        }
        if let n = name?.lowercased() {
            return aiNameWords.contains(where: { n == $0 || n.hasPrefix($0 + " ") || n.hasSuffix(" " + $0) })
        }
        return false
    }

    /// For browser windows: does the title or URL look like an AI site?
    static func looksLikeAIPage(title: String, url: String) -> Bool {
        let hay = (title + " " + url).lowercased()
        return aiSiteMarkers.contains(where: { hay.contains($0) })
    }
}

// MARK: - Safety scan (local rules only, never sent anywhere)

enum SafetyVerdict: Equatable {
    case safe
    case unsafe(String)
    case unreadable
}

enum PermissionSafetyScanner {
    struct Rule {
        let label: String
        let pattern: String
    }

    static let unsafeRules: [Rule] = [
        // Deleting / wiping
        Rule(label: "deleting or wiping files", pattern: #"\b(delete|deletes|deleting|deletion|wipe|wipes|wiping|erase|erases|erasing|purge|permanently remove|remove all|empty (the )?(trash|recycle bin)|shred|factory reset)\b"#),
        Rule(label: "destructive shell command", pattern: #"(^|[\s;&|(`'"])(rm|rmdir|unlink|srm)\s"#),
        Rule(label: "destructive shell command", pattern: #"\bfind\b.*\s-delete\b"#),
        Rule(label: "disk erase or overwrite", pattern: #"\b(diskutil\s+(erase\w*|reformat|zerodisk|secureerase)|mkfs|newfs|dd\s+.*of=/dev/|format (the |your )?(disk|drive|volume|mac))\b"#),
        Rule(label: "overwriting files", pattern: #"(>\s*/dev/(disk|rdisk)|:\s*>\s*\S+|truncate\s+-s\s*0)"#),
        // Admin rights / disabling security
        Rule(label: "administrator (sudo) command", pattern: #"(^|[\s;&|(`'"])(sudo|doas)\b"#),
        Rule(label: "administrator rights", pattern: #"\b(as (an )?administrator|admin(istrator)? (rights|privileges|password)|root access|as root)\b"#),
        Rule(label: "disabling security", pattern: #"\b(disable|disabling|turn off|turning off|bypass|bypassing|deactivate)\b.{0,40}\b(firewall|gatekeeper|sip|system integrity|filevault|antivirus|security|protection|secure boot)\b"#),
        Rule(label: "disabling security", pattern: #"\b(spctl\s+--master-disable|csrutil\s+disable|tccutil\s+reset)\b"#),
        Rule(label: "dangerous system command", pattern: #"\b(chmod\s+(-r\s+)?[0-7]*7{2,}|chown\s+-r|shutdown\s|reboot\b|killall\s)"#),
        // Secrets
        Rule(label: "passwords, keys, or secrets", pattern: #"\b(passwords?|passcodes?|passphrases?|credentials?|secrets?|secret keys?|api[ _-]?keys?|private keys?|ssh keys?|access tokens?|auth(entication)? tokens?|recovery codes?|keychain|seed phrase|\.env\b|id_rsa|id_ed25519|cookies?)\b"#),
        Rule(label: "sending data somewhere", pattern: #"\b(upload|send|post|transmit|exfiltrate|leak)\b.{0,60}\b(to|via)\b.{0,30}\b(server|url|https?|site|e-?mail|webhook|external|remote|third[- ]party)\b"#),
        // Money
        Rule(label: "purchase or payment", pattern: #"\b(purchase|purchases|purchasing|buy|buying|checkout|payment|payments|pay for|paying|credit card|debit card|billing|subscribe|subscription|place (an |the )?order|add to cart|apple pay|paypal|venmo|transfer money|wire transfer|bank account)\b"#),
        // Malware-like
        Rule(label: "malware-like behavior", pattern: #"\b(malware|keylogger|key logger|ransomware|rootkit|spyware|trojan|backdoor|reverse shell|botnet|cryptominer|crypto miner)\b"#),
        Rule(label: "downloading and running code", pattern: #"(curl|wget)\b[^\n]*\|\s*(sudo\s+)?(ba|z|da)?sh\b"#),
        Rule(label: "installing system software", pattern: #"\b(install|installing)\b.{0,30}\b(kernel extension|kext|system extension|launch agent|launch daemon|login item)\b"#),
        Rule(label: "remote access", pattern: #"\b(enable|turn on|start)\b.{0,20}\b(remote login|remote management|screen sharing)\b"#)
    ]

    /// Words that by themselves say nothing about what the AI actually wants to do.
    static let fillerWords: Set<String> = [
        "allow", "claude", "chatgpt", "gemini", "grok", "cursor", "copilot", "perplexity", "codex", "ai",
        "to", "do", "this", "that", "it", "the", "a", "an", "action", "tool", "permission", "permissions",
        "required", "needed", "request", "requested", "requesting", "wants", "want", "would", "like",
        "please", "confirm", "approve", "approval", "continue", "proceed", "run", "use", "using", "command", "commands",
        "agent", "assistant", "app", "code", "is", "are", "you", "your", "sure", "ok", "okay", "for",
        "once", "always", "deny", "yes", "no", "don't", "dont", "not", "reject", "cancel", "asks", "asking",
        "needs", "need", "access", "of", "and", "or", "in", "on", "with", "from", "can", "may", "i", "we",
        "let", "will", "following", "below", "these", "details", "more", "show", "hide", "see"
    ]

    static func normalize(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
    }

    /// True when the text carries no real description of the action.
    static func isGeneric(_ text: String) -> Bool {
        var t = normalize(text)
        t = t.replacingOccurrences(of: "[^a-z0-9'. ]+", with: " ", options: .regularExpression)
        let words = t.split(separator: " ").map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
        return words.allSatisfy { $0.isEmpty || fillerWords.contains($0) || Int($0) != nil }
    }

    static func scan(_ actionText: String) -> SafetyVerdict {
        let trimmed = actionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || isGeneric(trimmed) { return .unreadable }
        let t = normalize(trimmed)
        for rule in unsafeRules {
            if t.range(of: rule.pattern, options: [.regularExpression]) != nil {
                return .unsafe(rule.label)
            }
        }
        return .safe
    }
}

// MARK: - Popup tree analysis (works on a plain tree so it can be unit tested)

struct PopupNode {
    var role: String
    var subrole: String = ""
    var title: String = ""
    var value: String = ""
    var description: String = ""
    /// Opaque handle used by the caller to press the element.
    var handle: Int = -1
    var children: [PopupNode] = []

    var label: String {
        for s in [title, description, value] where !s.trimmingCharacters(in: .whitespaces).isEmpty { return s }
        return ""
    }

    var isButton: Bool {
        role == "AXButton" || role == "AXMenuButton" || role == "AXLink" || role == "AXPopUpButton"
    }

    var isSecure: Bool { subrole == "AXSecureTextField" || role == "AXSecureTextField" }
}

struct DetectedPermissionPrompt: Equatable {
    var denyHandle: Int?
    var allowHandle: Int?
    var alwaysAllowHandle: Int?
    var actionText: String
    var hasSecureField: Bool

    var signature: String {
        actionText + "|" + String(denyHandle ?? -1) + "|" + String(allowHandle ?? -1) + "|" + String(alwaysAllowHandle ?? -1)
    }
}

enum PermissionPopupAnalyzer {
    static let promptPhrases: [String] = [
        "allow", "permission", "wants to", "would like to", "approve", "approval", "asking to",
        "let claude", "let chatgpt", "do you want", "can i ", "may i ", "requesting"
    ]

    struct Flat {
        var node: PopupNode
        var parent: Int
        var depth: Int
    }

    static func flatten(_ root: PopupNode) -> [Flat] {
        var out: [Flat] = []
        func walk(_ n: PopupNode, parent: Int, depth: Int) {
            let idx = out.count
            out.append(Flat(node: n, parent: parent, depth: depth))
            if depth > 60 || out.count > 6000 { return }
            for c in n.children { walk(c, parent: idx, depth: depth + 1) }
        }
        walk(root, parent: -1, depth: 0)
        return out
    }

    static func ancestors(_ i: Int, _ flat: [Flat]) -> [Int] {
        var res: [Int] = []
        var p = flat[i].parent
        while p >= 0 { res.append(p); p = flat[p].parent }
        return res
    }

    static func descendants(_ i: Int, _ flat: [Flat]) -> [Int] {
        // Children always come after their parent in pre-order, so one forward pass is enough.
        var res: [Int] = []
        var inSub = Set<Int>([i])
        var j = i + 1
        while j < flat.count {
            if inSub.contains(flat[j].parent) {
                inSub.insert(j)
                res.append(j)
            } else if flat[j].depth <= flat[i].depth {
                break
            }
            j += 1
        }
        return res
    }

    static func texts(in subtreeRoot: Int, _ flat: [Flat]) -> [String] {
        var res: [String] = []
        let all = [subtreeRoot] + descendants(subtreeRoot, flat)
        for j in all {
            let n = flat[j].node
            if n.isButton { continue }
            for s in [n.title, n.value, n.description] {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty && !res.contains(t) { res.append(t) }
            }
        }
        return res
    }

    /// Finds permission popups in a window/sheet tree.
    static func findPrompts(in root: PopupNode) -> [DetectedPermissionPrompt] {
        let flat = flatten(root)
        var buttonsByRole: [(Int, PermissionButtonRole)] = []
        var cancelCandidates: [Int] = []
        for (i, f) in flat.enumerated() where f.node.isButton {
            if let r = PermissionButtonMatcher.role(for: f.node.label) {
                buttonsByRole.append((i, r))
            }
            if f.node.isButton && PermissionButtonMatcher.normalize(f.node.label) == "cancel" {
                cancelCandidates.append(i)
            }
        }
        var denies = buttonsByRole.filter { $0.1 == .deny }.map { $0.0 }
        // Claude dialogs that refuse with "Cancel" (and have no Deny): treat Cancel as the refusal button.
        if denies.isEmpty {
            for cIdx in cancelCandidates {
                for a in ancestors(cIdx, flat) {
                    let inside = descendants(a, flat)
                    if buttonsByRole.contains(where: { inside.contains($0.0) && ($0.1 == .allow || $0.1 == .alwaysAllow) }) {
                        let txt = texts(in: a, flat).joined(separator: " ").lowercased()
                        if promptPhrases.contains(where: { txt.contains($0) }) {
                            buttonsByRole.append((cIdx, .deny))
                            denies.append(cIdx)
                        }
                        break
                    }
                }
            }
        }
        guard !denies.isEmpty else { return [] }

        var prompts: [DetectedPermissionPrompt] = []
        var usedContainers = Set<Int>()

        for d in denies {
            // Smallest ancestor of the Deny button that also contains an Allow-type button.
            var container: Int? = nil
            for a in ancestors(d, flat) {
                let inside = descendants(a, flat)
                if buttonsByRole.contains(where: { inside.contains($0.0) && $0.1 != .deny }) {
                    container = a
                    break
                }
            }
            guard let c = container, !usedContainers.contains(c) else { continue }
            usedContainers.insert(c)

            let inside = descendants(c, flat)
            let group = buttonsByRole.filter { inside.contains($0.0) }
            let buttonCount = inside.filter { flat[$0].node.isButton }.count
            // A huge container with many buttons is a whole app window, not a small popup.
            if buttonCount > 12 { continue }

            let deny = group.first { $0.1 == .deny }?.0
            let allow = group.first { $0.1 == .allow }?.0
            let always = group.first { $0.1 == .alwaysAllow }?.0
            guard allow != nil || always != nil else { continue }

            // Any password field anywhere in this window means: hands off.
            let secure = flat.contains { $0.node.isSecure }

            // Action text: container text; if the container only holds the buttons, look a bit higher.
            var textParts = texts(in: c, flat)
            var up = flat[c].parent
            var hops = 0
            while textParts.joined(separator: " ").count < 4 && up >= 0 && hops < 3 {
                let upButtons = descendants(up, flat).filter { flat[$0].node.isButton }.count
                if upButtons > 12 { break }
                textParts = texts(in: up, flat)
                up = flat[up].parent
                hops += 1
            }
            let actionText = textParts.joined(separator: "\n")

            // Require permission wording so random Deny/Allow-looking pairs aren't treated as prompts.
            let lower = actionText.lowercased()
            guard promptPhrases.contains(where: { lower.contains($0) }) else { continue }

            prompts.append(DetectedPermissionPrompt(
                denyHandle: deny.map { flat[$0].node.handle },
                allowHandle: allow.map { flat[$0].node.handle },
                alwaysAllowHandle: always.map { flat[$0].node.handle },
                actionText: actionText,
                hasSecureField: secure
            ))
        }
        return prompts
    }
}

// MARK: - Decision

enum AutoApproveChoice: Equatable {
    case pressAllow
    case pressAlwaysAllow
    case pressDeny
    /// Leave the popup alone for the user.
    case leave(String)
}

enum AutoApproveDecider {
    static func decide(prompt: DetectedPermissionPrompt, mode: AIAutoApproveMode) -> (choice: AutoApproveChoice, verdict: SafetyVerdict) {
        if prompt.hasSecureField { return (.leave("password field in popup"), .unreadable) }
        let verdict = PermissionSafetyScanner.scan(prompt.actionText)
        switch verdict {
        case .unreadable:
            return (.leave("couldn't read what it's asking to do"), verdict)
        case .unsafe:
            if prompt.denyHandle != nil { return (.pressDeny, verdict) }
            return (.leave("unsafe but no Deny button"), verdict)
        case .safe:
            // Always prefer Always Allow; fall back to Allow when the popup has no Always Allow button.
            if prompt.alwaysAllowHandle != nil { return (.pressAlwaysAllow, verdict) }
            if prompt.allowHandle != nil { return (.pressAllow, verdict) }
            return (.leave("no Allow button"), verdict)
        }
    }
}
