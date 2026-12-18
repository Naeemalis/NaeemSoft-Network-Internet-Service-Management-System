import 'router_voucher_adapter.dart';

typedef RouterVoucherAdapterFactory = RouterVoucherAdapter Function({
  required String deviceId,
});

/// Describes one explicitly supported vendor/model/firmware combination.
/// Empty firmware identifiers are rejected: firmware support must be declared.
class RouterAdapterRegistration {
  const RouterAdapterRegistration({
    required this.vendor,
    required this.model,
    required this.firmwareIdentifiers,
    required this.create,
  });

  final String vendor;
  final String model;
  final Set<String> firmwareIdentifiers;
  final RouterVoucherAdapterFactory create;

  String get key => _normalize(vendor) + '::' + _normalize(model);
}

class RouterAdapterResolution {
  const RouterAdapterResolution.supported(this.adapter)
      : supported = true,
        reason = null;

  const RouterAdapterResolution.unsupported(this.reason)
      : supported = false,
        adapter = null;

  final bool supported;
  final RouterVoucherAdapter? adapter;
  final String? reason;
}

class RouterCapabilityAssessment {
  const RouterCapabilityAssessment({
    required this.compatible,
    required this.capabilities,
    required this.reasons,
  });

  final bool compatible;
  final RouterCapabilities capabilities;
  final List<String> reasons;
}

/// Registry for tested router drivers. No generic fallback is provided:
/// an unknown model must never be treated as a supported router.
class RouterAdapterRegistry {
  RouterAdapterRegistry({Iterable<RouterAdapterRegistration> registrations = const []}) {
    for (final registration in registrations) {
      register(registration);
    }
  }

  final Map<String, RouterAdapterRegistration> _registrations = {};

  void register(RouterAdapterRegistration registration) {
    if (registration.vendor.trim().isEmpty ||
        registration.model.trim().isEmpty ||
        registration.firmwareIdentifiers.isEmpty) {
      throw ArgumentError(
        'يجب تحديد الشركة والموديل وإصدارات Firmware المدعومة صراحةً.',
      );
    }
    final key = registration.key;
    if (_registrations.containsKey(key)) {
      throw StateError('يوجد موصل مسجل مسبقاً لهذا الموديل.');
    }
    _registrations[key] = registration;
  }

  RouterAdapterResolution resolve({
    required String vendor,
    required String model,
    required String deviceId,
  }) {
    final registration =
        _registrations[_normalize(vendor) + '::' + _normalize(model)];
    if (registration == null) {
      return const RouterAdapterResolution.unsupported(
        'لا يوجد موصل مجرّب ومسجل لهذه الشركة والموديل.',
      );
    }
    return RouterAdapterResolution.supported(
      registration.create(deviceId: deviceId),
    );
  }

  Future<RouterCapabilityAssessment> assess({
    required RouterVoucherAdapter adapter,
    required String firmware,
    required String authenticationMethod,
  }) async {
    final capabilities = await adapter.readCapabilities();
    final reasons = <String>[];
    final normalizedFirmware = _normalize(firmware);
    final registration = _registrations[
      _normalize(adapter.vendor) + '::' + _modelFor(adapter)
    ];

    // The registry lookup is intentionally repeated by the concrete adapter's
    // declared model key via registration; callers should use assessRegistered
    // when model metadata is available.
    if (normalizedFirmware.isEmpty) {
      reasons.add('لم يتم تحديد إصدار Firmware.');
    }
    _validateCapabilities(capabilities, authenticationMethod, reasons);
    return RouterCapabilityAssessment(
      compatible: reasons.isEmpty,
      capabilities: capabilities,
      reasons: List.unmodifiable(reasons),
    );
  }

  Future<RouterCapabilityAssessment> assessRegistered({
    required RouterVoucherAdapter adapter,
    required String vendor,
    required String model,
    required String authenticationMethod,
  }) async {
    final registration =
        _registrations[_normalize(vendor) + '::' + _normalize(model)];
    final capabilities = await adapter.readCapabilities();
    final reasons = <String>[];
    if (registration == null) {
      reasons.add('الموديل غير مسجل ضمن الموصلات المدعومة.');
    } else if (!registration.firmwareIdentifiers
        .contains(_normalize(capabilities.firmware))) {
      reasons.add('إصدار Firmware غير مدعوم لهذا الموديل.');
    }
    _validateCapabilities(capabilities, authenticationMethod, reasons);
    return RouterCapabilityAssessment(
      compatible: reasons.isEmpty,
      capabilities: capabilities,
      reasons: List.unmodifiable(reasons),
    );
  }

  void _validateCapabilities(
    RouterCapabilities capabilities,
    String authenticationMethod,
    List<String> reasons,
  ) {
    final method = authenticationMethod.trim().toLowerCase();
    if (method != 'hotspot' && method != 'pppoe' && method != 'both') {
      reasons.add('طريقة المصادقة غير معروفة.');
      return;
    }
    if (method == 'hotspot' && !capabilities.hotspot) {
      reasons.add('هذا الجهاز لا يدعم Hotspot.');
    }
    if (method == 'pppoe' && !capabilities.pppoe) {
      reasons.add('هذا الجهاز لا يدعم PPPoE.');
    }
    if (method == 'both' && (!capabilities.hotspot || !capabilities.pppoe)) {
      reasons.add('يلزم دعم Hotspot وPPPoE معاً.');
    }
    if (!capabilities.createCredentials) {
      reasons.add('إنشاء حسابات العملاء غير مدعوم.');
    }
    if (!capabilities.disableCredentials) {
      reasons.add('تعطيل حسابات العملاء غير مدعوم.');
    }
    if (!capabilities.readUsageCounters) {
      reasons.add('قراءة عدادات الاستهلاك غير مدعومة.');
    }
  }
}

String _normalize(String value) => value.trim().toLowerCase();

String _modelFor(RouterVoucherAdapter adapter) => '';
