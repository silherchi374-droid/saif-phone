import Foundation

/// Central app state. Owns the SIP engine, the CallKit manager, settings,
/// call history, the blocklist and the gateway command log.
/// All UI talks to this object only — never directly to the engine.
///
/// Phase 1 engine: StubSipEngine (simulated). Phase 2: swap the one line in
/// init() to PjsipEngine() — no other file changes.
@MainActor
final class AppState: ObservableObject {
    struct ActiveCall: Identifiable {
        let id: UUID
        let number: String
        let displayName: String?
        let isIncoming: Bool
        var state: CallState
        let startedAt: Date
        var connectedAt: Date?
        var isMuted = false
        var isHeld = false
        var isSpeakerOn = false
    }

    @Published var settings: GatewaySettings {
        didSet { settings.save() }
    }
    @Published var registrationState: RegistrationState = .unregistered
    @Published var activeCall: ActiveCall?
    @Published var history: [CallRecord] = []
    @Published var blockedNumbers: [BlockedNumber] = []
    @Published var commandLog: [String] = []
    @Published var lastError: String?
    @Published var discoveryStatus: String?

    let engine: SipEngine
    let callManager = CallManager()
    let contacts = ContactStore()
    private let historyStore = CallHistoryStore()
    private let blockedKey = "saifphone.blockedNumbers"
    private var rediscoveryAttempted = false

    private lazy var gatewayClient = GatewayClient(engine: engine)

    init() {
        self.settings = GatewaySettings.load()
        if let data = UserDefaults.standard.data(forKey: blockedKey),
           let decoded = try? JSONDecoder().decode([BlockedNumber].self, from: data) {
            self.blockedNumbers = decoded
        }
        self.history = historyStore.load()

        // Real PJSIP engine (Phase 2). StubSipEngine kept for UI tests.
        let engine = PjsipEngine()
        self.engine = engine
        engine.delegate = self
        wireCallManager()
    }

    // MARK: - Registration

    var isRegistered: Bool {
        registrationState == .registered
    }

    func register() {
        lastError = nil
        guard let password = KeychainHelper.loadPassword(), !password.isEmpty else {
            lastError = "أدخل كلمة سر البوابة (Softphone password) في الإعدادات."
            return
        }
        // Automatic discovery first: the Infinix IP changes, so find the
        // gateway on the local subnet and register to it. Manual IP in
        // Settings stays as fallback when discovery finds nothing.
        discoveryStatus = "جاري البحث عن البوابة…"
        GatewayDiscovery.discover(port: settings.port) { [weak self] found in
            Task { @MainActor in
                guard let self = self else { return }
                if let found = found {
                    self.settings.host = found
                    self.discoveryStatus = "تم العثور على البوابة: \(found)"
                } else {
                    self.discoveryStatus = nil
                }
                if let problem = self.settings.validate() {
                    self.lastError = problem
                    return
                }
                self.engine.register(account: self.settings.makeAccount(password: password))
            }
        }
    }

    func unregister() {
        engine.unregister()
    }

    func savePassword(_ password: String) {
        KeychainHelper.save(password: password)
    }

    // MARK: - Calls

    func call(number rawNumber: String) {
        let number = SipCommand.normalizeNumber(rawNumber)
        guard !number.isEmpty else { return }
        guard isRegistered else {
            lastError = "سجّل الدخول إلى البوابة أولاً."
            return
        }
        let uuid = UUID()
        let name = contacts.name(for: number)
        activeCall = ActiveCall(
            id: uuid, number: number, displayName: name,
            isIncoming: false, state: .dialing, startedAt: Date()
        )
        callManager.startOutgoingCall(uuid: uuid, number: number)
    }

    func answerActiveCall() {
        guard let call = activeCall else { return }
        engine.answerCall(uuid: call.id)
    }

    func endActiveCall() {
        guard let call = activeCall else { return }
        engine.endCall(uuid: call.id)
        callManager.endCall(uuid: call.id)
    }

    func toggleMute() {
        guard let call = activeCall else { return }
        let muted = !call.isMuted
        engine.setMuted(muted, for: call.id)
        activeCall?.isMuted = muted
    }

    func toggleHold() {
        guard let call = activeCall else { return }
        engine.setHeld(!call.isHeld, for: call.id)
    }

    func toggleSpeaker() {
        guard let call = activeCall else { return }
        let on = !call.isSpeakerOn
        engine.setSpeakerOn(on)
        activeCall?.isSpeakerOn = on
    }

    func sendDTMF(_ digits: String) {
        guard let call = activeCall else { return }
        engine.sendDTMF(digits, for: call.id)
    }

    /// Debug only (Settings): drives the CallKit incoming-call flow with
    /// no gateway. Works only while the engine is the stub.
    func simulateIncomingCall() {
        (engine as? StubSipEngine)?.simulateIncomingCall(number: "+216 29 154 710")
    }

    // MARK: - Blocklist

    func isBlocked(number rawNumber: String) -> Bool {
        let number = SipCommand.normalizeNumber(rawNumber)
        if number.isEmpty {
            // Hidden / private number.
            return settings.blockHiddenNumbers
        }
        return blockedNumbers.contains { SipCommand.numbersMatch($0.number, number) }
    }

    func addBlocked(number rawNumber: String) {
        let number = SipCommand.normalizeNumber(rawNumber)
        guard !number.isEmpty,
              !blockedNumbers.contains(where: { SipCommand.numbersMatch($0.number, number) })
        else { return }
        blockedNumbers.append(BlockedNumber(number: number))
        saveBlocked()
    }

    func removeBlocked(_ entry: BlockedNumber) {
        blockedNumbers.removeAll { $0.id == entry.id }
        saveBlocked()
    }

    func deleteHistory(at offsets: IndexSet) {
        history.remove(atOffsets: offsets)
        historyStore.save(history)
    }

    private func saveBlocked() {
        guard let data = try? JSONEncoder().encode(blockedNumbers) else { return }
        UserDefaults.standard.set(data, forKey: blockedKey)
    }

    // MARK: - Gateway commands

    func sendSms(number: String, text: String) -> Bool {
        guard isRegistered else {
            lastError = "سجّل الدخول إلى البوابة أولاً."
            return false
        }
        return gatewayClient.sendSms(number: number, text: text)
    }

    func runUssd(code: String?) -> Bool {
        guard isRegistered else {
            lastError = "سجّل الدخول إلى البوابة أولاً."
            return false
        }
        return gatewayClient.runUssd(code: code)
    }

    func restartGateway() {
        guard isRegistered else {
            lastError = "سجّل الدخول إلى البوابة أولاً."
            return
        }
        gatewayClient.restartGateway()
        logCommand("RESTART ← أُرسل (انتظر تأكيد إعادة التسجيل)")
    }

    func findPhone(stop: Bool) {
        guard isRegistered else {
            lastError = "سجّل الدخول إلى البوابة أولاً."
            return
        }
        gatewayClient.findPhone(stop: stop)
    }

    func logCommand(_ text: String) {
        let stamp = DateFormatter.localizedString(
            from: Date(), dateStyle: .none, timeStyle: .short)
        commandLog.insert("[\(stamp)] \(text)", at: 0)
        commandLog = Array(commandLog.prefix(50))
    }

    // MARK: - Private

    private func wireCallManager() {
        callManager.onStartOutgoing = { [weak self] uuid in
            Task { @MainActor in
                guard let self = self, let call = self.activeCall, call.id == uuid else { return }
                self.engine.makeCall(to: call.number, uuid: uuid)
            }
        }
        callManager.onAnswer = { [weak self] uuid in
            Task { @MainActor in
                guard let self = self, self.activeCall?.id == uuid else { return }
                self.engine.answerCall(uuid: uuid)
            }
        }
        callManager.onEnd = { [weak self] uuid in
            Task { @MainActor in
                guard let self = self, self.activeCall?.id == uuid else { return }
                self.engine.endCall(uuid: uuid)
            }
        }
        callManager.onMute = { [weak self] uuid, muted in
            Task { @MainActor in
                guard let self = self, self.activeCall?.id == uuid else { return }
                self.engine.setMuted(muted, for: uuid)
                self.activeCall?.isMuted = muted
            }
        }
        callManager.onHold = { [weak self] uuid, held in
            Task { @MainActor in
                guard let self = self, self.activeCall?.id == uuid else { return }
                self.engine.setHeld(held, for: uuid)
            }
        }
        callManager.onDTMF = { [weak self] uuid, digits in
            Task { @MainActor in
                guard let self = self, self.activeCall?.id == uuid else { return }
                self.engine.sendDTMF(digits, for: uuid)
            }
        }
    }

    private func finishCall(_ call: ActiveCall, answered: Bool) {
        let direction: CallDirection
        if call.isIncoming {
            direction = answered ? .incoming : .missed
        } else {
            direction = .outgoing
        }
        let duration: Int
        if let connectedAt = call.connectedAt {
            duration = max(0, Int(Date().timeIntervalSince(connectedAt)))
        } else {
            duration = 0
        }
        var records = history
        records.insert(
            CallRecord(
                number: call.number,
                displayName: call.displayName,
                direction: direction,
                durationSeconds: duration
            ),
            at: 0
        )
        history = records
        historyStore.save(records)
        activeCall = nil
    }
}

// MARK: - SipEngineDelegate

extension AppState: SipEngineDelegate {
    func sipEngine(_ engine: SipEngine, didChangeRegistration state: RegistrationState) {
        registrationState = state
        if case let .failed(message) = state {
            lastError = message
            // IP may have changed: search again once, then re-register.
            if !rediscoveryAttempted {
                rediscoveryAttempted = true
                register()
            }
        }
        if state == .registered { rediscoveryAttempted = false }
    }

    func sipEngine(_ engine: SipEngine, didReceiveIncomingCall call: IncomingCall) {
        if isBlocked(number: call.number) {
            // Client-side block: never ring, log as missed.
            engine.endCall(uuid: call.uuid)
            var records = history
            records.insert(
                CallRecord(number: call.number, displayName: call.displayName, direction: .missed),
                at: 0
            )
            history = records
            historyStore.save(records)
            return
        }
        let name = settings.callerNameLookup
            ? (contacts.name(for: call.number) ?? call.displayName)
            : call.displayName
        activeCall = ActiveCall(
            id: call.uuid, number: call.number, displayName: name,
            isIncoming: true, state: .ringing, startedAt: Date()
        )
        callManager.reportIncomingCall(uuid: call.uuid, number: call.number, displayName: name)
    }

    func sipEngine(_ engine: SipEngine, callStateChanged state: CallState, for uuid: UUID?) {
        guard var call = activeCall, call.id == uuid else { return }
        switch state {
        case .dialing:
            call.state = .dialing
            callManager.reportOutgoingConnecting(uuid: call.id)
        case .ringing:
            call.state = .ringing
        case .connected:
            call.state = .connected
            if call.connectedAt == nil { call.connectedAt = Date() }
            if !call.isIncoming { callManager.reportOutgoingConnected(uuid: call.id) }
        case .held:
            call.state = .held
            call.isHeld = true
        case .ended:
            finishCall(call, answered: call.connectedAt != nil)
            return
        case .idle:
            activeCall = nil
            return
        }
        activeCall = call
    }

    func sipEngine(_ engine: SipEngine, didReceiveCommandReply text: String) {
        logCommand("البوابة ← \(text)")
    }

    func sipEngine(_ engine: SipEngine, didFailWithError message: String) {
        lastError = message
    }
}
