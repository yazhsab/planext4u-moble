import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:planext4u_api_client/planext4u_api_client.dart';
import 'package:planext4u_experience/planext4u_experience.dart';

void main() {
  test(
    'signed Vendor handoff recovers the exact committed carrier receipt',
    () async {
      final path = Platform.environment['P4U_VENDOR_CARRIER_MOBILE_FIXTURE'];
      if (path == null) {
        throw StateError('An isolated signed carrier fixture is required.');
      }
      final fixture =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      final transport = _ObservedTransport();
      addTearDown(transport.delegate.close);
      final api = VendorOperationsApi(
        ApiClient(
          baseUrl: Uri.parse(fixture['url'] as String),
          transport: transport,
          authSession: _FixtureSession(fixture['token'] as String),
          retryBudget: const ApiRetryBudget(maxAttempts: 1),
        ),
      );
      final remote = _CarrierWorkspace(api);
      final controller = VendorOperationsController(remote);
      addTearDown(controller.dispose);
      await controller.loadAll();
      expect(controller.state.queueStatus, OperationsStatus.ready);
      final item = controller.state.work.single;
      expect(item.id, fixture['order_id']);
      expect(item.carrierShipping, isTrue);
      final reviewed = (await controller.carrierHandoff(item))!;
      expect(reviewed.approvalId, fixture['approval_id']);
      expect(reviewed.isBound, isFalse);

      // The real owner commits the first POST; the fixture substitutes a 503.
      // Recovery must read the signed route instead of submitting another write.
      final confirmed = await controller.confirmCarrierHandoff(item, reviewed);
      expect(confirmed.isBound, isTrue);
      expect(confirmed.approvalId, reviewed.approvalId);
      expect(confirmed.expiresAt, reviewed.expiresAt);
      expect(transport.commands, hasLength(1));
      final command = transport.commands.single;
      expect(
        command.headers['Idempotency-Key'],
        'carrier-${reviewed.approvalId}',
      );
      expect(command.headers['If-Match'], '"${item.revision}"');
      expect(jsonDecode(utf8.decode(command.body!)), {
        'approval_id': reviewed.approvalId,
        if (item.shipmentId.isNotEmpty) 'shipment_id': item.shipmentId,
      });

      final fresh = VendorOperationsController(_CarrierWorkspace(api));
      addTearDown(fresh.dispose);
      await fresh.loadAll();
      final recovered = (await fresh.carrierHandoff(fresh.state.work.single))!;
      expect(recovered.bindingId, confirmed.bindingId);
      expect(recovered.boundAt, confirmed.boundAt);
      expect(recovered.expiresAt, reviewed.expiresAt);
      expect(transport.commands, hasLength(1));
    },
  );
}

final class _FixtureSession implements ApiAuthSession {
  const _FixtureSession(this.token);
  final String token;
  @override
  Future<String?> accessToken() async => token;
  @override
  Future<bool> refresh() async => false;
}

final class _ObservedTransport implements ApiTransport {
  final delegate = IoApiTransport();
  final commands = <TransportRequest>[];
  @override
  Future<TransportResponse> send(
    TransportRequest request, {
    required Duration timeout,
    required ApiCancellationToken cancellationToken,
  }) {
    if (request.method == 'POST') commands.add(request);
    return delegate.send(
      request,
      timeout: timeout,
      cancellationToken: cancellationToken,
    );
  }
}

// Only workspace presentation is synthetic. Queue reads, approval discovery,
// binding and recovery all use the actual signed Gateway and owner database.
final class _CarrierWorkspace
    implements VendorOperationsRemote, VendorCarrierHandoffRemote {
  const _CarrierWorkspace(this.api);
  final VendorOperationsApi api;
  @override
  Future<VendorApplication> application() async => const VendorApplication(
    id: 'synthetic-carrier-workspace',
    revision: 1,
    status: 'APPROVED',
    businessName: 'Synthetic carrier workspace',
    documents: [],
    zoneCount: 1,
    bankStatus: 'VERIFIED',
    verified: true,
    allowedActions: {},
  );
  @override
  Future<Map<String, Object?>> dashboard() async => {};
  @override
  Future<List<VendorCatalogItem>> catalog() async => [];
  @override
  Future<List<VendorWorkItem>> work() => api.work();
  @override
  Future<VendorCarrierHandoff?> carrierHandoff(VendorWorkItem item) =>
      api.carrierHandoff(item);
  @override
  Future<VendorCarrierHandoff> bindCarrier(
    VendorWorkItem item,
    VendorCarrierHandoff handoff,
  ) => api.bindCarrier(item, handoff);
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('This fixture only exercises carrier shipping.');
}
