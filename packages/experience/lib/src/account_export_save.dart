import 'dart:async';

import 'package:flutter/services.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

abstract interface class AccountExportSaver {
  Future<bool> save({
    required Uint8List bytes,
    required String fileName,
    required String sha256,
    required DateTime expiresAt,
    required Future<bool> Function() authorize,
  });
  Future<void> close();
}

/// User-initiated portable ZIP saving through the operating system. No URL,
/// bearer credential, persistent directory bookmark, or public storage access
/// is passed to native code. Native asks for fresh originating job/account
/// authority after the picker and before creating/writing a file.
final class PlatformAccountExportSaver implements AccountExportSaver {
  PlatformAccountExportSaver({required bool Function() isScopeActive})
    : _active = isScopeActive {
    if (!_registered) {
      _registered = true;
      _channel.setMethodCallHandler(_handle);
    }
  }
  static const channelName = 'net.planext4u/account_export_save';
  static const _channel = MethodChannel(channelName);
  static final _requests = <String, _SaveRequest>{};
  static bool _registered = false;
  final bool Function() _active;
  final _owned = <String, _SaveRequest>{};
  bool _closed = false;
  Future<void>? _closing;
  bool get _current {
    try {
      return !_closed && _active();
    } catch (_) {
      return false;
    }
  }

  static Future<Object?> _handle(MethodCall call) async {
    if (call.method != 'authorize') throw MissingPluginException();
    final data = call.arguments;
    if (data is! Map || data['request_id'] is! String) return false;
    final id = data['request_id']! as String, request = _requests[id];
    if (request == null || !request.owner._current) return false;
    try {
      final valid = await request.authorize();
      return valid &&
          request.owner._current &&
          identical(_requests[id], request);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> save({
    required Uint8List bytes,
    required String fileName,
    required String sha256,
    required DateTime expiresAt,
    required Future<bool> Function() authorize,
  }) async {
    if (!_current) throw _sessionChanged;
    if (bytes.isEmpty ||
        bytes.length > 32 << 20 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256) ||
        !RegExp(
          r'^[A-Za-z0-9][A-Za-z0-9._ -]{0,123}\.zip$',
        ).hasMatch(fileName) ||
        fileName.contains('..') ||
        !expiresAt.isUtc) {
      throw const FormatException('Export save is invalid.');
    }
    if (_owned.isNotEmpty) {
      throw const FormatException('An export save is already in progress.');
    }
    final id = IdempotencyKey.generate();
    final pending = _SaveRequest(this, authorize);
    _requests[id] = pending;
    _owned[id] = pending;
    var nativeReturned = false;
    try {
      final native = _channel
          .invokeMethod<bool>('save', {
            'request_id': id,
            'bytes': bytes,
            'byte_length': bytes.length,
            'sha256': sha256,
            'file_name': fileName,
            'expires_at_ms': expiresAt.millisecondsSinceEpoch,
          })
          .then((value) {
            nativeReturned = true;
            return value == true;
          });
      final saved = await Future.any([
        native,
        pending.cancelled.future.then((_) => false),
      ]);
      if (!_current) throw _sessionChanged;
      return saved;
    } finally {
      if (identical(_requests[id], pending)) _requests.remove(id);
      _owned.remove(id);
      if (!nativeReturned && !_closed) {
        await _channel.invokeMethod<void>('cancel', {'request_id': id});
      }
    }
  }

  @override
  Future<void> close() {
    _closed = true;
    final prior = _closing;
    if (prior != null) return prior;
    final ids = _owned.keys.toList(growable: false);
    for (final id in ids) {
      final request = _owned[id]!;
      if (identical(_requests[id], request)) _requests.remove(id);
      if (!request.cancelled.isCompleted) request.cancelled.complete();
    }
    return _closing = Future.wait(
      ids.map(
        (id) => _channel.invokeMethod<void>('cancel', {'request_id': id}),
      ),
    ).then((_) {});
  }
}

final class _SaveRequest {
  _SaveRequest(this.owner, this.authorize);
  final PlatformAccountExportSaver owner;
  final Future<bool> Function() authorize;
  final cancelled = Completer<void>();
}

const _sessionChanged = ApiAuthenticationFailure(
  code: 'SESSION_CHANGED',
  message: 'Your session changed. Sign in again to continue.',
  correlationId: 'account-export-save',
);
