import AuthenticationServices
import SwiftUI

/// Three short pages, then Health access + account creation in one tap.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var page = 0
    @State private var working = false

    private let pages: [(mood: WolfMood, outfit: Equipped, title: String, text: String)] = [
        (.walking, .none, "Это твой волк", "Он живёт твоими шагами: гуляет, когда гуляешь ты, и бежит, когда ты в ударе."),
        (.running, Equipped(head: "head_cap"), "Шаги — это монеты", "Каждая тысяча шагов — монета. Наряжай волка: кепки, шапки, шлем викинга и даже корона."),
        (.sad, .none, "Не бросай его", "Мало шагов — волку грустно. Держи серию, собирай подарки и обгоняй друзей в стае."),
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: 18) {
                        Spacer(minLength: 10)
                        ZStack(alignment: .bottom) {
                            Circle().fill(Color(hex: 0xDDEFFF)).frame(width: 280, height: 280)
                            WolfView(mood: pages[i].mood, outfit: pages[i].outfit)
                                .frame(height: 260)
                        }
                        Text(pages[i].title).font(.rounded(30, .heavy)).foregroundStyle(Palette.ink)
                        Text(pages[i].text)
                            .font(.rounded(17, .medium))
                            .foregroundStyle(Palette.inkSoft)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule().fill(i == page ? Palette.accent : Palette.ink.opacity(0.15))
                        .frame(width: i == page ? 22 : 8, height: 8)
                }
            }
            .animation(.snappy, value: page)
            .padding(.bottom, 20)

            VStack(spacing: 10) {
                if page < pages.count - 1 {
                    Button("Дальше") { withAnimation { page += 1 } }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    if model.appleSignInEnabled {
                        SignInWithAppleButton(.continue) { req in
                            req.requestedScopes = []
                        } onCompletion: { result in
                            guard case .success(let auth) = result,
                                  let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                                  let data = cred.identityToken, let token = String(data: data, encoding: .utf8) else { return }
                            Task { working = true; _ = await model.completeOnboarding(appleIdentityToken: token); working = false }
                        }
                        .signInWithAppleButtonStyle(.black)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .opacity(working ? 0.4 : 1)
                        .overlay { if working { ProgressView() } }
                        .disabled(working)
                    } else {
                        Button {
                            Task { working = true; _ = await model.completeOnboarding(); working = false }
                        } label: {
                            if working { ProgressView().tint(.white) } else { Text("Подключить Здоровье и начать") }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(working)
                    }
                    Text("Читаем только шаги. Скрыться из мирового рейтинга можно в Профиле.")
                        .font(.rounded(12, .medium))
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .pageBackground()
    }
}
