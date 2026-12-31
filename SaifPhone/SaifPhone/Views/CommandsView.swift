import SwiftUI

/// Gateway remote commands (SIP MESSAGE). Every command needs an active
/// registration; replies from the gateway appear in the log below.
struct CommandsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var smsNumber = ""
    @State private var smsText = ""
    @State private var ussdCode = SipCommand.defaultUssdCode
    @State private var notice: String?
    @State private var showRestartConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                if !appState.isRegistered {
                    Section {
                        Text("سجّل الدخول إلى البوابة من الإعدادات لاستعمال الأوامر.")
                            .foregroundColor(.orange)
                    }
                }
                Section("إرسال رسالة نصية (عبر الشريحة)") {
                    TextField("الرقم", text: $smsNumber)
                        .keyboardType(.phonePad)
                    TextField("نص الرسالة", text: $smsText, axis: .vertical)
                    Button("إرسال") {
                        if appState.sendSms(number: smsNumber, text: smsText) {
                            notice = "أُرسل الأمر إلى البوابة — انتظر الرد في السجل."
                            smsText = ""
                        } else {
                            notice = "أدخل الرقم ونص الرسالة."
                        }
                    }
                    .disabled(!appState.isRegistered)
                }
                Section("فحص الرصيد (USSD)") {
                    TextField("*124#", text: $ussdCode)
                        .keyboardType(.numbersAndPunctuation)
                    Button("تشغيل الكود") {
                        if appState.runUssd(code: ussdCode) {
                            notice = "أُرسل الكود إلى البوابة — انتظر الرد في السجل."
                        } else {
                            notice = "الكود غير صالح. الصيغة: *124#"
                        }
                    }
                    .disabled(!appState.isRegistered)
                }
                Section("التحكم في البوابة") {
                    Button("إعادة تشغيل البوابة") {
                        showRestartConfirm = true
                    }
                    .disabled(!appState.isRegistered)
                    HStack {
                        Button("رنّ على الـ Infinix") {
                            appState.findPhone(stop: false)
                        }
                        .disabled(!appState.isRegistered)
                        Spacer()
                        Button("إيقاف الرنين") {
                            appState.findPhone(stop: true)
                        }
                        .disabled(!appState.isRegistered)
                    }
                }
                if let notice = notice {
                    Section {
                        Text(notice).foregroundColor(.secondary)
                    }
                }
                Section("الردود") {
                    if appState.commandLog.isEmpty {
                        Text("لا توجد ردود بعد.").foregroundColor(.secondary)
                    } else {
                        ForEach(appState.commandLog, id: \.self) { entry in
                            Text(entry).font(.footnote)
                        }
                    }
                }
            }
            .navigationTitle("الأوامر")
            .alert("إعادة تشغيل البوابة؟", isPresented: $showRestartConfirm) {
                Button("إلغاء", role: .cancel) {}
                Button("إعادة التشغيل", role: .destructive) {
                    appState.restartGateway()
                }
            } message: {
                Text("ستتوقف البوابة لحظات ثم تعود. إذا كانت هناك مكالمة جارية، ستتأجل إعادة التشغيل.")
            }
        }
    }
}
