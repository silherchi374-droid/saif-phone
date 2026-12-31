import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var password = ""
    @State private var passwordSaved = false

    private var registrationText: String {
        switch appState.registrationState {
        case .unregistered: return "غير مسجل"
        case .registering: return "جارٍ التسجيل…"
        case .registered: return "مسجل ✓"
        case let .failed(message): return "فشل: \(message)"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("البوابة (Infinix)") {
                    TextField("عنوان البوابة (IP)", text: $appState.settings.host)
                        .keyboardType(.numbersAndPunctuation)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("المنفذ", value: $appState.settings.port, formatter: NumberFormatter())
                        .keyboardType(.numberPad)
                    TextField("الامتداد", text: $appState.settings.username)
                        .keyboardType(.numberPad)
                    TextField("الاسم الظاهر", text: $appState.settings.displayName)
                    SecureField("كلمة سر البوابة", text: $password)
                    HStack {
                        Button("حفظ كلمة السر") {
                            appState.savePassword(password)
                            password = ""
                            passwordSaved = true
                        }
                        .disabled(password.isEmpty)
                        Spacer()
                        if passwordSaved {
                            Text("محفوظة ✓").foregroundColor(.secondary)
                        }
                    }
                    HStack {
                        Text(registrationText)
                        Spacer()
                        if appState.isRegistered {
                            Button("إلغاء التسجيل") { appState.unregister() }
                        } else {
                            Button("تسجيل") { appState.register() }
                        }
                    }
                    if let status = appState.discoveryStatus {
                        Text(status).foregroundColor(.green)
                    }
                    if let error = appState.lastError {
                        Text(error).foregroundColor(.red).font(.footnote)
                    }
                }
                Section("المكالمات") {
                    Toggle(
                        "حظر الأرقام المخفية",
                        isOn: $appState.settings.blockHiddenNumbers
                    )
                    Toggle(
                        "إظهار اسم المتصل من جهات الاتصال",
                        isOn: $appState.settings.callerNameLookup
                    )
                    NavigationLink("قائمة الحظر") {
                        BlocklistView()
                    }
                }
                Section("تجربة (بدون بوابة)") {
                    Button("محاكاة مكالمة واردة") {
                        appState.simulateIncomingCall()
                    }
                    Text("تختبر شاشة المكالمة وواجهة CallKit دون الاتصال بالبوابة.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("حدود مهمة") {
                    Text("• المكالمات الواردة ترن فقط والتطبيق مفتوح أو في الخلفية حديثاً. بدون حساب مطوّر مدفوع لا توجد إشعارات push — نفس حد Linphone.")
                    Text("• عنوان البوابة (IP) يتغير أحياناً (CGNAT). إذا توقف التسجيل، حدّث العنوان هنا.")
                    Text("• التطبيق غير موقّع: بعد التثبيت بـ eSign أعد التوقيع كل 7 أيام.")
                }
            }
            .navigationTitle("الإعدادات")
            .onAppear {
                passwordSaved = KeychainHelper.loadPassword() != nil
            }
        }
    }
}
