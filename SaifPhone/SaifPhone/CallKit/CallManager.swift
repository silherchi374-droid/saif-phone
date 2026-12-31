import AVFoundation
import CallKit
import Foundation

/// Wraps CallKit: reports calls to the native phone UI and translates the
/// user's CallKit actions (answer / end / mute / hold / DTMF) into callbacks
/// for AppState. It never talks to the SIP engine directly.
///
/// Phase 1 note: CallKit works while the app is running. Without PushKit
/// (paid Apple account — Saif has none) iOS cannot wake a suspended app,
/// so incoming calls only ring while the app is open or freshly
/// backgrounded — the same limit Linphone has today.
final class CallManager: NSObject, ObservableObject {
    private let provider: CXProvider
    private let controller = CXCallController()

    /// Fired when CallKit asks us to place the outgoing call (user tapped
    /// Call, or the system accepted the start request).
    var onStartOutgoing: ((UUID) -> Void)?
    var onAnswer: ((UUID) -> Void)?
    var onEnd: ((UUID) -> Void)?
    var onMute: ((UUID, Bool) -> Void)?
    var onHold: ((UUID, Bool) -> Void)?
    var onDTMF: ((UUID, String) -> Void)?

    override init() {
        // localizedName is get-only in the current SDK; iOS takes the
        // provider name from the app bundle automatically.
        let config = CXProviderConfiguration()
        config.supportsVideo = false
        config.maximumCallGroups = 1
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.phoneNumber]
        config.includesCallsInRecents = true
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    // MARK: - Outgoing

    func startOutgoingCall(uuid: UUID, number: String) {
        let handle = CXHandle(type: .phoneNumber, value: number)
        let action = CXStartCallAction(call: uuid, handle: handle)
        controller.request(CXTransaction(action: action)) { error in
            if let error = error {
                print("CallKit: start call failed: \(error.localizedDescription)")
            }
        }
    }

    func reportOutgoingConnecting(uuid: UUID) {
        provider.reportOutgoingCall(with: uuid, startedConnectingAt: Date())
    }

    func reportOutgoingConnected(uuid: UUID) {
        provider.reportOutgoingCall(with: uuid, connectedAt: Date())
    }

    // MARK: - Incoming

    func reportIncomingCall(uuid: UUID, number: String, displayName: String?) {
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .phoneNumber, value: number)
        update.localizedCallerName = displayName
        update.hasVideo = false
        update.supportsDTMF = true
        update.supportsHolding = true
        provider.reportNewIncomingCall(with: uuid, update: update) { error in
            if let error = error {
                print("CallKit: report incoming failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - End

    func endCall(uuid: UUID) {
        let action = CXEndCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { _ in }
    }
}

// MARK: - CXProviderDelegate

extension CallManager: CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        // Audio session / provider reset — nothing to restore in phase 1.
    }

    func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
        onStartOutgoing?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        onAnswer?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        onEnd?(action.callUUID)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
        onMute?(action.callUUID, action.isMuted)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
        onHold?(action.callUUID, action.isOnHold)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXPlayDTMFCallAction) {
        onDTMF?(action.callUUID, action.digits)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // Phase 2: PJSIP takes over the audio session here.
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        // Phase 2: PJSIP releases the audio session here.
    }

    func provider(_ provider: CXProvider, timedOutPerforming action: CXAction) {
        action.fulfill()
    }
}
