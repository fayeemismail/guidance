import 'package:flutter/material.dart';

import '../../core/theme/tamam_theme.dart';
import '../../core/widgets/ornament.dart';
import '../../core/widgets/page_body.dart';
import 'account_service.dart';

enum _Step {
  signIn,
  signUp,
  confirmSignUp,
  forgot,
  resetCode,
  newPassword;

  bool get hasEmail => this == signIn || this == signUp || this == forgot;
  bool get hasPassword =>
      this == signIn || this == signUp || this == newPassword;
  bool get hasCode => this == confirmSignUp || this == resetCode;
}

/// Sign in, create an account, or reset a password.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.onDone, this.onSkip});

  /// Called once the person is signed in.
  final VoidCallback onDone;

  /// Continues without an account. Null hides the option.
  final VoidCallback? onSkip;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _account = AccountService.instance;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  _Step _step = _Step.signIn;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _goTo(_Step step) {
    if (!mounted) return;
    setState(() {
      _step = step;
      _error = null;
      _message = null;
      _code.clear();
      if (step == _Step.newPassword) _password.clear();
    });
  }

  void _finish() {
    if (mounted) widget.onDone();
  }

  String? _problem() {
    if (_step.hasEmail && !_email.text.trim().contains('@')) {
      return 'Enter your email address.';
    }
    if (_step == _Step.signIn && _password.text.isEmpty) {
      return 'Enter your password.';
    }
    if ((_step == _Step.signUp || _step == _Step.newPassword) &&
        _password.text.length < 8) {
      return 'Use a password with at least 8 characters.';
    }
    if (_step.hasCode && _code.text.trim().isEmpty) {
      return 'Enter the code from your email.';
    }
    return null;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final email = _email.text.trim();
    final code = _code.text.trim();
    await _run(() async {
      switch (_step) {
        case _Step.signIn:
          try {
            await _account.signIn(email, _password.text);
          } on EmailNotConfirmedException {
            await _account.resendSignUpCode(email);
            _goTo(_Step.confirmSignUp);
            return;
          }
          _finish();
        case _Step.signUp:
          final needsCode = await _account.signUp(
            _name.text.trim(),
            email,
            _password.text,
          );
          needsCode ? _goTo(_Step.confirmSignUp) : _finish();
        case _Step.confirmSignUp:
          await _account.confirmSignUp(email, code);
          _finish();
        case _Step.forgot:
          await _account.sendResetCode(email);
          _goTo(_Step.resetCode);
        case _Step.resetCode:
          await _account.confirmResetCode(email, code);
          _goTo(_Step.newPassword);
        case _Step.newPassword:
          await _account.updatePassword(_password.text);
          _finish();
      }
    });
  }

  Future<void> _resend() => _run(() async {
    final email = _email.text.trim();
    if (_step == _Step.confirmSignUp) {
      await _account.resendSignUpCode(email);
    } else {
      await _account.sendResetCode(email);
    }
    if (mounted) setState(() => _message = 'A new code was sent.');
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.tamam;
    final email = _email.text.trim();
    final (title, hint, action) = switch (_step) {
      _Step.signIn => ('Sign in', null, 'Sign in'),
      _Step.signUp => ('Create account', null, 'Create account'),
      _Step.confirmSignUp => (
        'Confirm your email',
        'Enter the code we sent to $email.',
        'Confirm',
      ),
      _Step.forgot => (
        'Reset password',
        'We will email you a code.',
        'Send code',
      ),
      _Step.resetCode => (
        'Check your email',
        'If $email has an account, a code is on its way.',
        'Continue',
      ),
      _Step.newPassword => ('New password', null, 'Save password'),
    };

    return Scaffold(
      appBar: widget.onSkip == null ? AppBar() : null,
      body: SafeArea(
        top: false,
        child: PageBody(
          header: widget.onSkip == null ? null : const _Brand(),
          children: [
            PageTitle(title),
            if (hint != null) ...[const SizedBox(height: 8), Note(hint)],
            const SizedBox(height: 24),
            AutofillGroup(child: Column(children: _fields())),
            if (_step == _Step.signIn)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : () => _goTo(_Step.forgot),
                  child: const Text('Forgot password?'),
                ),
              ),
            if (_error != null || _message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error ?? _message!,
                    style: TextStyle(
                      color: _error != null ? colors.error : colors.accent,
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Please wait…' : action),
              ),
            ),
            const SizedBox(height: 8),
            Center(child: Column(children: _links())),
          ],
        ),
      ),
    );
  }

  List<Widget> _fields() => [
    if (_step == _Step.signUp) ...[
      TextField(
        controller: _name,
        enabled: !_busy,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        decoration: const InputDecoration(labelText: 'Name (optional)'),
      ),
      const SizedBox(height: 12),
    ],
    if (_step.hasEmail) ...[
      TextField(
        controller: _email,
        enabled: !_busy,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        textInputAction: _step.hasPassword
            ? TextInputAction.next
            : TextInputAction.done,
        onSubmitted: _step.hasPassword ? null : (_) => _submit(),
        autofillHints: const [AutofillHints.email],
        decoration: const InputDecoration(labelText: 'Email'),
      ),
      const SizedBox(height: 12),
    ],
    if (_step.hasPassword) ...[
      TextField(
        controller: _password,
        enabled: !_busy,
        obscureText: !_showPassword,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        autofillHints: [
          _step == _Step.signIn
              ? AutofillHints.password
              : AutofillHints.newPassword,
        ],
        decoration: InputDecoration(
          labelText: 'Password',
          helperText: _step == _Step.signIn ? null : 'At least 8 characters',
          suffixIcon: IconButton(
            onPressed: () => setState(() => _showPassword = !_showPassword),
            tooltip: _showPassword ? 'Hide password' : 'Show password',
            icon: Icon(
              _showPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
    ],
    if (_step.hasCode) ...[
      TextField(
        controller: _code,
        enabled: !_busy,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        autofillHints: const [AutofillHints.oneTimeCode],
        decoration: const InputDecoration(labelText: 'Code'),
      ),
      const SizedBox(height: 12),
    ],
  ];

  List<Widget> _links() => [
    if (_step == _Step.signIn)
      TextButton(
        onPressed: _busy ? null : () => _goTo(_Step.signUp),
        child: const Text('Create an account'),
      ),
    if (_step.hasCode)
      TextButton(
        onPressed: _busy ? null : _resend,
        child: const Text('Send a new code'),
      ),
    if (_step != _Step.signIn && _step != _Step.newPassword)
      TextButton(
        onPressed: _busy ? null : () => _goTo(_Step.signIn),
        child: const Text('Back to sign in'),
      ),
    if (_step == _Step.signIn && widget.onSkip != null)
      TextButton(
        onPressed: _busy ? null : widget.onSkip,
        style: TextButton.styleFrom(foregroundColor: context.tamam.muted),
        child: const Text('Continue without an account'),
      ),
  ];
}

/// The name inside a small mihrab arch.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => HeroPanel(
    child: Center(
      child: CustomPaint(
        painter: ArchPainter(gold: context.tamam.gold),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(38, 62, 38, 22),
          child: Column(
            children: [
              ArabicText('تمام', size: 40),
              SizedBox(height: 2),
              Text(
                'Tamam',
                style: TextStyle(color: TamamColors.onHero, fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
