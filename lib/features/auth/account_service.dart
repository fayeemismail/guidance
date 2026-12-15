import 'package:supabase_flutter/supabase_flutter.dart';

import '../prayers/data/prayer_history_store.dart';

class AccountUser {
  const AccountUser({required this.id, required this.email, this.name = ''});

  final String id;
  final String email;
  final String name;
}

/// A problem with a message that can be shown as it is.
class AccountException implements Exception {
  const AccountException(this.message);

  final String message;
}

/// The password is right but the email address is not confirmed yet.
class EmailNotConfirmedException implements Exception {
  const EmailNotConfirmedException();
}

/// Turns account failures into something a person can act on.
String accountErrorMessage(Object error) {
  if (error is AccountException) return error.message;
  if (error is AuthRetryableFetchException && error.statusCode != null) {
    // The server answered, so the person's internet is fine.
    return error.message.contains('Error sending')
        ? 'We could not send the email. Please try again later.'
        : 'Something went wrong on our side. Please try again later.';
  }
  if (error is AuthException && error is! AuthRetryableFetchException) {
    return error.message;
  }
  return 'Could not connect. Check your internet and try again.';
}

/// Everything the screens need from accounts. Tests replace [instance].
abstract class AccountService {
  static AccountService instance = SupabaseAccountService();

  bool get isConfigured;
  AccountUser? get user;

  /// Fires after signing in, signing out or changing the profile.
  Stream<void> get changes;

  Future<void> signIn(String email, String password);

  /// Returns true when a code was emailed and must be entered first.
  Future<bool> signUp(String name, String email, String password);
  Future<void> confirmSignUp(String email, String code);
  Future<void> resendSignUpCode(String email);
  Future<void> sendResetCode(String email);
  Future<void> confirmResetCode(String email, String code);
  Future<void> updatePassword(String password);
  Future<void> updateName(String name);
  Future<void> signOut();

  /// Returns false if the account is gone but this phone still has its history.
  Future<bool> deleteAccount();
}

class SupabaseAccountService implements AccountService {
  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  GoTrueClient get _auth {
    final client = _client;
    if (client == null) {
      throw const AccountException(
        'Sign-in is not connected yet. Add your Supabase details (see README), or continue without an account.',
      );
    }
    return client.auth;
  }

  @override
  bool get isConfigured => _client != null;

  @override
  AccountUser? get user {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return AccountUser(
      id: user.id,
      email: user.email ?? '',
      name: user.userMetadata?['display_name']?.toString() ?? '',
    );
  }

  @override
  Stream<void> get changes =>
      _client?.auth.onAuthStateChange.map<void>((_) {}).handleError((_) {
        // Background token refreshes fail offline; the session is still kept.
      }) ??
      const Stream.empty();

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (error) {
      if (error.code == 'email_not_confirmed') {
        throw const EmailNotConfirmedException();
      }
      rethrow;
    }
  }

  @override
  Future<bool> signUp(String name, String email, String password) async {
    final result = await _auth.signUp(
      email: email,
      password: password,
      data: {'display_name': name},
    );
    // Supabase answers a repeated sign-up with a user that has no identities.
    if (result.session == null && (result.user?.identities?.isEmpty ?? false)) {
      throw const AccountException(
        'An account with this email already exists. Sign in instead.',
      );
    }
    return result.session == null;
  }

  @override
  Future<void> confirmSignUp(String email, String code) async {
    await _auth.verifyOTP(email: email, token: code, type: OtpType.signup);
  }

  @override
  Future<void> resendSignUpCode(String email) async {
    await _auth.resend(email: email, type: OtpType.signup);
  }

  @override
  Future<void> sendResetCode(String email) async {
    await _auth.resetPasswordForEmail(email);
  }

  @override
  Future<void> confirmResetCode(String email, String code) async {
    await _auth.verifyOTP(email: email, token: code, type: OtpType.recovery);
  }

  @override
  Future<void> updatePassword(String password) async {
    await _auth.updateUser(UserAttributes(password: password));
  }

  @override
  Future<void> updateName(String name) async {
    final auth = _auth;
    await _client!.from('profiles').upsert({
      'id': auth.currentUser!.id,
      'display_name': name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    await auth.updateUser(UserAttributes(data: {'display_name': name}));
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<bool> deleteAccount() async {
    final auth = _auth;
    final id = auth.currentUser!.id;
    await _client!.rpc('delete_own_account');
    // The account is gone; now clear what this phone still holds for it.
    var deviceCleared = true;
    try {
      await PrayerHistoryStore.instance.deleteOwnerRows(id);
    } catch (_) {
      deviceCleared = false;
    }
    try {
      await auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    return deviceCleared;
  }
}
