import SwiftUI
import PhotosUI
import UIKit

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let mine: Bool
    let text: String
    var image: UIImage? = nil
}

struct ChatView: View {
    @State private var messages: [ChatMessage] = [
        ChatMessage(mine: false, text: "Привет! Я ИИ твоего бота. Спрашивай что угодно: почему бот вошёл, что будет при другом риске, какая стратегия лучше. Пришли скриншот графика — сделаю тех. анализ.")
    ]
    @State private var input = ""
    @State private var sending = false
    @State private var photo: PhotosPickerItem?
    @State private var pending: UIImage?
    @FocusState private var focused: Bool

    let quick = ["Почему сейчас нет сделок?", "Объясни текущие позиции", "Какой риск мне выбрать?", "Какая стратегия лучше?"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(messages) { m in bubble(m).id(m.id) }
                            if sending {
                                HStack { ProgressView(); Text("ИИ думает…").foregroundStyle(.secondary); Spacer() }
                                    .padding(.horizontal).id("typing")
                            }
                        }
                        .padding(.vertical)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: messages) { _, _ in
                        withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                    }
                }
                if messages.count <= 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(quick, id: \.self) { q in
                                Button(q) { input = q; send() }.buttonStyle(.bordered).font(.caption)
                            }
                        }.padding(.horizontal)
                    }.padding(.bottom, 6)
                }
                if let pending {
                    HStack {
                        Image(uiImage: pending).resizable().scaledToFill().frame(width: 54, height: 54).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text("Скриншот прикреплён").font(.caption)
                        Spacer()
                        Button { self.pending = nil } label: { Image(systemName: "xmark.circle.fill") }
                    }.padding(.horizontal)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Image(systemName: "photo.on.rectangle").font(.title3)
                    }
                    TextField("Спроси про рынок или бота…", text: $input, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($focused)
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                    }
                    .disabled(sending || (input.trimmingCharacters(in: .whitespaces).isEmpty && pending == nil))
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .navigationTitle("ИИ-помощник")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button {
                    Task { try? await API.resetChat() }
                    messages = [messages[0]]
                } label: { Image(systemName: "trash") }
            }
            .onChange(of: photo) { _, item in
                Task {
                    if let item, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        pending = img
                    }
                    photo = nil
                }
            }
        }
    }

    func bubble(_ m: ChatMessage) -> some View {
        HStack {
            if m.mine { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 6) {
                if let img = m.image {
                    Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 180).clipShape(RoundedRectangle(cornerRadius: 10))
                }
                if !m.text.isEmpty { Text(m.text).textSelection(.enabled) }
            }
            .padding(12)
            .background(m.mine ? Theme.accent.opacity(0.35) : Theme.card, in: RoundedRectangle(cornerRadius: 16))
            if !m.mine { Spacer(minLength: 40) }
        }
        .padding(.horizontal)
    }

    func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let img = pending
        guard !text.isEmpty || img != nil else { return }
        messages.append(ChatMessage(mine: true, text: text, image: img))
        input = ""; pending = nil; focused = false
        sending = true
        Task {
            let jpeg = img.flatMap { resized($0).jpegData(compressionQuality: 0.8) }
            let reply: String
            do { reply = try await API.chat(text, image: jpeg) } catch { reply = "Ошибка: \(error.localizedDescription)" }
            messages.append(ChatMessage(mine: false, text: reply))
            sending = false
        }
    }

    func resized(_ img: UIImage) -> UIImage {
        let maxSide: CGFloat = 1600
        let s = max(img.size.width, img.size.height)
        guard s > maxSide else { return img }
        let k = maxSide / s
        let size = CGSize(width: img.size.width * k, height: img.size.height * k)
        return UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
    }
}
