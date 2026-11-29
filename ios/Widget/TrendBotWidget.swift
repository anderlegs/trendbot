import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let status: Status?
    let error: String?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, status: nil, error: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, status: Store.lastStatus, error: nil))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            var entry: Entry
            do { entry = Entry(date: .now, status: try await API.status(), error: nil) }
            catch { entry = Entry(date: .now, status: Store.lastStatus, error: "нет связи") }
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }
}

struct WidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry
    let up = Color(red: 0.15, green: 0.75, blue: 0.6)
    let down = Color(red: 0.94, green: 0.33, blue: 0.31)

    var body: some View {
        if let s = entry.status {
            let upnl = s.positions.reduce(0) { $0 + $1.upnl }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Trend Bot").font(.caption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: s.paused ? "pause.circle.fill" : (s.regime > 0 ? "arrow.up.right" : "arrow.down.right"))
                        .foregroundStyle(s.paused ? .orange : (s.regime > 0 ? up : down))
                }
                Text(String(format: "%.2f $", s.equity)).font(.title2.bold()).minimumScaleFactor(0.6)
                Text(s.positions.isEmpty ? "Позиций нет" : "Позиций: \(s.positions.count) · \(fmtUSD(upnl, sign: true))")
                    .font(.caption).foregroundStyle(upnl >= 0 ? up : down)
                if family == .systemMedium {
                    ForEach(s.positions.prefix(2)) { p in
                        Text("\(coin(p.symbol)) \(p.dir > 0 ? "L" : "S") \(fmtUSD(p.upnl, sign: true))").font(.caption2)
                    }
                    if let g = s.signals.min(by: { abs($0.dist) < abs($1.dist) }) {
                        Text("Ближе всего: \(coin(g.symbol)) \(g.side == "LONG" ? "лонг" : "шорт") \(String(format: "%+.1f%%", g.dist))")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Text((entry.error.map { $0 + " · " } ?? "") + s.updated.suffix(5)).font(.caption2).foregroundStyle(.secondary)
            }
        } else {
            VStack { Text("Trend Bot").bold(); Text("Открой приложение и укажи адрес бота").font(.caption) }
        }
    }
}

@main
struct TrendBotWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrendBotWidget", provider: Provider()) { entry in
            WidgetView(entry: entry).containerBackground(Color.black, for: .widget)
        }
        .configurationDisplayName("Trend Bot")
        .description("Баланс, позиции и режим рынка")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
