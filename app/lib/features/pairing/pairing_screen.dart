import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../services/together_store.dart';
import '../../shared/widgets/ui.dart';

/// Shown while not paired: create an invite code, or enter your partner's.
/// Pairing completes for both phones automatically via Realtime on `couples`.
class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _codeField = TextEditingController();
  String? _myCode;
  String? _foundInviter; // name behind the code the user typed

  @override
  void dispose() {
    _codeField.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final name = await StoreScope.read(context).lookupInvite(_codeField.text);
    if (!mounted) return;
    if (name == null) {
      showToast(context, 'That code is not valid or has expired.');
    } else {
      setState(() => _foundInviter = name);
    }
  }

  Future<void> _respond(bool accept) async {
    await StoreScope.read(context).respondInvite(_codeField.text, accept: accept);
    if (!mounted) return;
    setState(() => _foundInviter = null);
    if (!accept) showToast(context, 'Invitation declined.');
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect'),
        actions: [TextButton(onPressed: store.signOut, child: const Text('Sign out'))],
      ),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Text('Hi ${store.myProfile?.displayName ?? ''} ♡', style: text.headlineMedium),
        const SizedBox(height: 8),
        Text('Together connects exactly two people. One of you shares a code, the other enters it and accepts.',
            style: text.bodyLarge?.copyWith(height: 1.4)),
        const SectionLabel('Invite your partner'),
        SoftCard(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _myCode == null
                ? BusyButton(
                    label: 'Create invite code',
                    onPressed: () async {
                      final code = await store.createInvite();
                      setState(() => _myCode = code);
                    },
                  )
                : Column(key: ValueKey(_myCode), children: [
                    SelectableText(_myCode!,
                        style: text.displaySmall?.copyWith(letterSpacing: 10, color: Palette.rose), textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text('Valid for 48 hours · waiting for your partner…', style: text.bodySmall),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy code'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _myCode!));
                        showToast(context, 'Code copied');
                      },
                    ),
                  ]),
          ),
        ),
        const SectionLabel('I have a code'),
        SoftCard(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _foundInviter == null
                ? Column(key: const ValueKey('enter'), children: [
                    TextField(
                      controller: _codeField,
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.characters,
                      maxLength: 6,
                      style: text.titleLarge?.copyWith(letterSpacing: 6),
                      decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    BusyButton(label: 'Find invitation', onPressed: _codeField.text.trim().length == 6 ? _lookup : null),
                  ])
                : Column(key: const ValueKey('found'), children: [
                    Avatar(name: _foundInviter!, size: 72),
                    const SizedBox(height: 12),
                    Text('$_foundInviter invited you', style: text.titleLarge),
                    const SizedBox(height: 4),
                    Text('You\'ll see each other\'s profile. Activity is only shared once each of you turns sharing on.',
                        textAlign: TextAlign.center, style: text.bodyMedium),
                    const SizedBox(height: 16),
                    BusyButton(label: 'Accept', onPressed: () => _respond(true)),
                    const SizedBox(height: 8),
                    BusyButton(label: 'Decline', outlined: true, onPressed: () => _respond(false)),
                  ]),
          ),
        ),
      ]),
    );
  }
}
