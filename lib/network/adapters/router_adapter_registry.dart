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
    final normalizedFirmware = registration.firmwareIdentifiers
        .map(_normalize)
        .where((identifier) => identifier.isNotEmpty)
        .toSet();
    if (registration.vendor.trim().isEmpty ||
        registration.model.trim().isEmpty ||
        normalizedFirmware.isEmpty ||
        normalizedFirmware.length != registration.firmwareIdentifiers.length) {
      throw ArgumentError(
        'يجب تحديد الشركة والموديل وإصدارات Firmware المدعومة صراحةً.',
      );
    }
    final key = registration.key;
    if (_registrations.containsKey(key)) {
      throw StateError('يوجد موصل مسجل مسبقاً لهذا الموديل.');
    }
    _registrations[key] = RouterAdapterRegistration(
      vendor: registration.vendor.trim(),
      model: registration.model.trim(),
      firmwareIdentifiers: Set.unmodifiable(normalizedFirmware),
      create: registration.create,
    );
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
    if (deviceId.trim().isEmpty) {
      return const RouterAdapterResolution.unsupported(
        'معرّف جهاز الراوتر فارغ؛ لا يمكن إنشاء موصل مرتبط بجهاز محدد.',
      );
    }
    final adapter = registration.create(deviceId: deviceId);
    if (_normalize(adapter.vendor) != _normalize(registration.vendor)) {
      return const RouterAdapterResolution.unsupported(
        'الموصل الذي تم إنشاؤه يعلن شركة مختلفة عن الشركة المسجلة.',
      );
    }
    if (adapter.deviceId != deviceId) {
      return const RouterAdapterResolution.unsupported(
        'الموصل الذي تم إنشاؤه لا يرتبط بمعرّف جهاز الراوتر المطلوب.',
      );
    }
    return RouterAdapterResolution.supported(adapter);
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
    } else {
      if (_normalize(adapter.vendor) != _normalize(registration.vendor)) {
        reasons.add('الشركة التي يعلنها الموصل لا تطابق الشركة المسجلة للموديل.');
      }
      if (!registration.firmwareIdentifiers
        .contains(_normalize(capabilities.firmware))) {
        reasons.add('إصدار Firmware غير مدعوم لهذا الموديل.');
      }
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
