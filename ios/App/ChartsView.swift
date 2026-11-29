import SwiftUI

struct ChartsView: View {
    @EnvironmentObject var model: BotModel
    @State private var symbol = "BTCUSDT"
    @State private var image: UIImage?
    @State private var analysis = ""
    @State private var loadingChart = false
    @State private var analyzing = false
    @State private var error: String?
    @State private var levels: Levels?

    var symbols: [String] { model.status?.symbols ?? ["BTCUSDT", "ETHUSDT", "SOLUSDT", "XRPUSDT", "BNBUSDT"] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(symbols, id: \.self) { s in
                                Button(coin(s)) { symbol = s }
                                    .buttonStyle(.bordered)
                                    .tint(s == symbol ? Theme.accent : .gray)
                            }
                        }
                    }
                    if let error { ErrorBanner(text: error) }
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Theme.card)
                        if let image {
                            Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
                        } else if loadingChart {
                            ProgressView()
                        } else {
                            Text("Нет графика").foregroundStyle(.secondary)
                        }
                    }
                    .aspectRatio(1100.0 / 620.0, contentMode: .fit)
                    Text("4H · синяя линия — максимум канала, оранжевая — минимум. Зелёные зоны — поддержка, красные — сопротивление.")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    if let lv = levels {
                        Card("Уровни \(coin(symbol)) · цена \(fmtPrice(lv.price))") {
                            ForEach(Array(lv.resistances.reversed()), id: \.mid) { z in zoneRow(z, res: true, price: lv.price) }
                            HStack { Text("— цена сейчас —").font(.caption.bold()).foregroundStyle(.yellow); Spacer(); Text(fmtPrice(lv.price)).font(.caption.bold()).foregroundStyle(.yellow) }
                            ForEach(lv.supports, id: \.mid) { z in zoneRow(z, res: false, price: lv.price) }
                        }
                    }
                    Button {
                        Task { await analyze() }
                    } label: {
                        Label(analyzing ? "ИИ думает…" : "Тех. анализ ИИ", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(analyzing)
                    if !analysis.isEmpty {
                        Card("Разбор \(coin(symbol))") {
                            Text(analysis).font(.callout).textSelection(.enabled)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Графики")
            .refreshable { await load() }
            .task(id: symbol) { analysis = ""; await load() }
        }
    }

    func zoneRow(_ z: Zone, res: Bool, price: Double) -> some View {
        HStack {
            RoundedRectangle(cornerRadius: 2).fill(res ? Theme.down : Theme.up).frame(width: 4, height: 18)
            Text(res ? "Сопротивление" : "Поддержка").font(.caption).foregroundStyle(res ? Theme.down : Theme.up)
            Text("\(fmtPrice(z.lo))–\(fmtPrice(z.hi))").font(.caption.monospacedDigit())
            Spacer()
            Text(String(format: "%+.1f%%", (z.mid / price - 1) * 100)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Text("×\(z.touches)").font(.caption2).foregroundStyle(.secondary)
        }
    }

    func load() async {
        levels = try? await API.levels(symbol)
        loadingChart = true
        defer { loadingChart = false }
        do {
            image = UIImage(data: try await API.chart(symbol))
            error = nil
        } catch {
            if isCancel(error) { return }
            self.error = error.localizedDescription
        }
    }

    func analyze() async {
        analyzing = true
        defer { analyzing = false }
        do { analysis = try await API.analyze(symbol) } catch { analysis = "Ошибка: \(error.localizedDescription)" }
    }
}
