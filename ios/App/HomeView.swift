import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: BotModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let e = model.error { ErrorBanner(text: e) }
                    if let s = model.status {
                        header(s)
                        positions(s)
                        signals(s)
                        stats(s)
                    } else if model.error == nil {
                        ProgressView().padding(40)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .navigationTitle("Trend Bot")
            .refreshable { await model.refresh() }
        }
    }

    func header(_ s: Status) -> some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Баланс").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.2f $", s.equity)).font(.system(size: 34, weight: .bold, design: .rounded))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(s.mode.uppercased())
                        .font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(s.mode == "live" ? Theme.down : Color.gray.opacity(0.35), in: Capsule())
                    Text(s.updated).font(.caption2).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: s.regime > 0 ? "arrow.up.right.circle.fill" : s.regime < 0 ? "arrow.down.right.circle.fill" : "questionmark.circle")
                    .foregroundStyle(s.regime > 0 ? Theme.up : s.regime < 0 ? Theme.down : .gray)
                Text(s.regime > 0 ? "Рынок бычий — ищу лонги" : s.regime < 0 ? (s.shorts ? "Рынок медвежий — ищу шорты" : "Рынок медвежий — входов нет") : "Режим рынка определяется…")
                    .font(.subheadline)
            }
            Toggle(isOn: Binding(get: { !s.paused }, set: { on in Task { await model.setPaused(!on) } })) {
                Text(s.paused ? "⏸ Пауза — новые сделки не открываю" : "▶️ Бот ищет входы").font(.subheadline)
            }
            HStack {
                pill("Риск", String(format: "%g%%", s.risk))
                pill("Плечо", "\(s.leverage)x")
                pill("Позиций", "до \(s.maxPositions)")
                pill("ИИ", s.ai ? "вкл" : "нет")
            }
        }
    }

    func pill(_ t: String, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.subheadline.bold())
            Text(t).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    func positions(_ s: Status) -> some View {
        Card("Открытые позиции") {
            if s.positions.isEmpty {
                Text("Нет. Бот ждёт сигнала.").foregroundStyle(.secondary)
            }
            ForEach(s.positions) { p in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(coin(p.symbol)).font(.headline)
                        Text(p.dir > 0 ? "LONG" : "SHORT").font(.caption.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background((p.dir > 0 ? Theme.up : Theme.down).opacity(0.25), in: Capsule())
                        Spacer()
                        Text(fmtUSD(p.upnl, sign: true)).font(.headline).foregroundStyle(p.upnl >= 0 ? Theme.up : Theme.down)
                    }
                    Text("Вход \(fmtPrice(p.entry)) · сейчас \(fmtPrice(p.price)) · стоп \(fmtPrice(p.stop))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    func signals(_ s: Status) -> some View {
        Card("До сигнала (пробой канала \(s.breakoutLen) свечей 4H)") {
            if s.signals.isEmpty {
                Text(s.regime == 0 ? "Ждём данных…" : "Нет активных ожиданий").foregroundStyle(.secondary)
            }
            ForEach(s.signals) { g in
                HStack {
                    Text(coin(g.symbol)).font(.subheadline.bold()).frame(width: 52, alignment: .leading)
                    Text("\(g.side == "LONG" ? "лонг выше" : "шорт ниже") \(fmtPrice(g.level))").font(.subheadline)
                    Spacer()
                    Text(String(format: "%+.1f%%", g.dist)).font(.subheadline.monospacedDigit())
                        .foregroundStyle(abs(g.dist) < 2 ? .orange : .secondary)
                }
            }
        }
    }

    func stats(_ s: Status) -> some View {
        Card("Итоги") {
            HStack {
                pill("Сделок", "\(s.tradesCount)")
                pill("В плюс", "\(s.wins)")
                pill("Итог", fmtUSD(s.pnlTotal, sign: true))
            }
        }
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.subheadline)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }
}
