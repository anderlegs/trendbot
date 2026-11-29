import SwiftUI
import WidgetKit

@main
struct TrendBotApp: App {
    @StateObject private var model = BotModel()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum Theme {
    static let accent = Color(red: 0.25, green: 0.62, blue: 1.0)
    static let up = Color(red: 0.15, green: 0.75, blue: 0.6)
    static let down = Color(red: 0.94, green: 0.33, blue: 0.31)
    static let card = Color(white: 0.11)
}

/// Отменённый запрос (обновление экрана, уход со вкладки) — это не ошибка связи.
func isCancel(_ error: Error) -> Bool {
    if error is CancellationError { return true }
    if let u = error as? URLError, u.code == .cancelled { return true }
    return (error as NSError).code == NSURLErrorCancelled
}

@MainActor
final class BotModel: ObservableObject {
    @Published var status: Status? = Store.lastStatus
    @Published var error: String?
    @Published var loading = false
    @Published var events: [BotEvent] = []
    @Published var trades: [Trade] = []

    var configured: Bool { !Store.server.isEmpty && !Store.token.isEmpty }

    func refresh() async {
        guard configured else { error = "Укажи адрес бота и токен в Настройках"; return }
        loading = true
        defer { loading = false }
        do {
            status = try await API.status()
            error = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            if isCancel(error) { return }
            self.error = "Нет связи с ботом: \(error.localizedDescription)"
        }
    }

    func loadFeed() async {
        guard configured else { return }
        do {
            async let e = API.events()
            async let t = API.trades()
            events = Array(try await e.reversed())
            trades = try await t
        } catch {
            if isCancel(error) { return }
            self.error = error.localizedDescription
        }
    }

    func setPaused(_ p: Bool) async {
        do { try await API.pause(p); await refresh() } catch { self.error = error.localizedDescription }
    }

    func command(_ c: String) async -> String {
        do {
            let r = try await API.command(c)
            await refresh()
            return r
        } catch { return "Ошибка: \(error.localizedDescription)" }
    }
}

struct RootView: View {
    @EnvironmentObject var model: BotModel
    var body: some View {
        TabView {
            HomeView().tabItem { Label("Главная", systemImage: "gauge.with.dots.needle.67percent") }
            ChartsView().tabItem { Label("Графики", systemImage: "chart.xyaxis.line") }
            ChatView().tabItem { Label("ИИ", systemImage: "sparkles") }
            FeedView().tabItem { Label("Сделки", systemImage: "list.bullet.rectangle") }
            SettingsView().tabItem { Label("Настройки", systemImage: "slider.horizontal.3") }
        }
        .task {
            await model.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await model.refresh()
            }
        }
    }
}

struct Card<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content
    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.headline).foregroundStyle(.secondary) }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
