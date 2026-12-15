import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _green = Color(0xFF163D32);
const _ink = Color(0xFF102A24);
const _muted = Color(0xFF69736E);
const _line = Color(0xFFE8E3D7);

/// Account UI remains available in local-only mode until Supabase keys are configured.
class AccountSection extends StatefulWidget {
  const AccountSection({super.key});

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  String? _message;
  String? _error;

  @override
  void initState() {
    super.initState();
    try {
      _name.text =
          Supabase
              .instance
              .client
              .auth
              .currentUser
              ?.userMetadata?['display_name']
              ?.toString() ??
          '';
    } catch (_) {}
  }

  bool get _configured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  User? get _user =>
      _configured ? Supabase.instance.client.auth.currentUser : null;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (_creating) {
        final result = await auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'display_name': _name.text.trim()},
        );
        if (result.user != null && result.session == null) {
          _message = 'Check your email to confirm your account, then sign in.';
        } else {
          _message = 'Your account is ready.';
        }
      } else {
        final result = await auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        _name.text =
            result.user?.userMetadata?['display_name']?.toString() ?? '';
        _message = 'Signed in successfully.';
      }
    } on AuthException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your email address first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      _message =
          'If an account exists for that address, a reset link is on its way.';
    } on AuthException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveName(User user) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a display name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await Supabase.instance.client.from('profiles').upsert({
        'id': user.id,
        'display_name': name,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      _message = 'Profile updated.';
    } on AuthException catch (e) {
      _error = e.message;
    } catch (e) {
      _error =
          'Could not save profile. Check that the profiles table is installed. $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ACCOUNT',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: const Color(0xFFB69A5A),
              fontWeight: FontWeight.w700,
              letterSpacing: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          if (!_configured) ...[
            const Text(
              'Accounts are not configured yet.',
              style: TextStyle(color: _ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY when launching the app to enable sign-in.',
              style: TextStyle(color: _muted, height: 1.4),
            ),
          ] else if (user != null) ...[
            Text(
              user.email ?? 'Signed in',
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Display name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _saveName(user),
                    child: const Text('Save profile'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    onPressed: _busy ? null : _signOut,
                    child: const Text('Sign out'),
                  ),
                ),
              ],
            ),
          ] else ...[
            if (_creating) ...[
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _password,
              obscureText: true,
              autofillHints: [
                _creating ? AutofillHints.newPassword : AutofillHints.password,
              ],
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(backgroundColor: _green),
                child: Text(
                  _busy
                      ? 'Please wait…'
                      : _creating
                      ? 'Create account'
                      : 'Sign in',
                ),
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _creating = !_creating;
                        _error = null;
                        _message = null;
                      }),
                child: Text(
                  _creating
                      ? 'Already have an account? Sign in'
                      : 'Create an account',
                ),
              ),
            ),
            if (!_creating)
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  onPressed: _busy ? null : _resetPassword,
                  child: const Text('Forgot password?'),
                ),
              ),
          ],
          if (_busy && user != null) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_message!, style: const TextStyle(color: _green)),
            ),
        ],
      ),
    );
  }
}
