import SwiftUI

struct KeypadView: View {
    @EnvironmentObject private var appState: AppState
    @State private var number = ""

    private let keys: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["*", "0", "#"]
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if !appState.isRegistered {
                    Text("غير مسجل — سجّل الدخول إلى البوابة من الإعدادات.")
                        .font(.footnote)
                        .foregroundColor(.orange)
                }
                Text(number.isEmpty ? "أدخل الرقم" : number)
                    .font(.largeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: 48)
                ForEach(keys, id: \.self) { row in
                    HStack(spacing: 24) {
                        ForEach(row, id: \.self) { key in
                            Button(key) { number.append(key) }
                                .font(.title)
                                .frame(width: 72, height: 72)
                                .background(Color.gray.opacity(0.15))
                                .clipShape(Circle())
                        }
                    }
                }
                HStack(spacing: 24) {
                    Button(action: { if !number.isEmpty { number.removeLast() } }) {
                        Image(systemName: "delete.left.fill")
                            .font(.title2)
                            .frame(width: 72, height: 72)
                    }
                    Button(action: callTapped) {
                        Image(systemName: "phone.fill")
                            .font(.title)
                            .foregroundColor(.white)
                            .frame(width: 72, height: 72)
                            .background(Color.green)
                            .clipShape(Circle())
                    }
                    .disabled(number.isEmpty || !appState.isRegistered)
                    Color.clear.frame(width: 72, height: 72)
                }
                Spacer()
            }
            .padding()
            .navigationTitle("لوحة المفاتيح")
        }
    }

    private func callTapped() {
        guard !number.isEmpty else { return }
        appState.call(number: number)
        number = ""
    }
}
