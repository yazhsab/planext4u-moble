import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_identity/firebase_identity.dart';

void main() {
  test(
    'incorrect OTP can retry without requesting another SMS; success consumes challenge',
    () async {
      final auth = _Auth();
      final provider = FirebasePhoneProvider(auth);
      final challenge = await provider.requestCode(phoneNumber: '+16505553434');
      auth.fail = true;
      await expectLater(
        provider.verifyCode(challengeId: challenge, code: '000000'),
        throwsA(isA<FirebaseAuthException>()),
      );
      auth.fail = false;
      final assertion = await provider.verifyCode(
        challengeId: challenge,
        code: '123456',
      );
      expect(assertion.token, 'verified-firebase-token');
      expect(auth.requests, 1);
      await expectLater(
        provider.verifyCode(challengeId: challenge, code: '123456'),
        throwsFormatException,
      );
    },
  );

  test('expired challenges cannot authenticate', () async {
    var now = DateTime.utc(2026, 11, 12);
    final auth = _Auth();
    final provider = FirebasePhoneProvider(auth, clock: () => now);
    final challenge = await provider.requestCode(phoneNumber: '+16505553434');
    now = now.add(const Duration(minutes: 6));
    await expectLater(
      provider.verifyCode(challengeId: challenge, code: '123456'),
      throwsFormatException,
    );
    expect(auth.signIns, 0);
  });

  test('automatic verification needs no manually invented OTP', () async {
    final auth = _Auth()..automatic = true;
    final provider = FirebasePhoneProvider(auth);
    final challenge = await provider.requestCode(phoneNumber: '+16505553434');
    expect(provider.isAutomaticallyVerified(challenge), isTrue);
    expect(
      (await provider.verifyCode(challengeId: challenge, code: '')).token,
      'verified-firebase-token',
    );
    expect(auth.signIns, 1);
  });
}

class _Auth implements FirebaseAuth {
  bool fail = false, automatic = false;
  int requests = 0, signIns = 0;
  @override
  Future<void> verifyPhoneNumber({
    String? phoneNumber,
    PhoneMultiFactorInfo? multiFactorInfo,
    required PhoneVerificationCompleted verificationCompleted,
    required PhoneVerificationFailed verificationFailed,
    required PhoneCodeSent codeSent,
    required PhoneCodeAutoRetrievalTimeout codeAutoRetrievalTimeout,
    String? autoRetrievedSmsCodeForTesting,
    Duration timeout = const Duration(seconds: 30),
    int? forceResendingToken,
    MultiFactorSession? multiFactorSession,
  }) async {
    requests++;
    if (automatic) {
      verificationCompleted(
        PhoneAuthProvider.credential(
          verificationId: 'provider-verification',
          smsCode: '123456',
        ),
      );
    } else {
      codeSent('provider-verification', null);
    }
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    signIns++;
    if (fail) throw FirebaseAuthException(code: 'invalid-verification-code');
    return _Credential();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Credential implements UserCredential {
  @override
  User get user => _User();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User implements User {
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      'verified-firebase-token';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
