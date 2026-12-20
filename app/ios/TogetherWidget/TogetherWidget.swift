// Together ♡ — Home Screen widget (small / medium / large).
//
// Data flow: the Flutter app writes `snapshot`, `device_token`, `supabase_url` and
// `supabase_anon_key` into the shared App Group (via the home_widget plugin) and asks
// WidgetKit to reload. On every timeline refresh the widget also fetches a fresh snapshot
// from the `widget_snapshot` RPC using the device token, falling back to the cached one.
// Presence thresholds mirror lib/core/presence.dart.

import SwiftUI
import WidgetKit

// Must match Config.appGroupId in Flutter and both .entitlements files.
let appGroupId = "group.com.together.app"

// MARK: - Model

struct Person: Decodable {
    let name: String
    let avatar_url: String?
    let state: String
    let app_name: String?
    let app_emoji: String?
    let app_color: String?
    let updated_at: String?
    let last_active_at: String?
}

struct Snapshot: Decodable {
    let together_since: String?
    let me: Person?
    let partner: Person?
}

enum Presence { case active, stale, recent, offline, paused }

private let liveWindow: TimeInterval = 30 * 60
private let recentWindow: TimeInterval = 5 * 60

/// Parses Postgres/Dart ISO timestamps, which may carry 0–6 fractional digits.
func parseDate(_ s: String?) -> Date? {
    guard var s else { return nil }
    s = s.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withFullDate]
    f.timeZone = .current // a plain date means local midnight
    return f.date(from: s)
}

extension Person {
    func presence(at now: Date) -> Presence {
        if state == "paused" { return .paused }
        let updated = parseDate(updated_at) ?? .distantPast
        if state == "active" { return now.timeIntervalSince(updated) <= liveWindow ? .active : .stale }
        if let last = parseDate(last_active_at), now.timeIntervalSince(last) <= recentWindow { return .recent }
        return .offline
    }

    func headline(at now: Date) -> String {
        let app = app_name ?? "an app"
        switch presence(at: now) {
        case .active: return "Using \(app)"
        case .stale: return "Opened \(app) \(ago(parseDate(updated_at), now))"
        case .recent: return "Was on \(app)"
        case .offline:
            if let last = parseDate(last_active_at) { return "Active \(ago(last, now))" }
            return "No activity yet"
        case .paused: return "Sharing paused"
        }
    }

    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}

func ago(_ d: Date?, _ now: Date) -> String {
    guard let d else { return "" }
    let s = Int(now.timeIntervalSince(d))
    if s < 60 { return "just now" }
    if s < 3600 { return "\(s / 60)m ago" }
    if s < 86400 { return "\(s / 3600)h ago" }
    return "\(s / 86400)d ago"
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    let avatars: [String: UIImage]
}

struct Provider: TimelineProvider {
    private var defaults: UserDefaults? { UserDefaults(suiteName: appGroupId) }

    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .sample, avatars: [:]) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: context.isPreview ? .sample : cached(), avatars: [:]))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let snap = await fetch() ?? cached()
            let avatars = await loadAvatars(snap)
            let now = Date()
            // Extra entries let "active" turn into "outdated" without another network call.
            let entries = [0, 5, 15, 31].map { Entry(date: now.addingTimeInterval(Double($0) * 60), snapshot: snap, avatars: avatars) }
            // WidgetKit budgets refreshes (~every 15+ min); the app forces reloads when it has news.
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
        }
    }

    private func cached() -> Snapshot? {
        guard let json = defaults?.string(forKey: "snapshot"), let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    private func fetch() async -> Snapshot? {
        guard let d = defaults,
              let token = d.string(forKey: "device_token"),
              let base = d.string(forKey: "supabase_url"),
              let key = d.string(forKey: "supabase_anon_key"),
              let url = URL(string: "\(base)/rest/v1/rpc/widget_snapshot") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["p_token": token])
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return nil }
        d.set(String(data: data, encoding: .utf8), forKey: "snapshot")
        return snap
    }

    private func loadAvatars(_ snap: Snapshot?) async -> [String: UIImage] {
        var out: [String: UIImage] = [:]
        for url in [snap?.me?.avatar_url, snap?.partner?.avatar_url].compactMap({ $0 }) {
            if let u = URL(string: url), let (data, _) = try? await URLSession.shared.data(from: u),
               let img = UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 160, height: 160)) {
                out[url] = img
            }
        }
        return out
    }
}

extension Snapshot {
    static let sample = Snapshot(
        together_since: "2024-02-14",
        me: Person(name: "Tim", avatar_url: nil, state: "active", app_name: "Instagram", app_emoji: "📸", app_color: "#E1306C",
                   updated_at: ISO8601DateFormatter().string(from: .now), last_active_at: nil),
        partner: Person(name: "Ana", avatar_url: nil, state: "active", app_name: "TikTok", app_emoji: "🎵", app_color: "#111111",
                        updated_at: ISO8601DateFormatter().string(from: .now), last_active_at: nil))
}

// MARK: - Views

extension Color {
    static let blush = Color(red: 0.95, green: 0.71, blue: 0.77)
    static let rose = Color(red: 0.88, green: 0.48, blue: 0.59)
    static let lavender = Color(red: 0.72, green: 0.65, blue: 0.93)
    static let live = Color(red: 0.20, green: 0.78, blue: 0.48)
    static let amber = Color(red: 0.95, green: 0.71, blue: 0.32)

    init(hex: String?) {
        let v = UInt64((hex ?? "").replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0xB7A6EC
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

func presenceColor(_ p: Presence) -> Color {
    switch p {
    case .active: return .live
    case .recent, .stale: return .amber
    case .paused: return .lavender
    case .offline: return .gray
    }
}

struct AvatarView: View {
    let person: Person
    let image: UIImage?
    var size: CGFloat = 44
    let now: Date

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [.blush, .lavender], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Text(String(person.name.prefix(1)).uppercased())
                            .font(.system(size: size * 0.42, weight: .semibold, design: .rounded)).foregroundStyle(.white))
                }
            }
            .frame(width: size, height: size).clipShape(Circle())
            Circle().fill(presenceColor(person.presence(at: now)))
                .frame(width: size * 0.28, height: size * 0.28)
                .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
        }
        .accessibilityLabel(person.name)
    }
}

struct AppBadgeView: View {
    let person: Person
    var size: CGFloat = 30
    let now: Date

    var body: some View {
        if let emoji = person.app_emoji, person.state != "paused" {
            Text(emoji).font(.system(size: size * 0.5))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: size * 0.28).fill(Color(hex: person.app_color).gradient))
                .opacity(person.presence(at: now) == .active ? 1 : 0.45)
        }
    }
}

struct PersonRow: View {
    let person: Person
    let image: UIImage?
    let now: Date
    var showLastActive = false

    var body: some View {
        HStack(spacing: 10) {
            AvatarView(person: person, image: image, size: 40, now: now)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.firstName).font(.system(.subheadline, design: .serif).weight(.semibold)).lineLimit(1)
                Text(person.headline(at: now)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if showLastActive, let last = parseDate(person.last_active_at) {
                    Text("Last active \(ago(last, now))").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            AppBadgeView(person: person, now: now)
        }
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 6) {
            Text("♡").font(.title).foregroundStyle(Color.rose)
            Text("Open Together to connect").font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
    }
}

struct SmallView: View {
    let entry: Entry

    var body: some View {
        if let p = entry.snapshot?.partner {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    AvatarView(person: p, image: p.avatar_url.flatMap { entry.avatars[$0] }, size: 48, now: entry.date)
                    Spacer()
                    AppBadgeView(person: p, size: 34, now: entry.date)
                }
                Spacer(minLength: 0)
                Text(p.firstName).font(.system(.headline, design: .serif))
                Text(p.headline(at: entry.date)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        } else {
            EmptyStateView()
        }
    }
}

struct MediumView: View {
    let entry: Entry

    var body: some View {
        if let s = entry.snapshot, let p = s.partner, let me = s.me {
            VStack(spacing: 12) {
                PersonRow(person: p, image: p.avatar_url.flatMap { entry.avatars[$0] }, now: entry.date)
                Divider().overlay(Color.blush)
                PersonRow(person: me, image: me.avatar_url.flatMap { entry.avatars[$0] }, now: entry.date)
            }
        } else {
            EmptyStateView()
        }
    }
}

struct LargeView: View {
    let entry: Entry

    var body: some View {
        if let s = entry.snapshot, let p = s.partner, let me = s.me {
            VStack(alignment: .leading, spacing: 14) {
                Text("Together ♡").font(.system(.title3, design: .serif).weight(.semibold))
                PersonRow(person: p, image: p.avatar_url.flatMap { entry.avatars[$0] }, now: entry.date, showLastActive: true)
                PersonRow(person: me, image: me.avatar_url.flatMap { entry.avatars[$0] }, now: entry.date, showLastActive: true)
                Spacer(minLength: 0)
                if let since = parseDate(s.together_since) {
                    HStack {
                        stat("\(daysTogether(since, entry.date))", "days together")
                        Rectangle().fill(Color.blush).frame(width: 1, height: 34)
                        let until = daysUntilAnniversary(since, entry.date)
                        stat(until == 0 ? "🎉" : "\(until)", until == 0 ? "anniversary!" : "days to anniversary")
                    }
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.blush.opacity(0.18)))
                } else {
                    Text("Set your “together since” date in the app").font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            EmptyStateView()
        }
    }

    private func stat(_ v: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(.title2, design: .serif).weight(.semibold)).foregroundStyle(Color.rose)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

func daysTogether(_ since: Date, _ now: Date) -> Int {
    let cal = Calendar.current
    return (cal.dateComponents([.day], from: cal.startOfDay(for: since), to: cal.startOfDay(for: now)).day ?? 0) + 1
}

func daysUntilAnniversary(_ since: Date, _ now: Date) -> Int {
    let cal = Calendar.current
    var comps = cal.dateComponents([.month, .day], from: since)
    if comps.month == 2 && comps.day == 29 { comps.day = 28 } // mirrors the Dart fallback
    let today = cal.startOfDay(for: now)
    guard let next = cal.nextDate(after: today.addingTimeInterval(-1), matching: comps, matchingPolicy: .nextTime) else { return 0 }
    return cal.dateComponents([.day], from: today, to: next).day ?? 0
}

struct TogetherWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        switch family {
        case .systemSmall: SmallView(entry: entry)
        case .systemLarge: LargeView(entry: entry)
        default: MediumView(entry: entry)
        }
    }
}

struct TogetherWidget: Widget {
    // Must match Config.iOSWidgetKind in Flutter (used by HomeWidget.updateWidget).
    let kind = "TogetherWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            TogetherWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color.blush.opacity(0.25), Color(.systemBackground)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("Together")
        .description("See what your partner is up to, and how long you've been together.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct TogetherWidgetBundle: WidgetBundle {
    var body: some Widget { TogetherWidget() }
}
