import 'dart:convert';

import 'label_parser.dart';

/// One entry is one physical box, even when its label contains two IMEIs.
class DeviceBatch {
  final int expected;
  final bool imeiRequired;
  final Map<String, String> defaults;
  final List<DeviceLabel> items;
  DeviceBatch({
    required this.expected,
    this.imeiRequired = true,
    this.defaults = const {},
    List<DeviceLabel> initial = const [],
  }) : items = [...initial] {
    if (expected < 1 || expected > 40) {
      throw const FormatException('Receive 1–40 identified devices per batch.');
    }
  }
  String identity(DeviceLabel label) =>
      imeiRequired ? label.get('imei1') : label.get('serial');
  String? problem(DeviceLabel label, {int? replacing}) {
    String brand(String v) => v
        .toLowerCase()
        .replaceAll('motorola', 'moto')
        .replaceAll(RegExp('[^a-z0-9]'), '');
    final priorBrand = items
        .map((i) => i.get('brand'))
        .where((b) => b.isNotEmpty && b.toLowerCase() != 'generic')
        .firstOrNull;
    final expectedBrand = brand(
          (defaults['brand'] ?? '').isEmpty ||
                  (defaults['brand'] ?? '').toLowerCase() == 'generic'
              ? priorBrand ?? ''
              : defaults['brand']!,
        ),
        readBrand = brand(label.get('brand'));
    if (expectedBrand.isNotEmpty &&
        expectedBrand != 'generic' &&
        readBrand.isNotEmpty &&
        expectedBrand != readBrand) {
      return 'This box has a different brand. Receive one model per batch.';
    }
    String model(String v) => v
        .toLowerCase()
        .replaceAll('motorola', 'moto')
        .replaceFirst(
          RegExp(r'^(apple|samsung|nothing|vivo|oppo|realme|moto)\s+'),
          '',
        )
        .replaceAll(RegExp('[^a-z0-9]'), '');
    final expectedName = model(defaults['name'] ?? ''),
        readName = model(label.get('name'));
    if (expectedName.isNotEmpty &&
        readName.isNotEmpty &&
        label.get('name') != label.get('modelCode') &&
        expectedName != readName) {
      return 'This box names a different model. Receive one model per batch.';
    }
    final key = identity(label);
    if (imeiRequired && !RegExp(r'^\d{15}$').hasMatch(key)) {
      return 'Read or enter this box’s 15-digit IMEI 1.';
    }
    if (!imeiRequired && key.isEmpty) {
      return 'Read or enter this device’s serial number.';
    }
    for (final k in ['imei1', 'imei2']) {
      if (label.get(k).isNotEmpty &&
          !RegExp(r'^\d{15}$').hasMatch(label.get(k))) {
        return 'Check $k: use exactly 15 printed digits.';
      }
    }
    if (label.get('serial').length > 200) {
      return 'Serial number is too long. Read only this device’s printed serial.';
    }
    final codes = ['imei1', 'imei2', 'serial']
        .map(label.get)
        .where((s) => s.isNotEmpty)
        .map((s) => s.toUpperCase())
        .toList();
    if (codes.toSet().length != codes.length) {
      return 'The same identity is repeated on this device.';
    }
    for (var i = 0; i < items.length; i++) {
      if (i == replacing) continue;
      if (['imei1', 'imei2', 'serial']
          .map(items[i].get)
          .where((s) => s.isNotEmpty)
          .any((s) => codes.contains(s.toUpperCase()))) {
        return 'This identity is already in the batch. Scan the next box.';
      }
    }
    if (replacing == null && items.length >= expected) {
      return 'Target quantity reached. Review this batch before saving.';
    }
    return null;
  }

  DeviceLabel withDefaults(DeviceLabel label) => DeviceLabel(
    {
      ...defaults,
      if (((defaults['brand'] ?? '').isEmpty ||
              (defaults['brand'] ?? '').toLowerCase() == 'generic') &&
          items.any(
            (i) =>
                i.get('brand').isNotEmpty &&
                i.get('brand').toLowerCase() != 'generic',
          ))
        'brand': items
            .map((i) => i.get('brand'))
            .firstWhere((b) => b.isNotEmpty && b.toLowerCase() != 'generic'),
      ...label.fields,
    },
    warnings: [
      ...label.warnings,
      if ([
        'ram',
        'storage',
        'color',
      ].any((k) => label.get(k).isEmpty && (defaults[k] ?? '').isNotEmpty))
        'Some specifications use shared defaults. Check this box before receiving.',
    ],
    source: label.source,
  );
  void add(DeviceLabel label) {
    final issue = problem(label);
    if (issue != null) throw FormatException(issue);
    items.add(withDefaults(label));
  }
}

/// Decode explicit payloads only; support URLs and opaque IMEIs are not catalogs.
DeviceLabel decodeBoxCodes(List<String> values) {
  final facts = <String, String>{};
  final warnings = <String>{};
  final text = <String>[];
  final barcodes = <String>[];
  const aliases = {
    'brand': 'brand',
    'model': 'name',
    'name': 'name',
    'modelname': 'name',
    'devicename': 'name',
    'productname': 'name',
    'description': 'description',
    'modelcode': 'modelCode',
    'ram': 'ram',
    'rom': 'storage',
    'storage': 'storage',
    'color': 'color',
    'colour': 'color',
    'imei': 'imei1',
    'imei1': 'imei1',
    'imei2': 'imei2',
    'serial': 'serial',
    'serialnumber': 'serial',
    'sn': 'serial',
    'sku': 'sku',
    'barcode': 'barcode',
  };
  for (final raw in values) {
    if (raw.length > 10000 ||
        RegExp(r'^https?://', caseSensitive: false).hasMatch(raw)) {
      continue;
    }
    try {
      final data = jsonDecode(raw);
      if (data is Map) {
        final next = <String, String>{};
        for (final e in data.entries) {
          final key =
              aliases[e.key.toString().toLowerCase().replaceAll(
                RegExp('[^a-z0-9]'),
                '',
              )];
          if (key != null && (e.value is String || e.value is num)) {
            final value = e.value.toString().trim();
            if (value.isNotEmpty) next[key] = value;
          }
        }
        if (next.isEmpty) continue;
        if (facts.isEmpty) {
          facts.addAll(next);
        } else if (next.length != facts.length ||
            next.entries.any((entry) => facts[entry.key] != entry.value)) {
          warnings.add(
            'More than one structured code was read. Verify one box at a time.',
          );
        }
        continue;
      }
    } catch (_) {}
    if (RegExp(r'^\d{8,15}$').hasMatch(raw.trim())) {
      barcodes.add(raw.trim());
    } else {
      text.add(raw);
    }
  }
  final parsed = parseDeviceLabel(
    text.join('\n'),
    barcodes: barcodes,
    source: 'Box scanner',
  );
  if (facts.isEmpty) return parsed;
  // A structured code can describe a complete box. Do not attach identities
  // from neighbouring barcodes to it.
  return DeviceLabel(facts, warnings: warnings.toList(), source: 'Box scanner');
}
