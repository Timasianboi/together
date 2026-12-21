import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;

import '../../core/presence.dart';
import '../../core/theme.dart';

Color hexColor(String? hex, [Color fallback = Palette.lavender]) {
  final v = int.tryParse((hex ?? '').replaceFirst('#', ''), radix: 16);
  return v == null ? fallback : Color(0xFF000000 | v);
}

/// Shows a friendly message for backend/auth errors.
void showError(BuildContext context, Object e) {
  final msg = switch (e) {
    PostgrestException(:final message) => message,
    AuthException(:final message) => message,
    StorageException(:final message) => message,
    FunctionException(:final details) when details is Map && details['error'] is String => details['error'] as String,
    _ => 'Something went wrong. Please try again.',
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

void showToast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));

/// Rounded, softly shadowed card used throughout the app.
class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.gradient, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? scheme.surfaceContainerLow : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: dark
            ? null
            : [BoxShadow(color: Palette.rose.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.url, this.size = 56});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '♡' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [Palette.blush, Palette.lavender], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: url == null
          ? Text(initial, style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w600, color: Colors.white))
          : Image.network(url!, width: size, height: size, fit: BoxFit.cover,
              semanticLabel: '$name\'s photo',
              errorBuilder: (_, _, _) => Text(initial, style: TextStyle(fontSize: size * 0.42, color: Colors.white))),
    );
  }
}

/// App "icon": the app's emoji on a tile in its brand colour.
/// (Real third-party app icons can't be read on iOS and are trademarked, so we don't ship them.)
class AppBadge extends StatelessWidget {
  const AppBadge({super.key, required this.emoji, this.color, this.size = 44, this.dimmed = false});
  final String? emoji;
  final String? color;
  final double size;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final c = hexColor(color);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: dimmed ? 0.45 : 1,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, 0.25)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Text(emoji ?? '📱', style: TextStyle(fontSize: size * 0.5)),
      ),
    );
  }
}

Color presenceColor(Presence p) => switch (p) {
      Presence.active => Palette.live,
      Presence.recent || Presence.stale => Palette.amber,
      Presence.paused => Palette.lavender,
      Presence.offline => Palette.offline,
    };

String presenceLabel(Presence p) => switch (p) {
      Presence.active => 'Active',
      Presence.recent => 'Recently active',
      Presence.stale => 'Outdated',
      Presence.paused => 'Sharing paused',
      Presence.offline => 'Offline',
    };

/// Online indicator; gently pulses while live.
class StatusDot extends StatefulWidget {
  const StatusDot({super.key, required this.presence, this.size = 12});
  final Presence presence;
  final double size;

  @override
  State<StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<StatusDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(StatusDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() => widget.presence == Presence.active ? _c.repeat() : (_c..stop()..value = 0);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = presenceColor(widget.presence);
    return Semantics(
      label: presenceLabel(widget.presence),
      child: SizedBox.square(
        dimension: widget.size * 2,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Stack(alignment: Alignment.center, children: [
            if (widget.presence == Presence.active)
              Container(
                width: widget.size * (1 + _c.value),
                height: widget.size * (1 + _c.value),
                decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.4 * (1 - _c.value))),
              ),
            Container(width: widget.size, height: widget.size, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
          ]),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
        child: Text(text.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1.2, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55))),
      );
}

/// Button that shows a spinner while its async action runs and reports errors.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.outlined = false});
  final String label;
  final Future<void> Function()? onPressed;
  final bool outlined;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    final child = _busy
        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Text(widget.label);
    return widget.outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}
