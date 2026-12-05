import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

import 'phase5.dart';
import 'account_exports.dart';
import 'account_exports_api.dart';
import 'account_export_save.dart';
import 'package:planext4u_storage/planext4u_storage.dart';

typedef AccountPrivacyControllerFactory =
    AccountPrivacyController Function({
      required ApiClient client,
      required String tenantId,
      required String country,
      required String identityId,
      required bool Function() isScopeActive,
    });

enum AccountPrivacyStatus { idle, submitting, ready, failure }

enum AccountSummaryNotice { generated, unavailable, signInRequired }

enum AccountDeletionNotice {
  statusUnavailable,
  scheduleUnconfirmed,
  cancellationUnconfirmed,
  scheduled,
  cancelled,
}

final class AccountPrivacyState {
  const AccountPrivacyState({
    this.status = AccountPrivacyStatus.idle,
    this.message,
    this.summaryNotice,
    this.deletionNotice,
    this.deletionRequest,
    this.deletionStatusLoaded = false,
  });

  final AccountPrivacyStatus status;
  final String? message;
  final AccountSummaryNotice? summaryNotice;
  final AccountDeletionNotice? deletionNotice;
  final AccountDeletionRequest? deletionRequest;
  final bool deletionStatusLoaded;
  bool get busy => status == AccountPrivacyStatus.submitting;
}

final class AccountPrivacyController extends ChangeNotifier {
  AccountPrivacyController(
    this._remote, {
    this.exports,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
  factory AccountPrivacyController.forAccount({
    required ApiClient client,
    required String tenantId,
    required String country,
    required String identityId,
    required bool Function() isScopeActive,
  }) => AccountPrivacyController(
    Phase5Api(client),
    exports: AccountExportController(
      remote: AccountExportApi(client),
      store: ScopedAccountExportStore.platform(
        tenantId: tenantId,
        country: country,
        identityId: identityId,
        isScopeActive: isScopeActive,
      ),
      saver: PlatformAccountExportSaver(isScopeActive: isScopeActive),
      isScopeActive: isScopeActive,
    ),
  );

  /// Owned by this account-lifetime controller; shared by all role entry points.
  final AccountExportController? exports;

  final AccountPrivacyRemote _remote;
  final DateTime Function() _clock;
  AccountPrivacyState _state = const AccountPrivacyState();
  bool _disposed = false;
  AccountPrivacyState get state => _state;
  bool get isDisposed => _disposed;
  bool get supportsDeletionLifecycle =>
      _remote is AccountDeletionLifecycleRemote;

  Future<void> loadDeletionStatus() async {
    final remote = _remote;
    if (_disposed || _state.busy || remote is! AccountDeletionLifecycleRemote) {
      return;
    }
    _update(AccountPrivacyStatus.submitting);
    try {
      final result = await (remote as AccountDeletionLifecycleRemote)
          .currentAccountDeletion();
      if (_disposed) return;
      _set(
        AccountPrivacyState(
          status: AccountPrivacyStatus.ready,
          deletionRequest: result,
          deletionStatusLoaded: true,
        ),
      );
    } catch (error) {
      _deletionUnconfirmed(
        error,
        'Your deletion status could not be checked. Try again.',
        AccountDeletionNotice.statusUnavailable,
      );
    }
  }

  Future<AccountDataExport?> exportAccountData() async {
    if (_disposed || _state.busy) return null;
    _update(AccountPrivacyStatus.submitting);
    try {
      final result = await _remote.exportAccountData();
      if (_disposed) return null;
      _summaryResult(
        AccountPrivacyStatus.ready,
        AccountSummaryNotice.generated,
        'Account data summary generated.',
      );
      return result;
    } catch (error) {
      final authenticationRequired =
          error is ApiAuthenticationFailure ||
          (error is ApiFailure && error.statusCode == 401);
      _summaryResult(
        AccountPrivacyStatus.failure,
        authenticationRequired
            ? AccountSummaryNotice.signInRequired
            : AccountSummaryNotice.unavailable,
        authenticationRequired
            ? 'Sign in again to view your account summary.'
            : 'Your account summary could not be generated. Try again.',
      );
      return null;
    }
  }

  bool get canRequestDeletion =>
      !_disposed &&
      !_state.busy &&
      (!supportsDeletionLifecycle || _state.deletionStatusLoaded) &&
      (_state.deletionRequest == null ||
          _state.deletionRequest?.status == 'CANCELLED');

  bool get canCancelDeletion {
    final request = _state.deletionRequest;
    return !_disposed &&
        !_state.busy &&
        supportsDeletionLifecycle &&
        _state.deletionStatusLoaded &&
        request != null &&
        request.status == 'SCHEDULED' &&
        _clock().isBefore(request.effectiveAt);
  }

  Future<AccountDeletionRequest?> requestAccountDeletion(String reason) async {
    if (!canRequestDeletion) return null;
    _update(AccountPrivacyStatus.submitting);
    try {
      final result = await _remote.requestAccountDeletion(reason.trim());
      if (_disposed) return null;
      _set(
        AccountPrivacyState(
          status: AccountPrivacyStatus.ready,
          message: 'Account deletion scheduled.',
          deletionNotice: AccountDeletionNotice.scheduled,
          deletionRequest: result,
          deletionStatusLoaded: true,
        ),
      );
      return result;
    } catch (error) {
      _deletionUnconfirmed(
        error,
        'The deletion request could not be confirmed. Refresh the status before trying again.',
        AccountDeletionNotice.scheduleUnconfirmed,
      );
      return null;
    }
  }

  Future<AccountDeletionRequest?> cancelAccountDeletion(
    String requestId,
  ) async {
    final remote = _remote;
    if (!canCancelDeletion || _state.deletionRequest?.id != requestId) {
      return null;
    }
    _update(AccountPrivacyStatus.submitting);
    try {
      final result = await (remote as AccountDeletionLifecycleRemote)
          .cancelAccountDeletion(requestId);
      if (_disposed) return null;
      if (result.id != requestId || result.status != 'CANCELLED') {
        throw const FormatException('Cancellation was not confirmed.');
      }
      _set(
        AccountPrivacyState(
          status: AccountPrivacyStatus.ready,
          message: 'Account deletion cancelled.',
          deletionNotice: AccountDeletionNotice.cancelled,
          deletionRequest: result,
          deletionStatusLoaded: true,
        ),
      );
      return result;
    } catch (error) {
      _deletionUnconfirmed(
        error,
        'Cancellation could not be confirmed. Refresh the status before trying again.',
        AccountDeletionNotice.cancellationUnconfirmed,
      );
      return null;
    }
  }

  void clearMessage() {
    if (_state.message == null || _disposed) return;
    _update(AccountPrivacyStatus.idle);
  }

  void _update(AccountPrivacyStatus status, [String? message]) => _set(
    AccountPrivacyState(
      status: status,
      message: message,
      deletionRequest: _state.deletionRequest,
      deletionStatusLoaded: _state.deletionStatusLoaded,
    ),
  );
  void _summaryResult(
    AccountPrivacyStatus status,
    AccountSummaryNotice notice,
    String message,
  ) => _set(
    AccountPrivacyState(
      status: status,
      message: message,
      summaryNotice: notice,
      deletionRequest: _state.deletionRequest,
      deletionStatusLoaded: _state.deletionStatusLoaded,
    ),
  );

  void _deletionUnconfirmed(
    Object error,
    String fallback,
    AccountDeletionNotice notice,
  ) {
    _set(
      AccountPrivacyState(
        status: AccountPrivacyStatus.failure,
        message: error is ApiFailure ? error.message : fallback,
        deletionNotice: notice,
        deletionRequest: _state.deletionRequest,
      ),
    );
  }

  void _set(AccountPrivacyState value) {
    if (_disposed) return;
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    exports?.dispose();
    super.dispose();
  }
}
