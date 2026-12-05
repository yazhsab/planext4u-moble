import 'dart:async';

import 'package:flutter/material.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:url_launcher/url_launcher.dart';

final class VerifiedOnboardingBankAccount {
  const VerifiedOnboardingBankAccount({
    required this.reference,
    required this.holderName,
    required this.last4,
    required this.ifsc,
  });
  final String reference, holderName, last4, ifsc;
  factory VerifiedOnboardingBankAccount.fromJson(Object? value) {
    final json = _object(value);
    final reference = _text(json, 'reference');
    final last4 = _text(json, 'last4');
    final ifsc = _text(json, 'ifsc');
    final name = _text(json, 'holder_name');
    if (!RegExp(r'^bankref_[a-f0-9]{32}$').hasMatch(reference) ||
        !RegExp(r'^[0-9]{4}$').hasMatch(last4) ||
        !RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc) ||
        name.trim().length < 2 ||
        name.length > 120) {
      throw const FormatException(
        'Bank verification returned invalid account metadata.',
      );
    }
    return VerifiedOnboardingBankAccount(
      reference: reference,
      holderName: name,
      last4: last4,
      ifsc: ifsc,
    );
  }
}

final class BankVerificationSession {
  const BankVerificationSession({
    required this.id,
    required this.status,
    required this.expectedHolderName,
    required this.expiresAt,
    this.continueUrl,
    this.account,
  });
  final String id, status, expectedHolderName;
  final DateTime expiresAt;
  final Uri? continueUrl;
  final VerifiedOnboardingBankAccount? account;
  factory BankVerificationSession.fromJson(Object? value) {
    final json = _object(value);
    final id = _text(json, 'id');
    final status = _text(json, 'status');
    final name = _text(json, 'expected_holder_name');
    final expiry = DateTime.tryParse(_text(json, 'expires_at'));
    final rawUrl = json['continue_url'];
    if (rawUrl != null && rawUrl is! String) {
      throw const FormatException('Invalid hosted verification link.');
    }
    final url = rawUrl == null ? null : Uri.tryParse(rawUrl as String);
    if (!RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(id) ||
        !const {
          'CREATING',
          'PENDING',
          'VERIFIED',
          'REJECTED',
          'EXPIRED',
        }.contains(status) ||
        expiry == null ||
        (rawUrl != null &&
            (url == null ||
                url.scheme != 'https' ||
                url.host.isEmpty ||
                url.userInfo.isNotEmpty ||
                url.hasFragment))) {
      throw const FormatException('Bank verification session is invalid.');
    }
    final account = json['account'] == null
        ? null
        : VerifiedOnboardingBankAccount.fromJson(json['account']);
    if ((status == 'VERIFIED') != (account != null)) {
      throw const FormatException('Bank verification evidence is incomplete.');
    }
    return BankVerificationSession(
      id: id,
      status: status,
      expectedHolderName: name,
      expiresAt: expiry,
      continueUrl: url,
      account: account,
    );
  }
}

abstract interface class BankVerificationRemote {
  Future<BankVerificationSession> start(String name, String idempotencyKey);
  Future<BankVerificationSession?> current();
  Future<BankVerificationSession> refresh(String id);
}

final class FranchiseBankAccess {
  const FranchiseBankAccess({
    required this.eligible,
    required this.bankVerificationAvailable,
  });
  final bool eligible, bankVerificationAvailable;
  factory FranchiseBankAccess.fromJson(Object? value) {
    final json = _object(value);
    final eligible = json['eligible'],
        available = json['bank_verification_available'];
    if (eligible is! bool || available is! bool || available && !eligible) {
      throw const FormatException('Franchise bank eligibility is invalid.');
    }
    return FranchiseBankAccess(
      eligible: eligible,
      bankVerificationAvailable: available,
    );
  }
}

abstract interface class FranchiseBankRemote implements BankVerificationRemote {
  Future<FranchiseBankAccess> franchiseEligibility();
}

final class BankVerificationApi implements FranchiseBankRemote {
  BankVerificationApi(this._client, {required String role})
    : _prefix = '/v1/$role/bank-verifications' {
    if (!const {'vendor', 'rider', 'franchise'}.contains(role)) {
      throw const FormatException('Invalid onboarding role.');
    }
  }
  final ApiClient _client;
  final String _prefix;
  @override
  Future<FranchiseBankAccess> franchiseEligibility() async =>
      (await _client.send(
        ApiRequest.get(
          operation: 'bank_verification.franchise_eligibility',
          path: '/v1/franchise/eligibility',
        ),
        FranchiseBankAccess.fromJson,
      )).value;
  @override
  Future<BankVerificationSession> start(
    String name,
    String idempotencyKey,
  ) async => (await _client.send(
    ApiRequest.command(
      operation: 'bank_verification.start',
      method: 'POST',
      path: _prefix,
      body: {'holder_name': name.trim()},
      idempotencyKey: idempotencyKey,
    ),
    BankVerificationSession.fromJson,
  )).value;
  @override
  Future<BankVerificationSession?> current() async {
    try {
      return (await _client.send(
        ApiRequest.get(
          operation: 'bank_verification.current',
          path: '$_prefix/current',
        ),
        BankVerificationSession.fromJson,
      )).value;
    } on ApiFailure catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<BankVerificationSession> refresh(String id) async =>
      (await _client.send(
        ApiRequest.command(
          operation: 'bank_verification.refresh',
          method: 'POST',
          path: '$_prefix/$id/refresh',
          body: const <String, Object?>{},
        ),
        BankVerificationSession.fromJson,
      )).value;
}

final class BankVerificationController extends ChangeNotifier {
  BankVerificationController(this.remote);
  final BankVerificationRemote remote;
  BankVerificationSession? session;
  bool busy = false;
  bool _disposed = false;
  String? message;
  String? _startKey, _startName;
  Future<void> load() => _run(() async {
    session = await remote.current();
  });
  Future<void> start(String name) => _run(() async {
    if (name.trim().length < 2) {
      throw const FormatException('Enter the onboarding name first.');
    }
    if (_startName != name || _startKey == null) {
      _startName = name;
      _startKey = IdempotencyKey.generate();
    }
    session = await remote.start(name, _startKey!);
    _startKey = null;
  });
  Future<void> refresh() => _run(() async {
    final current = session;
    if (current == null) {
      session = await remote.current();
    } else {
      session = await remote.refresh(current.id);
    }
  });
  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      await action();
    } on ApiFailure catch (error) {
      message = error.message;
    } on FormatException {
      message =
          'Bank verification data is invalid. Check your onboarding name and retry.';
    } catch (_) {
      message = 'Bank verification could not be completed. Refresh or retry.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

typedef BankHostedLauncher = Future<bool> Function(Uri url);
Future<VerifiedOnboardingBankAccount?> showOnboardingBankVerification(
  BuildContext context, {
  required BankVerificationController controller,
  required String holderName,
  bool replacement = false,
  BankHostedLauncher? launcher,
}) => showDialog<VerifiedOnboardingBankAccount>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _BankDialog(
    controller: controller,
    holderName: holderName,
    replacement: replacement,
    launcher: launcher ?? _launchHosted,
  ),
);
Future<bool> _launchHosted(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

class _BankDialog extends StatefulWidget {
  const _BankDialog({
    required this.controller,
    required this.holderName,
    required this.replacement,
    required this.launcher,
  });
  final BankVerificationController controller;
  final String holderName;
  final bool replacement;
  final BankHostedLauncher launcher;
  @override
  State<_BankDialog> createState() => _BankDialogState();
}

class _BankDialogState extends State<_BankDialog> with WidgetsBindingObserver {
  String? _launchError;
  String? _existingVerifiedSession;
  bool _loaded = false;
  bool _launching = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_load());
      }
    });
  }

  Future<void> _load() async {
    await widget.controller.load();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      if (widget.replacement &&
          widget.controller.session?.status == 'VERIFIED') {
        _existingVerifiedSession = widget.controller.session!.id;
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.controller.session?.status == 'PENDING') {
      unawaited(widget.controller.refresh());
    }
  }

  Future<void> _open() async {
    final session = widget.controller.session;
    final url = session?.continueUrl;
    if (_launching ||
        session?.status != 'PENDING' ||
        url == null ||
        !session!.expiresAt.isAfter(DateTime.now().toUtc())) {
      return;
    }
    setState(() {
      _launching = true;
      _launchError = null;
    });
    try {
      if (!await widget.launcher(url) && mounted) {
        setState(
          () => _launchError =
              'Could not open verification. Retry or use another browser.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _launchError = 'Could not open verification. Retry.');
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final session = controller.session;
    final sameName =
        session?.expectedHolderName.trim().toUpperCase() ==
        widget.holderName.trim().toUpperCase();
    final account = session?.account;
    final approved =
        session?.status == 'VERIFIED' &&
        sameName &&
        account != null &&
        (!widget.replacement || session!.id != _existingVerifiedSession);
    final busy = controller.busy || _launching || !_loaded;
    return AlertDialog(
      title: Text(
        widget.replacement
            ? 'Verify a replacement bank account'
            : 'Verify your bank account',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Onboarding name: ${widget.holderName}'),
            const SizedBox(height: 12),
            const Text(
              'Bank details are entered on the verification provider’s secure page. Planext4u receives only the verification result and masked account information.',
            ),
            if (busy) const LinearProgressIndicator(),
            if (session != null)
              Text(
                'Status: ${session.status.replaceAll('_', ' ')}',
                key: const ValueKey('bank-verification-status'),
              ),
            if (session != null && !sameName)
              const Text(
                'This verification belongs to a different onboarding name. Start a new verification.',
              ),
            if (session?.status == 'REJECTED')
              const Text(
                'Verification was rejected or the account name did not match. Check your legal name and bank account before trying again.',
              ),
            if (session?.status == 'EXPIRED')
              const Text('The verification session expired. Start again.'),
            if (approved)
              Text(
                '${account.holderName} • ending ${account.last4} • ${account.ifsc}',
              ),
            if (controller.message != null)
              Semantics(liveRegion: true, child: Text(controller.message!)),
            if (_launchError != null)
              Semantics(liveRegion: true, child: Text(_launchError!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (!approved)
          TextButton(
            key: const ValueKey('bank-start'),
            onPressed: busy ? null : () => controller.start(widget.holderName),
            child: Text(
              session == null
                  ? 'Start verification'
                  : 'Start a new verification',
            ),
          ),
        if (sameName && session?.status == 'PENDING')
          TextButton(
            key: const ValueKey('bank-open-hosted'),
            onPressed: busy ? null : _open,
            child: const Text('Continue securely'),
          ),
        if (session != null)
          TextButton(
            key: const ValueKey('bank-refresh'),
            onPressed: busy ? null : controller.refresh,
            child: const Text('Check status'),
          ),
        if (approved)
          FilledButton(
            key: const ValueKey('bank-use-verified'),
            onPressed: busy ? null : () => Navigator.pop(context, account),
            child: const Text('Use verified account'),
          ),
      ],
    );
  }
}

Map<String, Object?> _object(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Invalid bank verification response.');
  }
  return value;
}

String _text(Map<String, Object?> value, String key) {
  final text = value[key];
  if (text is! String) {
    throw const FormatException('Invalid bank verification response.');
  }
  return text;
}
