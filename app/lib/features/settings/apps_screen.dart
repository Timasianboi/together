import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';
import '../activity/models.dart';

/// Configure which apps count. A report for an app not listed here is ignored by the server.
class AppsScreen extends StatelessWidget {
  const AppsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final apps = store.settings?.apps ?? const <MonitoredApp>[];

    Future<void> save(List<MonitoredApp> next) async {
      try {
        await store.saveApps(next);
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Monitored apps')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(CupertinoIcons.add),
        label: const Text('Add app'),
        onPressed: () async {
          final app = await showModalBottomSheet<MonitoredApp>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => _AddAppSheet(existing: {for (final a in apps) a.key}),
          );
          if (app != null) await save([...apps, app]);
        },
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 100), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Text('Your partner only ever sees apps on this list, and only if you\'ve added a Shortcuts automation for them.',
              style: Theme.of(context).textTheme.bodyMedium),
        ),
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            if (apps.isEmpty) const ListTile(title: Text('No apps yet')),
            for (final a in apps)
              ListTile(
                leading: AppBadge(emoji: a.emoji, color: a.color, size: 36),
                title: Text(a.name),
                subtitle: Text('Shortcut text: "${a.key} open" / "${a.key} close"'),
                trailing: IconButton(
                  tooltip: 'Remove ${a.name}',
                  icon: const Icon(CupertinoIcons.minus_circle),
                  onPressed: () => save([for (final x in apps) if (x.key != a.key) x]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _AddAppSheet extends StatefulWidget {
  const _AddAppSheet({required this.existing});
  final Set<String> existing;

  @override
  State<_AddAppSheet> createState() => _AddAppSheetState();
}

class _AddAppSheetState extends State<_AddAppSheet> {
  final _name = TextEditingController();
  final _emoji = TextEditingController(text: '📱');

  @override
  void dispose() {
    _name.dispose();
    _emoji.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = appSuggestions.where((a) => !widget.existing.contains(a.key)).toList();
    final key = MonitoredApp.keyFor(_name.text);
    final keyOk = key.isNotEmpty && !widget.existing.contains(key);
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (suggestions.isNotEmpty) ...[
          Text('Popular', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in suggestions)
              ActionChip(avatar: Text(s.emoji), label: Text(s.name), onPressed: () => Navigator.pop(context, s)),
          ]),
          const SizedBox(height: 24),
        ],
        Text('Custom app', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(children: [
          SizedBox(width: 72, child: TextField(controller: _emoji, textAlign: TextAlign.center, maxLength: 2, decoration: const InputDecoration(counterText: ''))),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(hintText: 'App name, e.g. Clash Royale'),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ]),
        if (key.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(keyOk ? 'Shortcut text will be "$key open" / "$key close"' : 'That app is already on your list'),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: keyOk
              ? () => Navigator.pop(context, MonitoredApp(key: key, name: _name.text.trim(), emoji: _emoji.text.trim().isEmpty ? '📱' : _emoji.text.trim(), color: '#B7A6EC'))
              : null,
          child: const Text('Add'),
        ),
      ]),
    );
  }
}
