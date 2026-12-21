import SwiftUI
import UIKit

/// A mic for a search bar, with a small switch for the language spoken. Words fill `text` live
/// while they are spoken, so the results update as the person talks.
struct VoiceSearchButton: View {
    @Binding var text: String
    var tint: Color

    @State private var voice = VoiceSearchController()
    @AppStorage("voiceSearchLanguage") private var languageRaw = VoiceSearchLanguage.kannada.rawValue
    @Environment(\.openURL) private var openURL

    private var language: VoiceSearchLanguage {
        VoiceSearchLanguage(rawValue: languageRaw) ?? .kannada
    }

    var body: some View {
        HStack(spacing: 8) {
            languageSwitch
            micButton
        }
        .onDisappear { voice.stop() }
        .alert("Allow voice search", isPresented: deniedBinding) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Turn on Microphone and Speech Recognition for CSI Hymns in Settings to search by voice.")
        }
        .alert("Voice search", isPresented: unavailableBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(unavailableMessage)
        }
    }

    private var languageSwitch: some View {
        Button {
            voice.stop()
            languageRaw = language.next.rawValue
            HapticsManager.shared.triggerSelection()
        } label: {
            Text(language.shortLabel)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(minWidth: 26, minHeight: 22)
                .overlay(Capsule().stroke(tint.opacity(0.45), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voice search language: \(language.name)")
        .accessibilityHint("Switches to \(language.next.name)")
    }

    private var micButton: some View {
        Button {
            if !voice.isListening {
                text = ""
                // Put the keyboard away so the results the voice brings up can be seen.
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            voice.toggle(language: language) { heard in text = heard }
        } label: {
            Image(systemName: voice.isListening ? "mic.fill" : "mic")
                .font(.body.weight(.semibold))
                .foregroundStyle(voice.isListening ? Color.red : tint)
                .symbolEffect(.pulse, isActive: voice.isListening)
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isListening ? "Stop voice search" : "Search by voice in \(language.name)")
    }

    private var deniedBinding: Binding<Bool> {
        Binding(get: { voice.state == .denied }, set: { if !$0 { voice.acknowledgeProblem() } })
    }

    private var unavailableBinding: Binding<Bool> {
        Binding(get: { if case .unavailable = voice.state { true } else { false } },
                set: { if !$0 { voice.acknowledgeProblem() } })
    }

    private var unavailableMessage: String {
        if case .unavailable(let message) = voice.state { return message }
        return ""
    }
}
