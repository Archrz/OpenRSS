import SwiftUI
import Translation

extension View {
    @ViewBuilder
    func translating(
        trigger: Int, texts: [String],
        done: @escaping ([String]?) -> Void
    ) -> some View {
        if #available(macOS 15, *) {
            modifier(TranslateModifier(trigger: trigger, texts: texts, done: done))
        } else {
            self
        }
    }
}

@available(macOS 15, *)
private struct TranslateModifier: ViewModifier {
    let trigger: Int
    let texts: [String]
    let done: ([String]?) -> Void
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        content
            .onChange(of: trigger) {
                configuration = .init(
                    source: nil, target: Locale.Language(identifier: "en"))
            }
            .translationTask(configuration) { session in
                let requests = texts.enumerated().map {
                    TranslationSession.Request(
                        sourceText: $1, clientIdentifier: String($0))
                }
                do {
                    let responses = try await session.translations(from: requests)
                    var result = texts
                    for response in responses {
                        if let id = response.clientIdentifier.flatMap(Int.init),
                            result.indices.contains(id)
                        {
                            result[id] = response.targetText
                        }
                    }
                    done(result)
                } catch {
                    done(nil)
                }
                configuration = nil
            }
    }
}
