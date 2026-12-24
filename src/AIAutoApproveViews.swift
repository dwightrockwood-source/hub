import SwiftUI

// MARK: - AI Auto-Allow Settings

struct AIAutoApproveSettingsView: View {
    @ObservedObject var model: HubModel
    let actions: SettingsActions

    private func update(_ mutate: (inout AIAutoApproveConfig) -> Void) {
        var cfg = model.config
        mutate(&cfg.aiAutoApprove)
        actions.saveConfig(cfg)
    }

    private var on: Bool { model.config.aiAutoApprove.enabled }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("AI Auto-Allow")
                        .font(.system(size: 20, weight: .bold))
                    Text("Answers permission popups from AI apps like Claude, ChatGPT, Cursor, Grok, and Gemini for you.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard(title: "Status") {
                    Toggle("Automatically answer AI permission popups", isOn: Binding(
                        get: { model.config.aiAutoApprove.enabled },
                        set: { value in update { $0.enabled = value } }
                    ))
                    .toggleStyle(.switch)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(on ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 8, height: 8)
                        Text(on ? "On: watching AI apps for permission popups" : "Off")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(on ? .green : .secondary)
                    }

                    if on && !model.aiAutoApproveStatus.accessibilityOK {
                        Label("Hub needs Accessibility permission to see and click popup buttons.", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.orange)
                    }

                    Text("You can also turn this on and off with the AI Auto-Allow button in the Hub panel. It lights up like Keep Awake while it's on.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    Divider()

                    Text("When it's on, Hub clicks Always Allow. If the popup has no Always Allow button, it clicks Allow.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard(title: "Safety Check") {
                    Text("Before clicking, Hub quickly checks the popup's text on this Mac. It clicks Deny only when the request is clearly unsafe:")
                        .font(.system(size: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach([
                            "Deleting, wiping, or erasing files or disks (including rm -rf)",
                            "sudo or administrator commands, or turning off security like the firewall or Gatekeeper",
                            "Reading, stealing, or sending passwords, keys, tokens, or other secrets",
                            "Purchases, payments, or checkout",
                            "Malware-like behavior, such as downloading and running unknown scripts"
                        ], id: \.self) { line in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "xmark.shield.fill").foregroundStyle(.red).font(.system(size: 10.5))
                                Text(line).font(.system(size: 11.5))
                            }
                        }
                    }
                    Text("Normal things like reading, editing, searching, and everyday commands are allowed. If Hub can't tell what the popup is asking, it leaves that popup for you to answer.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Text("The check runs only on this Mac. Popup text is never sent to any online AI.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                SettingsCard(title: "Activity") {
                    HStack(spacing: 18) {
                        stat("Allowed", model.aiAutoApproveStatus.allowedCount, .green)
                        stat("Denied", model.aiAutoApproveStatus.deniedCount, .red)
                        stat("Left for you", model.aiAutoApproveStatus.leftCount, .orange)
                    }
                    if !model.aiAutoApproveStatus.lastMessage.isEmpty {
                        Text(model.aiAutoApproveStatus.lastMessage)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Heads up: while this is on, AI apps can do allowed actions without you reading each popup. Turn it off any time with the AI Auto-Allow button in Hub.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
        }
    }

    private func stat(_ label: String, _ n: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(n)").font(.system(size: 18, weight: .bold)).monospacedDigit().foregroundStyle(color)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}
