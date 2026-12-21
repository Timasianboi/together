import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Presence;

import '../../shared/widgets/ui.dart';

/// Signed-out reset: email + the code the partner made in Settings + a new password.
/// Redeemed by the reset-password Edge Function, then signs straight in.
Future<void> showForgotPasswordSheet(BuildContext context, {String email = ''}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ForgotPasswordSheet(email: email),
    );

class _ForgotPasswordSheet extends StatefulWidget {
  const _ForgotPasswordSheet({required this.email});
  final String email;

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final db = Supabase.instance.client;
    final email = _email.text.trim();
    await db.functions.invoke('reset-password',
        body: {'email': email, 'code': _code.text.trim(), 'password': _password.text});
    await db.auth.signInWithPassword(email: email, password: _password.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Reset your password', style: text.headlineSmall),
          const SizedBox(height: 8),
          Text('Ask your partner to open Together → Settings → "Help reset password". '
              'They\'ll get a code for you that works once, for 15 minutes.',
              style: text.bodyMedium?.copyWith(height: 1.4)),
          const SizedBox(height: 20),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(hintText: 'Your email'),
            validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: const InputDecoration(hintText: 'Code from your partner'),
            validator: (v) => (v ?? '').trim().length == 8 ? null : 'The code has 8 characters',
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(hintText: 'New password'),
            validator: (v) => (v ?? '').length < 8 ? 'At least 8 characters' : null,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Set new password', onPressed: _submit),
        ]),
      ),
    );
  }
}
