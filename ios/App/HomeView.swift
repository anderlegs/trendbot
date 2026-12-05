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
            .navigationDestination(for: String.self) { sym in PositionView(symbol: sym) }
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
            if let name = s.strategyName {
                HStack(spacing: 8) {
                    Image(systemName: "brain.head.profile").foregroundStyle(Theme.accent)
                    Text("Стратегия: \(name)").font(.subheadline)
                }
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

    func pill(_ t: String, _ v: String, color: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.subheadline.bold()).foregroundStyle(color)
            Text(t).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    func positions(_ s: Status) -> some View {
        let total = s.positions.reduce(0) { $0 + $1.upnl }
        return Card {
            HStack {
                Text("Открытые позиции").font(.headline).foregroundStyle(.secondary)
                Spacer()
                if !s.positions.isEmpty {
                    Text(fmtUSD(total, sign: true)).font(.headline).foregroundStyle(pnlColor(total))
                }
            }
            if s.positions.isEmpty {
                Text("Нет. Бот ищет точку входа.").foregroundStyle(.secondary)
            }
            ForEach(s.positions) { p in
                NavigationLink(value: p.symbol) { PositionRow(p: p) }
                    .buttonStyle(.plain)
            }
        }
    }

    func signals(_ s: Status) -> some View {
        Card(["trend", "fast", "swing", nil].contains(s.strategy) ? "До сигнала (пробой канала 4H)" : "Цены и канал 4H (для справки)") {
            if s.signals.isEmpty {
                Text(s.regime == 0 ? "Ждём данных…" : "Нет активных ожиданий").foregroundStyle(.secondary)
            }
            ForEach(s.signals) { g in
                HStack {
                    Text(coin(g.symbol)).font(.subheadline.bold()).frame(width: 52, alignment: .leading)
                    Text("\(g.side == "LONG" ? "лонг выше" : "шорт ниже") \(fmtPrice(g.level))").font(.subheadline)
                        .foregroundStyle(g.side == "LONG" ? Theme.up : Theme.down)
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
                pill("Итог", fmtUSD(s.pnlTotal, sign: true), color: pnlColor(s.pnlTotal))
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

func pnlColor(_ v: Double) -> Color { v > 0 ? Theme.up : (v < 0 ? Theme.down : .secondary) }

struct PositionRow: View {
    let p: Position
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 3).fill(p.dir > 0 ? Theme.up : Theme.down).frame(width: 5)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(coin(p.symbol)).font(.headline)
                    Text(p.dir > 0 ? "LONG" : "SHORT").font(.caption.bold())
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background((p.dir > 0 ? Theme.up : Theme.down).opacity(0.25), in: Capsule())
                        .foregroundStyle(p.dir > 0 ? Theme.up : Theme.down)
                    Text(String(format: "%gx", p.leverage)).font(.caption).foregroundStyle(.secondary)
                    if !p.bot { Text("вручную").font(.caption2).foregroundStyle(.orange) }
                    else if p.manual { Text("ведёшь ты").font(.caption2).foregroundStyle(.orange) }
                }
                Text("Вход \(fmtPrice(p.entry)) → \(fmtPrice(p.price))").font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text("SL " + (p.stop > 0 ? fmtPrice(p.stop) : "—")).font(.caption2).foregroundStyle(p.stop > 0 ? Theme.down : .orange)
                    Text("TP " + (p.tp > 0 ? fmtPrice(p.tp) : "—")).font(.caption2).foregroundStyle(p.tp > 0 ? Theme.up : .secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(fmtUSD(p.upnl, sign: true)).font(.headline).foregroundStyle(pnlColor(p.upnl))
                Text(String(format: "%+.1f%%", p.roe)).font(.caption.bold()).foregroundStyle(pnlColor(p.roe))
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
