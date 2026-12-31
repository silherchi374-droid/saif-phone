import SwiftUI

struct CallView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showDTMFPad = false

    private let dtmfKeys: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["*", "0", "#"]
    ]

    var body: some View {
        if let call = appState.activeCall {
            VStack(spacing: 24) {
                Spacer()
                Text(call.displayName ?? call.number)
                    .font(.largeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(call.number)
                    .font(.title3)
                    .foregroundColor(.secondary)
                if call.state == .connected {
                    Text("صوت واضح موفّر للإنترنت الضعيف")
                        .font(.subheadline)
                        .foregroundColor(.green)
                }
                Text(stateText(call.state))
                    .font(.headline)
                    .foregroundColor(.secondary)
                if let connectedAt = call.connectedAt {
                    Text(connectedAt, style: .timer)
                        .font(.title2)
                        .monospacedDigit()
                }
                Spacer()
                if showDTMFPad {
                    ForEach(dtmfKeys, id: \.self) { row in
                        HStack(spacing: 20) {
                            ForEach(row, id: \.self) { key in
                                Button(key) { appState.sendDTMF(key) }
                                    .font(.title2)
                                    .frame(width: 64, height: 64)
                                    .background(Color.gray.opacity(0.15))
                                    .clipShape(Circle())
                            }
                        }
                    }
                }
                HStack(spacing: 28) {
                    controlButton(
                        icon: call.isMuted ? "mic.slash.fill" : "mic.fill",
                        label: "كتم",
                        active: call.isMuted,
                        action: { appState.toggleMute() }
                    )
                    controlButton(
                        icon: "pause.fill",
                        label: "تعليق",
                        active: call.isHeld,
                        action: { appState.toggleHold() }
                    )
                    controlButton(
                        icon: "speaker.wave.3.fill",
                        label: "مكبر الصوت",
                        active: call.isSpeakerOn,
                        action: { appState.toggleSpeaker() }
                    )
                    controlButton(
                        icon: "circle.grid.3x3.fill",
                        label: "لوحة المفاتيح",
                        active: showDTMFPad,
                        action: { showDTMFPad.toggle() }
                    )
                }
                HStack(spacing: 32) {
                    if call.isIncoming && call.state == .ringing {
                        Button(action: { appState.answerActiveCall() }) {
                            Image(systemName: "phone.fill")
                                .font(.title)
                                .foregroundColor(.white)
                                .frame(width: 72, height: 72)
                                .background(Color.green)
                                .clipShape(Circle())
                        }
                    }
                    Button(action: { appState.endActiveCall() }) {
                        Image(systemName: "phone.down.fill")
                            .font(.title)
                            .foregroundColor(.white)
                            .frame(width: 72, height: 72)
                            .background(Color.red)
                            .clipShape(Circle())
                    }
                }
                Spacer()
            }
            .padding()
        } else {
            EmptyView()
        }
    }

    private func stateText(_ state: CallState) -> String {
        switch state {
        case .idle: return ""
        case .dialing: return "يتصل…"
        case .ringing: return "يرن…"
        case .connected: return "متصل"
        case .held: return "مُعلَّق"
        case .ended: return "انتهت المكالمة"
        }
    }

    private func controlButton(
        icon: String, label: String, active: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.title2)
                    .frame(width: 56, height: 56)
                    .background(active ? Color.blue : Color.gray.opacity(0.15))
                    .foregroundColor(active ? .white : .primary)
                    .clipShape(Circle())
                Text(label).font(.caption)
            }
        }
    }
}
