import 'package:flutter_test/flutter_test.dart';
import 'package:naeemsoft_network/network/adapters/router_adapter_registry.dart';
import 'package:naeemsoft_network/network/adapters/router_voucher_adapter.dart';
import 'package:naeemsoft_network/network/adapters/network_device_adapter.dart';

class _FakeRouterAdapter implements RouterVoucherAdapter {
  _FakeRouterAdapter({this.firmware = '1.2.3', this.vendorName = 'Example'});

  final String firmware;
  final String vendorName;
  @override
  String get vendor => vendorName;
  @override
  String get deviceId => 'router-1';
  @override
  Future<DeviceHealth> readHealth() async => DeviceHealth(
        reachable: true,
        checkedAt: DateTime.utc(2026),
      );
  @override
  Future<List<ActiveCustomerSession>> readActiveSessions() async => [];
  @override
  Future<DisconnectResult> disconnectSession(String sessionId) async =>
      const DisconnectResult(confirmed: false);
  @override
  Future<RouterCapabilities> readCapabilities() async =>
      RouterCapabilities(
        hotspot: true,
        pppoe: false,
        createCredentials: true,
        disableCredentials: true,
        readUsageCounters: true,
        firmware: firmware,
      );
  @override
  Future<VoucherProvisionResult> provisionVoucher({
    required String username,
    required String password,
    required String authenticationMethod,
    required int dataLimitBytes,
    required int usageTimeSeconds,
    required int validityDays,
  }) async => const VoucherProvisionResult(confirmed: false);
  @override
  Future<VoucherEnforcementResult> disableVoucher({
    required String routerVoucherId,
    required String reason,
  }) async => const VoucherEnforcementResult(confirmed: false);
  @override
  Future<VoucherUsageSnapshot> readVoucherUsage({
    required String routerVoucherId,
  }) async => VoucherUsageSnapshot(
        downloadBytes: 0,
        uploadBytes: 0,
        remainingBytes: 100,
        remainingSeconds: 60,
        observedAt: DateTime.utc(2026),
      );

}


void main() {
  test('unknown model is not silently assigned a generic driver', () {
    final registry = RouterAdapterRegistry();
    final result = registry.resolve(
      vendor: 'Unknown',
      model: 'X1',
      deviceId: 'router-1',
    );
    expect(result.supported, isFalse);
    expect(result.adapter, isNull);
    expect(result.reason, isNotEmpty);
  });

  test('registered model resolves its explicit adapter', () {
    final registry = RouterAdapterRegistry(
      registrations: [
        RouterAdapterRegistration(
          vendor: 'Example',
          model: 'Model A',
          firmwareIdentifiers: {'1.2.3'},
          create: ({required deviceId}) => _FakeRouterAdapter(),
        ),
      ],
    );
    final result = registry.resolve(
      vendor: ' example ',
      model: 'MODEL A',
      deviceId: 'router-1',
    );
    expect(result.supported, isTrue);
    expect(result.adapter, isA<_FakeRouterAdapter>());
  });

  test('firmware and requested authentication capabilities are enforced', () async {
    final registry = RouterAdapterRegistry(
      registrations: [
        RouterAdapterRegistration(
          vendor: 'Example',
          model: 'Model A',
          firmwareIdentifiers: {'1.2.3'},
          create: ({required deviceId}) => _FakeRouterAdapter(),
        ),
      ],
    );
    final adapter = _FakeRouterAdapter();
    final hotspot = await registry.assessRegistered(
      adapter: adapter,
      vendor: 'Example',
      model: 'Model A',
      authenticationMethod: 'hotspot',
    );
    final both = await registry.assessRegistered(
      adapter: adapter,
      vendor: 'Example',
      model: 'Model A',
      authenticationMethod: 'both',
    );
    expect(hotspot.compatible, isTrue);
    expect(both.compatible, isFalse);
    expect(both.reasons, contains('يلزم دعم Hotspot وPPPoE معاً.'));
  });

  test('firmware identifiers are matched without case sensitivity', () async {
    final registry = RouterAdapterRegistry(
      registrations: [
        RouterAdapterRegistration(
          vendor: 'Example',
          model: 'Model A',
          firmwareIdentifiers: {'V1.2.3'},
          create: ({required deviceId}) => _FakeRouterAdapter(),
        ),
      ],
    );
    final assessment = await registry.assessRegistered(
      adapter: _FakeRouterAdapter(firmware: 'v1.2.3'),
      vendor: 'EXAMPLE',
      model: 'model a',
      authenticationMethod: 'hotspot',
    );
    expect(assessment.compatible, isTrue);
  });

  test('registered model rejects an adapter claiming a different vendor', () async {
    final registry = RouterAdapterRegistry(
      registrations: [
        RouterAdapterRegistration(
          vendor: 'Example',
          model: 'Model A',
          firmwareIdentifiers: {'1.2.3'},
          create: ({required deviceId}) => _FakeRouterAdapter(),
        ),
      ],
    );
    final assessment = await registry.assessRegistered(
      adapter: _FakeRouterAdapter(vendorName: 'OtherVendor'),
      vendor: 'Example',
      model: 'Model A',
      authenticationMethod: 'hotspot',
    );
    expect(assessment.compatible, isFalse);
    expect(
      assessment.reasons,
      contains('الشركة التي يعلنها الموصل لا تطابق الشركة المسجلة للموديل.'),
    );
  });

  test('registration rejects blank firmware identifiers', () {
    expect(
      () => RouterAdapterRegistry(
        registrations: [
          RouterAdapterRegistration(
            vendor: 'Example',
            model: 'Model A',
            firmwareIdentifiers: {'   '},
            create: ({required deviceId}) => _FakeRouterAdapter(),
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
}
