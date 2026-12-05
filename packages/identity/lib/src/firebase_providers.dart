import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../planext4u_identity.dart';

final class FirebaseEmailProvider
    implements EmailIdentityProvider, PasswordRecoveryProvider {
  const FirebaseEmailProvider(this._auth);
  final FirebaseAuth _auth;

  @override
  Future<ProviderAssertion> authenticate({
    required String email,
    required String secret,
  }) async => _assertion(
    (await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: secret,
    )).user,
  );

  Future<void> register({required String email, required String secret}) async {
    await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: secret,
    );
  }

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _auth.sendPasswordResetEmail(email: email.trim());
}

final class FirebasePhoneProvider implements AutomaticPhoneOtpProvider {
  FirebasePhoneProvider(this._auth, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final FirebaseAuth _auth;
  final DateTime Function() _clock;
  final Map<String, _PhoneChallenge> _challenges = {};
  final Set<String> _verifying = {};
  int _sequence = 0;

  @override
  bool isAutomaticallyVerified(String id) =>
      _challenges[id]?.assertion != null &&
      _clock().isBefore(_challenges[id]!.expiresAt);

  @override
  Future<String> requestCode({required String phoneNumber}) async {
    if (!PhoneOtpPolicy.isValidPhoneNumber(phoneNumber)) {
      throw const FormatException('The phone number is invalid.');
    }
    _challenges.removeWhere((_, c) => !_clock().isBefore(c.expiresAt));
    final id = 'phone-${_clock().microsecondsSinceEpoch}-${_sequence++}';
    final result = Completer<String>();
    final entry = _PhoneChallenge(_clock().add(const Duration(minutes: 5)));
    var abandoned = false;
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber.trim(),
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          // Once a manual challenge has been returned, keep that path stable.
          // A late callback must not start an unrelated Firebase sign-in.
          if (abandoned || result.isCompleted) return;
          try {
            final assertion = await _assertion(
              (await _auth.signInWithCredential(credential)).user,
            );
            if (abandoned || result.isCompleted) return;
            entry.assertion = assertion;
            _challenges[id] = entry;
            result.complete(id);
          } catch (error, stack) {
            if (!abandoned && !result.isCompleted) {
              result.completeError(error, stack);
            }
          }
        },
        verificationFailed: (error) {
          if (!abandoned && !result.isCompleted) result.completeError(error);
        },
        codeSent: (verificationId, _) {
          if (abandoned || result.isCompleted) return;
          entry.verificationId = verificationId;
          _challenges[id] = entry;
          result.complete(id);
        },
        codeAutoRetrievalTimeout: (_) {
          if (!abandoned && !result.isCompleted) {
            result.completeError(
              TimeoutException('The verification code timed out.'),
            );
          }
        },
      );
      return await result.future.timeout(const Duration(seconds: 75));
    } catch (_) {
      abandoned = true;
      _challenges.remove(id);
      rethrow;
    }
  }

  @override
  Future<ProviderAssertion> verifyCode({
    required String challengeId,
    required String code,
  }) async {
    final entry = _challenges[challengeId];
    if (entry == null || !_clock().isBefore(entry.expiresAt)) {
      _challenges.remove(challengeId);
      throw const FormatException('The phone verification has expired.');
    }
    if (!_verifying.add(challengeId)) {
      throw StateError('Verification is already in progress.');
    }
    try {
      final automatic = entry.assertion;
      if (automatic != null) {
        _challenges.remove(challengeId);
        return automatic;
      }
      if (!PhoneOtpPolicy.isValidCode(code)) {
        throw const FormatException('The verification code is invalid.');
      }
      final credential = PhoneAuthProvider.credential(
        verificationId: entry.verificationId!,
        smsCode: code.trim(),
      );
      final assertion = await _assertion(
        (await _auth.signInWithCredential(credential)).user,
      );
      _challenges.remove(challengeId);
      return assertion;
    } on FirebaseAuthException catch (error) {
      if (const {
        'session-expired',
        'invalid-verification-id',
        'too-many-requests',
      }.contains(error.code)) {
        _challenges.remove(challengeId);
      }
      // An incorrect code is retryable without sending another SMS.
      rethrow;
    } finally {
      _verifying.remove(challengeId);
    }
  }
}

final class _PhoneChallenge {
  _PhoneChallenge(this.expiresAt);
  final DateTime expiresAt;
  String? verificationId;
  ProviderAssertion? assertion;
}

final class FirebaseOAuthProvider implements OAuthIdentityProvider {
  FirebaseOAuthProvider(this._auth);
  final FirebaseAuth _auth;
  static Future<void>? _googleInitialization;

  @override
  Future<ProviderAssertion> authenticate(OAuthVendor vendor) async {
    final result = switch (vendor) {
      OAuthVendor.google => await _google(),
      OAuthVendor.apple => await _auth.signInWithProvider(AppleAuthProvider()),
    };
    return _assertion(result.user);
  }

  Future<UserCredential> _google() async {
    final google = GoogleSignIn.instance;
    final initialization = _googleInitialization ??= google.initialize();
    try {
      await initialization;
    } catch (_) {
      if (identical(_googleInitialization, initialization)) {
        _googleInitialization = null;
      }
      rethrow;
    }
    final account = await google.authenticate();
    final token = account.authentication.idToken;
    if (token == null || token.isEmpty) {
      throw const FormatException('Google did not return an identity token.');
    }
    return _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: token),
    );
  }
}

Future<ProviderAssertion> _assertion(User? user) async {
  final token = await user?.getIdToken(true);
  if (token == null || token.length < 8) {
    throw const FormatException('Firebase token is unavailable.');
  }
  return ProviderAssertion(
    provider: IdentityProviderKind.firebase,
    token: token,
  );
}
