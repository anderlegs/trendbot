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
    @State private var riskText = ""
    @State private var levText = ""
    @State private var maxPosText = ""
    @State private var mode = "paper"
    @State private var apiKey = ""
    @State private var apiSecret = ""
    @State private var bybitMsg = ""
    @State private var bybitOK = true
    @State private var confirmLive = false
    @FocusState private var focus: Bool
    @State private var shorts = true
    @State private var coins = ""
    @State private var result = ""
    @State private var busy = false
    @State private var lab: [LabRow] = []
    @State private var labRunning = false
    @State private var bt: BacktestResult?
    @State private var strategy = ""
    @State private var strategies: [StrategyInfo] = []
    @State private var stratMsg = ""
    @State private var demoText = "100"
    @State private var demoMsg = ""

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
                    Section {
                        Picker("Режим", selection: $mode) {
                            Text("Paper").tag("paper"); Text("Demo").tag("demo"); Text("Live").tag("live")
                        }
                        .pickerStyle(.segmented)
                        if mode != "paper" {
                            TextField(s.hasKeys == true ? "API Key (сохранён, можно не вводить)" : "API Key", text: $apiKey)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                            SecureField(s.hasKeys == true ? "API Secret (сохранён)" : "API Secret", text: $apiSecret)
                        }
                        Button(busy ? "Подключаю…" : "Подключить") {
                            if mode == "live" { confirmLive = true } else { Task { await connect() } }
                        }.disabled(busy)
                        if !bybitMsg.isEmpty { Text(bybitMsg).font(.caption).foregroundStyle(bybitOK ? Theme.up : Theme.down) }
                        HStack {
                            Text("Сейчас:")
                            Text(s.mode.uppercased()).bold().foregroundStyle(s.mode == "live" ? Theme.down : (s.mode == "demo" ? .orange : .secondary))
                        }.font(.caption)
                    } header: { Text("Bybit") } footer: {
                        Text("Ключ создай на bybit.com → профиль → API → «Создать новый ключ» → «Системный». Права: только «Контракты — Ордера и Позиции». Вывод средств НЕ включай. Demo — ключ из демо-торговли (bybit.com → Демо-трейдинг).")
                    }
                    .alert("Включить реальную торговлю?", isPresented: $confirmLive) {
                        Button("Отмена", role: .cancel) {}
                        Button("Да, торговать реальными деньгами", role: .destructive) { Task { await connect() } }
                    } message: {
                        Text("Бот будет сам открывать сделки на твоём счёте Bybit. Возможны убытки. Риск на сделку: \(String(format: "%g", s.risk))%.")
                    }

                    Section {
                        numRow("Риск на сделку, %", $riskText, "2")
                        if let r = parseNum(riskText), r > 3 {
                            Text("⚠️ Выше 3% просадки на истории доходили до 55–75%").font(.caption).foregroundStyle(.orange)
                        }
                        numRow("Плечо на бирже, x", $levText, "10")
                        numRow("Позиций одновременно", $maxPosText, "3")
                        Toggle("Торговать шорты", isOn: $shorts)
                        TextField("Монеты через запятую", text: $coins).textInputAutocapitalization(.characters)
                        Button(busy ? "Применяю…" : "Применить") { focus = false; Task { await apply(s) } }.disabled(busy)
                        if !result.isEmpty { Text(result).font(.caption) }
                    } header: { Text("Риск и плечо") } footer: {
                        Text("Объём сделки бот считает от риска: при срабатывании стопа потеря ≈ риск % баланса. Плечо на бирже — запас маржи.")
                    }
                    .onAppear { load(s) }

                    Section {
                        if strategies.isEmpty {
                            Button("Загрузить стратегии") { Task { await loadStrategies() } }
                        }
                        ForEach(strategies) { st in
                            Button {
                                Task {
                                    do {
                                        try await API.setStrategy(st.key)
                                        stratMsg = "✅ Включена «\(st.name)»"
                                        await loadStrategies(); await model.refresh()
                                    } catch { stratMsg = error.localizedDescription }
                                }
                            } label: {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(st.name).font(.subheadline.bold()).foregroundStyle(.primary)
                                        Text(st.desc).font(.caption).foregroundStyle(.secondary)
                                        Text("Бэктест " + st.stats).font(.caption2)
                                            .foregroundStyle(st.stats.contains("−") ? Theme.down : Theme.up)
                                    }
                                    Spacer()
                                    if st.active { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                                }
                            }
                        }
                        if !stratMsg.isEmpty { Text(stratMsg).font(.caption) }
                    } header: { Text("Стратегия") } footer: {
                        Text("Нажми на стратегию, чтобы включить. Открытые позиции бот доведёт по их правилам, новые входы — по выбранной. Цифры — бэктест на истории 5 монет, не гарантия.")
                    }
                    .task { await loadStrategies() }

                    if s.strategy == nil || s.strategy == "trend" {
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
                        } header: { Text("Канал для «Тренд»") } footer: {
                            Text("Длина канала входа / выхода в свечах 4H для стратегии «Тренд».")
                        }
                    }

                    if s.mode == "demo" {
                        Section {
                            numRow("Баланс демо-счёта, $", $demoText, "100")
                            Button("Выставить баланс") {
                                focus = false
                                Task {
                                    do {
                                        let eq = try await API.setDemoBalance(parseNum(demoText) ?? 100)
                                        demoMsg = String(format: "✅ Баланс: %.2f $", eq)
                                        await model.refresh()
                                    } catch { demoMsg = error.localizedDescription }
                                }
                            }
                            if !demoMsg.isEmpty { Text(demoMsg).font(.caption) }
                        } header: { Text("Демо-счёт") } footer: {
                            Text("Виртуальные деньги Bybit. Можно начать заново с любой суммой (если нет открытых позиций).")
                        }
                    }

                    Section("Лаборатория стратегий") {
                        Button(labRunning ? "Считаю (1–3 мин)…" : "Сравнить все стратегии на истории") {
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
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Готово") { focus = false } } }
        }
    }

    func loadStrategies() async {
        if let l = try? await API.strategies() { strategies = l }
    }

    func numRow(_ title: String, _ text: Binding<String>, _ ph: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(ph, text: text)
                .keyboardType(.decimalPad).focused($focus)
                .multilineTextAlignment(.trailing).frame(width: 90)
                .padding(6).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    func connect() async {
        busy = true
        defer { busy = false }
        do {
            bybitMsg = try await API.connect(mode: mode, key: apiKey, secret: apiSecret)
            bybitOK = true
            apiKey = ""; apiSecret = ""
            await model.refresh()
        } catch {
            bybitMsg = error.localizedDescription; bybitOK = false
        }
    }

    func load(_ s: Status) {
        riskText = String(format: "%g", s.risk); levText = "\(s.leverage)"; maxPosText = "\(s.maxPositions)"
        shorts = s.shorts; mode = s.mode
        coins = s.symbols.map(coin).joined(separator: ",")
    }

    func apply(_ s: Status) async {
        busy = true
        var out: [String] = []
        if let risk = parseNum(riskText), risk != s.risk { out.append(await model.command("/risk \(risk)")) }
        if let lev = parseNum(levText).map({ Int($0) }), lev != s.leverage { out.append(await model.command("/lev \(lev)")) }
        if let mp = parseNum(maxPosText).map({ Int($0) }), mp != s.maxPositions { out.append(await model.command("/maxpos \(mp)")) }
        if shorts != s.shorts { out.append(await model.command("/shorts \(shorts ? "on" : "off")")) }
        let newCoins = coins.uppercased().replacingOccurrences(of: " ", with: "")
        if newCoins != s.symbols.map(coin).joined(separator: ",") { out.append(await model.command("/coins \(newCoins)")) }
        result = out.isEmpty ? "Ничего не изменилось" : out.joined(separator: "\n")
        busy = false
    }
}
