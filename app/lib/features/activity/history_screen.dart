import 'package:material_ui/material_ui.dart';

import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';
import 'models.dart';

/// Recent open/close events and shared-app list changes for either partner, newest first, grouped by day.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _showPartner = true;
  Future<List<ActivityEvent>>? _events;
  DateTime? _seenUpdate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reload whenever the shown person's live status changes.
    final store = StoreScope.of(context);
    final update = (_showPartner ? store.partnerStatus : store.myStatus)?.updatedAt;
    if (_events == null || update != _seenUpdate) {
      _seenUpdate = update;
      _events = store.history(userId: _showPartner ? store.partnerId : store.me);
    }
  }

  void _load() {
    final store = StoreScope.read(context);
    setState(() => _events = store.history(userId: _showPartner ? store.partnerId : store.me));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(store.partnerProfile?.displayName ?? 'Partner')),
              const ButtonSegment(value: false, label: Text('Me')),
            ],
            selected: {_showPartner},
            onSelectionChanged: (s) {
              _showPartner = s.first;
              _load();
            },
          ),
        ),
        Expanded(
          child: FutureBuilder<List<ActivityEvent>>(
            future: _events,
            builder: (context, snap) {
              if (snap.hasError) return Center(child: Text('Couldn\'t load history', style: text.bodyLarge));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final events = snap.data!;
              return RefreshIndicator(
                onRefresh: () async => _load(),
                child: events.isEmpty
                    ? ListView(children: [
                        const SizedBox(height: 120),
                        Text('Nothing here yet', textAlign: TextAlign.center, style: text.titleMedium),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                        itemCount: events.length,
                        itemBuilder: (context, i) {
                          final e = events[i];
                          final local = e.createdAt.toLocal();
                          final showDay = i == 0 || !_sameDay(events[i - 1].createdAt.toLocal(), local);
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (showDay) SectionLabel(_dayLabel(local)),
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                              leading: AppBadge(emoji: e.appEmoji, size: 36, dimmed: e.event == 'close'),
                              title: Text(e.label,
                                  style: e.isListChange ? const TextStyle(fontWeight: FontWeight.w600) : null),
                              subtitle: e.isListChange ? const Text('Shared apps changed') : null,
                              trailing: Text(_hm(local), style: text.bodySmall),
                            ),
                          ]);
                        },
                      ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _dayLabel(DateTime t) {
  final now = DateTime.now();
  if (_sameDay(t, now)) return 'Today';
  if (_sameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${months[t.month - 1]}';
}
