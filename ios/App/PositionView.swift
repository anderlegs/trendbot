import SwiftUI

struct PositionView: View {
    let symbol: String
    @EnvironmentObject var model: BotModel
    @State private var pos: Position?
    @State private var levels: Levels?
    @State private var chart: UIImage?
    @State private var tpText = ""
    @State private var slText = ""
    @State private var msg = ""
    @State private var msgOK = true
    @State private var busy = false
    @State private var advice = ""
    @State private var thinking = false
    @State private var confirmClose: Double?
    @FocusState private var focus: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let p = pos {
                    header(p)
                    chartCard
                    info(p)
                    tpslCard(p)
                    closeCard(p)
                    aiCard
                } else if !msg.isEmpty {
                    ErrorBanner(text: msg)
                } else {
                    ProgressView().padding(40)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 30)
        }
        .navigationTitle(coin(symbol))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Готово") { focus = false } }
        }
        .confirmationDialog(confirmClose == 1 ? "Закрыть всю позицию по рынку?" : "Закрыть \(Int((confirmClose ?? 0) * 100))% по рынку?",
                            isPresented: Binding(get: { confirmClose != nil }, set: { if !$0 { confirmClose = nil } }),
                            titleVisibility: .visible) {
            Button("Закрыть", role: .destructive) {
                let f = confirmClose ?? 1
                Task { await run(ok: "Закрыто \(Int(f * 100))%") { try await API.close(symbol, fraction: f) } }
            }
        }
    }

    // MARK: - Блоки

    func header(_ p: Position) -> some View {
        Card {
            HStack {
                Text(p.dir > 0 ? "LONG" : "SHORT").font(.title3.bold())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background((p.dir > 0 ? Theme.up : Theme.down).opacity(0.25), in: Capsule())
                    .foregroundStyle(p.dir > 0 ? Theme.up : Theme.down)
                Text(String(format: "%gx", p.leverage)).font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text(p.bot ? (p.manual ? "открыл бот · ведёшь ты" : "ведёт бот") : "открыта вручную")
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack(alignment: .lastTextBaseline) {
                Text(fmtUSD(p.upnl, sign: true)).font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(pnlColor(p.upnl))
                Text(String(format: "ROE %+.1f%%", p.roe)).font(.headline).foregroundStyle(pnlColor(p.roe))
                Spacer()
            }
            Text(String(format: "Цена ушла на %+.2f%% от входа", p.move)).font(.caption).foregroundStyle(pnlColor(p.move))
            if p.bot && p.manual {
                Button("🤖 Вернуть позицию боту (он будет двигать стоп)") {
                    Task { await run(ok: "Бот снова ведёт позицию") { try await API.giveToBot(symbol) } }
                }.font(.caption)
            }
        }
    }

    var chartCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(Theme.card)
                if let chart { Image(uiImage: chart).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14)) }
                else { ProgressView() }
            }
            .aspectRatio(1100.0 / 620.0, contentMode: .fit)
            HStack(spacing: 12) {
                legend(.yellow, "вход"); legend(Theme.down, "SL / сопротивление"); legend(Theme.up, "TP / поддержка")
            }
        }
    }

    func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(t).font(.caption2).foregroundStyle(.secondary) }
    }

    func info(_ p: Position) -> some View {
        Card {
            grid([("Вход", fmtPrice(p.entry), .primary), ("Сейчас", fmtPrice(p.price), pnlColor(p.upnl)),
                  ("Объём", String(format: "%g", p.qty), .primary), ("Сумма", String(format: "%.2f $", p.qty * p.price), .primary),
                  ("Stop Loss", p.stop > 0 ? fmtPrice(p.stop) : "НЕТ", p.stop > 0 ? Theme.down : .orange),
                  ("Take Profit", p.tp > 0 ? fmtPrice(p.tp) : "нет", p.tp > 0 ? Theme.up : .secondary),
                  ("Ликвидация", p.liq > 0 ? fmtPrice(p.liq) : "—", Color.purple),
                  ("Открыта", p.opened.isEmpty ? "—" : String(p.opened.suffix(11)), .secondary)])
            if p.stop == 0 {
                Text("⚠️ Нет стоп-лосса — при резком движении можно потерять всю маржу.").font(.caption).foregroundStyle(.orange)
            }
        }
    }

    func grid(_ items: [(String, String, Color)]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
            ForEach(items, id: \.0) { t, v, c in
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).font(.caption2).foregroundStyle(.secondary)
                    Text(v).font(.subheadline.bold().monospacedDigit()).foregroundStyle(c)
                }
            }
        }
    }

    func tpslCard(_ p: Position) -> some View {
        let tpZones = p.dir > 0 ? (levels?.resistances ?? []) : (levels?.supports ?? [])
        let slZones = p.dir > 0 ? (levels?.supports ?? []) : (levels?.resistances ?? [])
        return Card("Take Profit / Stop Loss") {
            HStack {
                Text("TP").font(.headline).foregroundStyle(Theme.up).frame(width: 30)
                TextField(p.tp > 0 ? fmtPrice(p.tp) : "цена тейка", text: $tpText)
                    .keyboardType(.decimalPad).focused($focus)
                    .padding(10).background(Theme.up.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            chips(tpZones.map { $0.mid }, color: Theme.up) { tpText = fmtPrice($0) }
            HStack {
                Text("SL").font(.headline).foregroundStyle(Theme.down).frame(width: 30)
                TextField(p.stop > 0 ? fmtPrice(p.stop) : "цена стопа", text: $slText)
                    .keyboardType(.decimalPad).focused($focus)
                    .padding(10).background(Theme.down.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            chips(slZones.map { p.dir > 0 ? $0.lo : $0.hi } + [p.entry], color: Theme.down, labels: slZones.map { _ in "" } + ["безубыток"]) {
                slText = fmtPrice($0)
            }
            Text("Подсказки — зоны поддержки/сопротивления с графика. Стоп ставь за зону, тейк — перед зоной.")
                .font(.caption2).foregroundStyle(.secondary)
            Button {
                focus = false
                let tp = parseNum(tpText), sl = parseNum(slText)
                guard tp != nil || sl != nil else { show("Впиши цену тейка или стопа", ok: false); return }
                Task { await run(ok: "TP/SL выставлены на бирже") { try await API.setTPSL(symbol, tp: tp, sl: sl) } }
            } label: {
                Label("Выставить TP/SL", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).disabled(busy)
            HStack {
                if p.tp > 0 {
                    Button("Снять TP") { Task { await run(ok: "Тейк снят") { try await API.setTPSL(symbol, tp: 0, sl: nil) } } }
                        .buttonStyle(.bordered).tint(.gray)
                }
                if p.stop > 0 {
                    Button("Снять SL") { Task { await run(ok: "Стоп снят") { try await API.setTPSL(symbol, tp: nil, sl: 0) } } }
                        .buttonStyle(.bordered).tint(.gray)
                }
            }
            if !msg.isEmpty {
                Text(msg).font(.caption).foregroundStyle(msgOK ? Theme.up : Theme.down)
            }
        }
    }

    func chips(_ values: [Double], color: Color, labels: [String] = [], pick: @escaping (Double) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    Button((i < labels.count && !labels[i].isEmpty ? labels[i] + " " : "") + fmtPrice(v)) { pick(v) }
                        .font(.caption.monospacedDigit())
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(color.opacity(0.18), in: Capsule())
                        .foregroundStyle(color)
                }
            }
        }
    }

    func closeCard(_ p: Position) -> some View {
        Card("Закрыть позицию") {
            HStack {
                ForEach([0.25, 0.5, 1.0], id: \.self) { f in
                    Button(f == 1 ? "Всё" : "\(Int(f * 100))%") { confirmClose = f }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(.bordered)
                        .tint(f == 1 ? Theme.down : .orange)
                }
            }
            Text(String(format: "Сейчас закрытие даст ≈ %@", fmtUSD(p.upnl, sign: true))).font(.caption).foregroundStyle(pnlColor(p.upnl))
        }
    }

    var aiCard: some View {
        Card("Совет ИИ по сделке") {
            Button {
                Task {
                    thinking = true
                    do { advice = try await API.advice(symbol) } catch { advice = "Ошибка: \(error.localizedDescription)" }
                    thinking = false
                }
            } label: {
                Label(thinking ? "ИИ анализирует…" : "Что делать с позицией?", systemImage: "sparkles").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.purple).disabled(thinking)
            if !advice.isEmpty { Text(advice).font(.callout).textSelection(.enabled) }
        }
    }

    // MARK: - Логика

    func load() async {
        do {
            let all = try await API.positions()
            pos = all.first { $0.symbol == symbol }
            if pos == nil { show("Позиция закрыта", ok: true) }
            async let lv = API.levels(symbol)
            async let ch = API.chart(symbol)
            levels = try? await lv
            if let d = try? await ch { chart = UIImage(data: d) }
        } catch {
            show(error.localizedDescription, ok: false)
        }
    }

    func show(_ t: String, ok: Bool) { msg = t; msgOK = ok }

    func run(ok: String, _ action: () async throws -> Void) async {
        busy = true
        defer { busy = false }
        do {
            try await action()
            show("✅ " + ok, ok: true)
            tpText = ""; slText = ""
            await load()
            await model.refresh()
        } catch {
            show(error.localizedDescription, ok: false)
        }
    }
}
