import 'package:flutter/foundation.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';

final class CustomerDeliveryCode {
  const CustomerDeliveryCode({
    required this.taskId,
    required this.orderId,
    required this.revision,
    required this.state,
    required this.expiresAt,
    this.code,
  });
  factory CustomerDeliveryCode.fromJson(Object? value) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Delivery code is unavailable.');
    }
    final task = value['task_id'],
        order = value['order_id'],
        revision = value['revision'],
        state = value['state'],
        code = value['code'],
        expiry = value['expires_at'];
    final expires = expiry is String ? DateTime.tryParse(expiry) : null;
    if (task is! String ||
        task.isEmpty ||
        order is! String ||
        order.isEmpty ||
        revision is! int ||
        revision < 1 ||
        !const ['READY', 'EXPIRED', 'LOCKED'].contains(state) ||
        expires == null ||
        state == 'READY' &&
            (code is! String || !RegExp(r'^\d{6}$').hasMatch(code)) ||
        state != 'READY' && code != null) {
      throw const FormatException('Delivery code authority is incomplete.');
    }
    return CustomerDeliveryCode(
      taskId: task,
      orderId: order,
      revision: revision,
      state: state as String,
      expiresAt: expires,
      code: code as String?,
    );
  }
  final String taskId, orderId, state;
  final int revision;
  final DateTime expiresAt;
  final String? code;
}

abstract interface class DeliveryCodesRemote {
  Future<List<CustomerDeliveryCode>> deliveryCodes(String orderId);
  Future<void> reissueDeliveryCode(
    String orderId,
    String taskId,
    int expectedRevision, {
    required String idempotencyKey,
  });
}

final class DeliveryCodesApi implements DeliveryCodesRemote {
  const DeliveryCodesApi(this._client);
  final ApiClient _client;
  @override
  Future<List<CustomerDeliveryCode>> deliveryCodes(String orderId) async =>
      (await _client.send(
        ApiRequest.get(
          operation: 'transaction.get_delivery_codes',
          path: '/v1/orders/${Uri.encodeComponent(orderId)}/delivery-codes',
        ),
        (value) {
          if (value is! Map<String, Object?> ||
              value['items'] is! List<Object?>) {
            throw const FormatException('Delivery codes are unavailable.');
          }
          final codes = (value['items']! as List<Object?>)
              .map(CustomerDeliveryCode.fromJson)
              .toList(growable: false);
          if (codes.any((c) => c.orderId != orderId) ||
              codes.map((c) => c.taskId).toSet().length != codes.length) {
            throw const FormatException('Delivery code scope changed.');
          }
          return codes;
        },
      )).value;
  @override
  Future<void> reissueDeliveryCode(
    String orderId,
    String taskId,
    int expectedRevision, {
    required String idempotencyKey,
  }) async {
    await _client.send(
      ApiRequest.command(
        operation: 'transaction.reissue_delivery_code',
        method: 'POST',
        path:
            '/v1/orders/${Uri.encodeComponent(orderId)}/delivery-codes/${Uri.encodeComponent(taskId)}/reissue',
        body: {'expected_revision': expectedRevision},
        idempotencyKey: idempotencyKey,
      ),
      (value) {
        if (value is! Map<String, Object?> ||
            value['task_id'] != taskId ||
            value['revision'] is! int ||
            (value['revision']! as int) <= expectedRevision ||
            value['expires_at'] is! String ||
            DateTime.tryParse(value['expires_at']! as String) == null) {
          throw const FormatException('New delivery code was not confirmed.');
        }
        return true;
      },
    );
  }
}

final class CustomerDeliveryCodesController extends ChangeNotifier {
  CustomerDeliveryCodesController({
    required this.remote,
    required this.orderId,
  });
  final DeliveryCodesRemote remote;
  final String orderId;
  List<CustomerDeliveryCode> items = const [];
  bool busy = false, revealed = false, _disposed = false;
  String? message;
  int _generation = 0;
  final Map<String, String> _requestKeys = {};
  void hide() {
    _generation++;
    items = const [];
    revealed = false;
    busy = false;
    message = null;
    _notify();
  }

  Future<void> reveal() async {
    if (busy || _disposed) return;
    final generation = ++_generation;
    busy = true;
    items = const [];
    message = null;
    revealed = false;
    _notify();
    try {
      final values = await remote.deliveryCodes(orderId);
      if (_disposed || generation != _generation) return;
      if (values.any((c) => c.orderId != orderId) ||
          values.map((c) => c.taskId).toSet().length != values.length) {
        throw const FormatException('Delivery code scope changed.');
      }
      items = List.unmodifiable(values);
      revealed = true;
    } catch (_) {
      if (!_disposed && generation == _generation) {
        message = 'Delivery codes could not be verified. Check again.';
      }
    } finally {
      if (!_disposed && generation == _generation) {
        busy = false;
        _notify();
      }
    }
  }

  Future<void> reissue(CustomerDeliveryCode item) async {
    if (busy ||
        _disposed ||
        !items.any(
          (c) => c.taskId == item.taskId && c.revision == item.revision,
        )) {
      return;
    }
    final generation = ++_generation;
    busy = true;
    items = const [];
    revealed = false;
    message = null;
    _notify();
    final terms = '${item.taskId}:${item.revision}';
    final key = _requestKeys.putIfAbsent(terms, IdempotencyKey.generate);
    try {
      await remote.reissueDeliveryCode(
        orderId,
        item.taskId,
        item.revision,
        idempotencyKey: key,
      );
      if (_disposed || generation != _generation) return;
      busy = false;
      await reveal();
    } catch (_) {
      if (!_disposed && generation == _generation) {
        busy = false;
        message =
            'The code request was not confirmed. Check the current code before trying again.';
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    items = const [];
    _requestKeys.clear();
    super.dispose();
  }
}
