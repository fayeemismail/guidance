import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../prayers/data/prayer_history_store.dart';
import 'account_service.dart';
import 'auth_screen.dart';

/// Shows the login screen until the person signs in or chooses to skip it.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const _skippedKey = 'account_skipped_v1';

  final _account = AccountService.instance;
  final _store = PrayerHistoryStore.instance;
  StreamSubscription<void>? _subscription;
  late bool _signedIn;

  /// Null while the saved choice is loading.
  bool? _open;

  @override
  void initState() {
    super.initState();
    _signedIn = _account.user != null;
    _subscription = _account.changes.listen((_) => _onAccountChanged());
    _decide();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _decide() async {
    // A published build without accounts has nothing to sign in to.
    var open = _signedIn || (!_account.isConfigured && kReleaseMode);
    if (!open) {
      try {
        open = await _store.setting(_skippedKey) == 'true';
      } catch (_) {
        // Ask again when the saved choice cannot be read.
      }
    }
    if (mounted) setState(() => _open = open);
  }

  void _onAccountChanged() {
    final signedIn = _account.user != null;
    if (signedIn == _signedIn) return;
    _signedIn = signedIn;
    if (signedIn) {
      // AuthScreen says when it is finished: resetting a password signs in
      // before the new password has been chosen.
      _saveSkipped(false);
    } else if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      setState(() => _open = false);
    }
  }

  Future<void> _saveSkipped(bool skipped) async {
    try {
      await _store.saveSetting(_skippedKey, '$skipped');
    } catch (_) {
      // The login screen will simply appear again next time.
    }
  }

  @override
  Widget build(BuildContext context) => switch (_open) {
    null => Scaffold(backgroundColor: context.tamam.hero),
    true => widget.child,
    false => AuthScreen(
      onDone: () => setState(() => _open = true),
      onSkip: () {
        _saveSkipped(true);
        setState(() => _open = true);
      },
    ),
  };
}
