import SwiftUI

struct FeedView: View {
    @EnvironmentObject var model: BotModel
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            VStack {
                Picker("", selection: $tab) {
                    Text("События").tag(0)
                    Text("Сделки").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                List {
                    if tab == 0 {
                        if model.events.isEmpty { Text("Пока событий нет").foregroundStyle(.secondary) }
                        ForEach(model.events) { e in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(e.time).font(.caption2).foregroundStyle(.secondary)
                                Text(e.text).font(.callout)
                                    .foregroundStyle(e.text.contains("+") && e.text.contains("ВЫХОД") ? Theme.up : (e.text.hasPrefix("❎") ? Theme.down : .primary))
                            }.padding(.vertical, 4)
                        }
                    } else {
                        if model.trades.isEmpty { Text("Закрытых сделок пока нет").foregroundStyle(.secondary) }
                        ForEach(model.trades) { t in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(coin(t.symbol)).font(.headline)
                                    Text((t.dir ?? 1) > 0 ? "LONG" : "SHORT").font(.caption.bold())
                                        .foregroundStyle((t.dir ?? 1) > 0 ? Theme.up : Theme.down)
                                    Spacer()
                                    Text(fmtUSD(t.pnl, sign: true)).bold().foregroundStyle(pnlColor(t.pnl))
                                }
                                Text("\(fmtPrice(t.entry)) → \(fmtPrice(t.exit)) · \(t.why)").font(.caption).foregroundStyle(.secondary)
                                Text("\(t.opened) — \(t.closed)").font(.caption2).foregroundStyle(.secondary)
                            }.padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Сделки и события")
            .refreshable { await model.loadFeed() }
            .task { await model.loadFeed() }
        }
    }
}
