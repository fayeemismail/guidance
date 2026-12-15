import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/page_body.dart';
import 'account_service.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _account = AccountService.instance;
  final _name = TextEditingController();
  String _email = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email = _account.user?.email ?? '';
    _name.text = _account.user?.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String?> Function() action) async {
    // Signing out closes this page, so keep the messenger for the result.
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    String? message;
    try {
      message = await action();
    } catch (error) {
      message = accountErrorMessage(error);
    }
    if (mounted) setState(() => _busy = false);
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const SingleChildScrollView(
          child: Text(
            'This permanently deletes your account, profile and synced prayer history, and removes that history from this phone. It cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.tamam.error),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final bool cleared;
      try {
        cleared = await _account.deleteAccount();
      } catch (_) {
        return 'Your account was not deleted. Check your internet and try again.';
      }
      return cleared
          ? 'Your account was deleted.'
          : 'Your account was deleted, but some history may remain on this phone. Remove the app to clear it.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account')),
    body: PageBody(
      children: [
        Note(_email),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          enabled: !_busy,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await _account.updateName(_name.text.trim());
                    return 'Name saved.';
                  }),
            child: const Text('Save'),
          ),
        ),
        const SizedBox(height: 24),
        ListTile(
          enabled: !_busy,
          title: const Text('Sign out'),
          onTap: () => _run(() async {
            await _account.signOut();
            return null;
          }),
        ),
        const Divider(),
        ListTile(
          enabled: !_busy,
          title: Text(
            'Delete account',
            style: TextStyle(color: context.tamam.error),
          ),
          onTap: _delete,
        ),
      ],
    ),
  );
}
