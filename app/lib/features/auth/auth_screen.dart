import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../shared/widgets/ui.dart';
import 'forgot_password_sheet.dart';

/// Email + password sign-in / registration.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = Supabase.instance.client.auth;
    final email = _email.text.trim();
    if (_register) {
      final res = await auth.signUp(email: email, password: _password.text, data: {'display_name': _name.text.trim()});
      // With "Confirm email" enabled in Supabase there is no session until the link is tapped.
      if (res.session == null && mounted) {
        showToast(context, 'Check your inbox to confirm your email, then sign in.');
        setState(() => _register = false);
      }
    } else {
      await auth.signInWithPassword(email: email, password: _password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.blush.withValues(alpha: 0.35), Theme.of(context).scaffoldBackgroundColor],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _form,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('♡', textAlign: TextAlign.center, style: TextStyle(fontSize: 56, color: Palette.rose)),
                    Text('Together', textAlign: TextAlign.center, style: text.displaySmall),
                    const SizedBox(height: 8),
                    Text('A little window into each other\'s day —\nshared only when you both say yes.',
                        textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(height: 1.4)),
                    const SizedBox(height: 40),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      child: _register
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: TextFormField(
                                controller: _name,
                                textCapitalization: TextCapitalization.words,
                                decoration: const InputDecoration(hintText: 'Your name'),
                                validator: (v) => (v ?? '').trim().isEmpty ? 'Tell us your name' : null,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: const InputDecoration(hintText: 'Email'),
                      validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                      decoration: const InputDecoration(hintText: 'Password'),
                      validator: (v) => (v ?? '').length < 8 ? 'At least 8 characters' : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 24),
                    BusyButton(label: _register ? 'Create account' : 'Sign in', onPressed: _submit),
                    const SizedBox(height: 8),
                    if (!_register)
                      TextButton(
                        onPressed: () => showForgotPasswordSheet(context, email: _email.text.trim()),
                        child: const Text('Forgot password?'),
                      ),
                    TextButton(
                      onPressed: () => setState(() => _register = !_register),
                      child: Text(_register ? 'I already have an account' : 'New here? Create an account'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
