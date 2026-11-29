import SwiftUI

struct Preset: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let entry: Int
    let exit: Int
    let atr: Double
}

let presets = [
    Preset(name: "Текущая 55/40", entry: 55, exit: 40, atr: 3.0),
    Preset(name: "Средняя 30/20", entry: 30, exit: 20, atr: 2.5),
    Preset(name: "Быстрая 20/10", entry: 20, exit: 10, atr: 2.0),
    Preset(name: "Медленная 100/40", entry: 100, exit: 40, atr: 3.0),
]

struct SettingsView: View {
    @EnvironmentObject var model: BotModel
    @State private var server = Store.server
    @State private var token = Store.token
    @State private var connMsg = ""
    @State private var risk = 2.0
    @State private var lev = 10
    @State private var maxPos = 3
    @State private var shorts = true
    @State private var coins = ""
    @State private var result = ""
    @State private var busy = false
    @State private var lab: [LabRow] = []
    @State private var labRunning = false
    @State private var bt: BacktestResult?
    @State private var strategy = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("100.x.x.x:8787", text: $server)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Токен (APP_TOKEN)", text: $token)
                    Button("Сохранить и проверить") {
                        Store.server = server; Store.token = token
                        Task {
                            await model.refresh()
                            connMsg = model.error ?? "✅ Связь есть"
                        }
                    }
                    if !connMsg.isEmpty { Text(connMsg).font(.caption) }
                } header: { Text("Подключение") } footer: {
                    Text("Адрес — IP компьютера в Tailscale (порт 8787). На iPhone должен быть включён Tailscale. Токен — строка APP_TOKEN в settings.env бота.")
                }

                if let s = model.status {
                    Section("Риск и плечо") {
                        Stepper(value: $risk, in: 0.5...10, step: 0.5) {
                            HStack { Text("Риск на сделку"); Spacer(); Text(String(format: "%g%%", risk)).bold() }
                        }
                        if risk > 3 { Text("⚠️ Выше 3% просадки на истории доходили до 55–75%").font(.caption).foregroundStyle(.orange) }
                        Stepper(value: $lev, in: 1...50) {
                            HStack { Text("Плечо на бирже"); Spacer(); Text("\(lev)x").bold() }
                        }
                        Stepper(value: $maxPos, in: 1...8) {
                            HStack { Text("Позиций одновременно"); Spacer(); Text("\(maxPos)").bold() }
                        }
                        Toggle("Торговать шорты", isOn: $shorts)
                        TextField("Монеты через запятую", text: $coins).textInputAutocapitalization(.characters)
                        Button(busy ? "Применяю…" : "Применить") { Task { await apply(s) } }.disabled(busy)
                        if !result.isEmpty { Text(result).font(.caption) }
                    }
                    .onAppear { load(s) }

                    Section {
                        ForEach(presets) { p in
                            Button {
                                Task { result = await model.command("/channel \(p.entry) \(p.exit) \(p.atr)") }
                            } label: {
                                HStack {
                                    Text(p.name)
                                    Spacer()
                                    if s.breakoutLen == p.entry && s.exitLen == p.exit { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } header: { Text("Стратегия") } footer: {
                        Text("Канал входа / выхода в свечах 4H. Быстрее — больше сделок, но на истории хуже. Перед сменой сравни в Лаборатории.")
                    }

                    Section("Лаборатория стратегий") {
                        Button(labRunning ? "Считаю (1–3 мин)…" : "Сравнить 5 вариантов на истории") {
                            Task {
                                labRunning = true
                                lab = (try? await API.lab()) ?? []
                                labRunning = false
                            }
                        }.disabled(labRunning)
                        ForEach(lab) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).font(.subheadline.bold())
                                Text(String(format: "%+.0f%%/год · просадка %.0f%% · ~%.0f сделок/год · прибыльных %ld%%",
                                            r.cagr, r.mdd, r.perYear, r.trades > 0 ? r.wins * 100 / r.trades : 0))
                                    .font(.caption).foregroundStyle(r.cagr > 0 ? Theme.up : Theme.down)
                            }
                        }
                        Button("Бэктест текущих настроек") {
                            Task { labRunning = true; bt = try? await API.backtest(); labRunning = false }
                        }.disabled(labRunning)
                        if let bt {
                            Text(String(format: "%+.0f%% в год · просадка %.0f%% · %ld сделок (~%.0f/год) · 100 → %.0f $",
                                        bt.cagr, bt.mdd, bt.trades, bt.perYear, bt.final)).font(.caption)
                            ForEach(bt.yearly.keys.sorted(), id: \.self) { y in
                                Text("\(y): " + fmtUSD(bt.yearly[y] ?? 0, sign: true)).font(.caption2)
                            }
                        }
                    }

                    Section("Как торгует бот") {
                        if strategy.isEmpty {
                            Button("Показать объяснение") {
                                Task { strategy = (try? await API.request("/api/strategy")).flatMap {
                                    (try? JSONSerialization.jsonObject(with: $0) as? [String: String])?["text"] } ?? "" }
                            }
                        } else {
                            Text(strategy).font(.caption)
                        }
                    }
                    Section {
                        Text("Режим: \(s.mode.uppercased()). Сменить режим (paper / demo / live) и ключи Bybit можно в файле .env на ПК.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Настройки")
        }
    }

    func load(_ s: Status) {
        risk = s.risk; lev = s.leverage; maxPos = s.maxPositions; shorts = s.shorts
        coins = s.symbols.map(coin).joined(separator: ",")
    }

    func apply(_ s: Status) async {
        busy = true
        var out: [String] = []
        if risk != s.risk { out.append(await model.command("/risk \(risk)")) }
        if lev != s.leverage { out.append(await model.command("/lev \(lev)")) }
        if maxPos != s.maxPositions { out.append(await model.command("/maxpos \(maxPos)")) }
        if shorts != s.shorts { out.append(await model.command("/shorts \(shorts ? "on" : "off")")) }
        let newCoins = coins.uppercased().replacingOccurrences(of: " ", with: "")
        if newCoins != s.symbols.map(coin).joined(separator: ",") { out.append(await model.command("/coins \(newCoins)")) }
        result = out.isEmpty ? "Ничего не изменилось" : out.joined(separator: "\n")
        busy = false
    }
}
