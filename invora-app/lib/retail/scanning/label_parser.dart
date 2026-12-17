/// A package label is untrusted input. Extract only explicit label facts, keep
/// identifiers as strings, and require review before any inventory mutation.
class DeviceLabel {
  final Map<String, String> fields;
  final List<String> warnings;
  final String source;
  const DeviceLabel(
    this.fields, {
    this.warnings = const [],
    this.source = 'label text',
  });
  String get(String key) => fields[key] ?? '';
  String get lookup => get('imei1').isNotEmpty
      ? get('imei1')
      : get('serial').isNotEmpty
      ? get('serial')
      : get('barcode');
  bool get hasDevice => get('imei1').isNotEmpty || get('serial').isNotEmpty;
  bool get hasFacts => fields.values.any((v) => v.isNotEmpty);
  DeviceLabel merge(DeviceLabel next) => DeviceLabel(
    {...fields, ...next.fields},
    warnings: <String>{...warnings, ...next.warnings}.toList(),
    source: next.source,
  );
}

/// Decode and OCR may disagree. Preserve decoded identity evidence, never silently
/// replace it with a lower confidence OCR digit. The review exposes the conflict.
DeviceLabel reconcileLabelCapture(DeviceLabel decoded, DeviceLabel ocr) {
  final warnings = <String>{...decoded.warnings, ...ocr.warnings};
  final fields = {...decoded.fields, ...ocr.fields};
  for (final k in ['imei1', 'imei2', 'serial']) {
    final scanned = decoded.get(k), read = ocr.get(k);
    if (scanned.isNotEmpty && read.isNotEmpty && scanned != read) {
      final swapped =
          k.startsWith('imei') &&
          [decoded.get('imei1'), decoded.get('imei2')].contains(read);
      if (!swapped) {
        warnings.add(
          'Barcode and label text disagree for $k. Barcode retained; verify the printed label before saving.',
        );
      }
      fields[k] = swapped ? read : scanned;
    }
  }
  return DeviceLabel(
    fields,
    warnings: warnings.toList(),
    source: 'Barcode + box label review',
  );
}

bool validImei(String value) {
  if (!RegExp(r'^\d{15}$').hasMatch(value)) return false;
  var sum = 0;
  for (var i = 0; i < value.length; i++) {
    var n = int.parse(value[i]);
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
  }
  return sum % 10 == 0;
}

DeviceLabel parseDeviceLabel(
  String input, {
  List<String> barcodes = const [],
  String source = 'label text',
}) {
  final text = input
      .replaceAll('\r', '\n')
      .replaceAll('：', ':')
      .replaceAll(RegExp(r'\bRAM\s*/\s*ROM\b', caseSensitive: false), 'RAM/ROM')
      .replaceAll(RegExp('[\u0000-\u0008]'), '');
  final lines = text
      .split('\n')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final f = <String, String>{}, warnings = <String>[];
  String? capture(String pattern, {int group = 1}) => RegExp(
    pattern,
    caseSensitive: false,
    multiLine: true,
  ).firstMatch(text)?.group(group)?.trim();
  String? labelled(String label) {
    final value =
        capture(
              '(?:^|[|;] *|[ \\t]+)(?:$label)[ \\t]*[:=#][ \\t]*([^\\r\\n|;]+)',
            )
            ?.split(
              RegExp(
                r'\s+(?:Device Name|Product Name|Model(?: Name| No\.?)?|Brand|Description|Colou?r|RAM(?:\s*/\s*ROM)?|ROM|Storage|IMEI\s*[12]?|S/?N|Serial(?: Number)?|SKU|MO)\s*[:=#]',
                caseSensitive: false,
              ),
            )
            .first
            .trim();
    return value == null || value.isEmpty ? null : value;
  }

  final deviceName = labelled(r'Device Name|Product Name|Model Name|Item Name');
  final printedBrand = labelled(r'Brand|Brand Name');
  final description = labelled(r'(?:Product |Item )?Description');
  if (deviceName != null) f['name'] = deviceName;
  if (printedBrand != null) f['brand'] = printedBrand;
  if (description != null) f['description'] = description;
  final matches = RegExp(
    r'\b(?:IMEI|lMEI|IME1)\s*[\(\[]?\s*([12])?\s*[\)\]]?\s*[:#=-]?\s*(\d(?:[ \t-]?\d){14})(?!\d)',
    caseSensitive: false,
  ).allMatches(text);
  for (final m in matches) {
    final value = m.group(2)!.replaceAll(RegExp(r'\D'), '');
    final key = m.group(1) == '2' ? 'imei2' : 'imei1';
    if (f[key] != null && f[key] != value) {
      warnings.add('More than one $key was read. Choose the correct device.');
      continue;
    }
    f[key] = value;
  }
  final explicit = f.values.toSet();
  final imeis = barcodes
      .where((c) => RegExp(r'^\d{15}$').hasMatch(c))
      .toSet()
      .toList();
  for (final c in imeis) {
    if (explicit.contains(c)) continue;
    if (f['imei1'] == null) {
      f['imei1'] = c;
      warnings.add('Confirm whether the unlabelled barcode is IMEI 1.');
    } else if (f['imei2'] == null) {
      f['imei2'] = c;
      warnings.add('Confirm whether the second barcode is IMEI 2.');
    } else {
      warnings.add(
        'Several devices may be visible. Capture one box at a time.',
      );
    }
  }
  final sn = capture(
    r'\b(?:S[/. ]?N|Serial(?:\s*(?:No\.?|Number))?)\s*[:#=-]?\s*([A-Z0-9][A-Z0-9/_-]{3,39})',
  );
  if (sn != null &&
      ![
        'NUMBER',
        'MODEL',
        'COLOUR',
        'COLOR',
        'IMEI',
      ].contains(sn.toUpperCase())) {
    f['serial'] = sn;
  }
  final model = labelled(r'Model(?: Code| No\.?| Number)?');
  if (model != null) {
    f['modelCode'] = model
        .split(RegExp(r'\s+'))
        .first
        .split(RegExp(r'\s+(?:Colou?r|RAM|ROM)\s*:', caseSensitive: false))
        .first
        .trim();
  }
  final color = labelled(r'Colou?r') ?? capture(r'\bColou?r\s*-\s*([^\r\n]+)');
  if (color != null) {
    f['color'] = color
        .split(
          RegExp(
            r'\s+(?:MO#|RAM|ROM|Model|SKU|IMEI)\s*[:#]',
            caseSensitive: false,
          ),
        )
        .first
        .trim();
  }
  if (!f.containsKey('color')) {
    for (final line in lines) {
      if (RegExp(
        r'^(?:(?:Mystic|Sandy|Space|Ocean|Titanium|Midnight|Glacier|Forest|Sky|Light|Dark)\s+)?(?:Black|Blue|Purple|White|Green|Red|Grey|Gray|Cyan|Yellow|Orange|Gold|Silver|Graphite|Pink)(?:\s*\([^)]*\))?$',
        caseSensitive: false,
      ).hasMatch(line)) {
        f['color'] = line;
        break;
      }
    }
  }
  for (final line in lines.where(
    (l) => !RegExp(r'virtual|SAR|W/kg', caseSensitive: false).hasMatch(l),
  )) {
    final memory = RegExp(
      r'\b(\d{1,2})\s*(?:GB)?\s*[/+]\s*(\d{1,4})\s*(GB|TB)\b',
      caseSensitive: false,
    ).firstMatch(line);
    if (memory != null &&
        (memory.group(3)!.toUpperCase() == 'TB' ||
            int.parse(memory.group(2)!) >= 16)) {
      f['ram'] = '${memory.group(1)} GB';
      f['storage'] = '${memory.group(2)} ${memory.group(3)!.toUpperCase()}';
      break;
    }
  }
  final ram = capture(r'\bRAM\s*[:=-]\s*(\d{1,2})\s*GB\b'),
      rom = capture(r'(?<!/)\b(?:ROM|Storage)\s*[:=-]\s*(\d{1,4})\s*(GB|TB)\b');
  if (ram != null) f['ram'] = '$ram GB';
  if (rom != null) {
    final unit = capture(
      r'(?<!/)\b(?:ROM|Storage)\s*[:=-]\s*\d{1,4}\s*(GB|TB)\b',
    );
    f['storage'] = '$rom ${unit?.toUpperCase() ?? 'GB'}';
  }
  const brands = {
    'nothing': 'Nothing',
    'motorola': 'Moto',
    'moto': 'Moto',
    'vivo': 'Vivo',
    'oppo': 'Oppo',
    'realme': 'Realme',
    'samsung': 'Samsung',
    'apple': 'Apple',
    'iphone': 'Apple',
    'redmi': 'Redmi',
    'poco': 'Poco',
    'xiaomi': 'Xiaomi',
    'infinix': 'Infinix',
    'tecno': 'Tecno',
    'honor': 'Honor',
    'oneplus': 'OnePlus',
    'nokia': 'Nokia',
  };
  for (final e in brands.entries) {
    if (RegExp('\\b${e.key}\\b', caseSensitive: false).hasMatch(text)) {
      f.putIfAbsent('brand', () => e.value);
      break;
    }
  }
  for (final line in lines) {
    final m = RegExp(
      r'\b(Nothing\s+Phone\s*\([^\)]+\)|moto\s+g\w+|(?:Samsung\s+)?Galaxy\s+[^\r\n:]{2,35}|iPhone\s+[^\r\n:]{1,30}|(?:OPPO|Realme|Redmi|Poco|Vivo|OnePlus)\s+(?!RAM|ROM|Model)[A-Z0-9][A-Z0-9 +.-]{1,30})',
      caseSensitive: false,
    ).firstMatch(line);
    if (m != null) {
      f.putIfAbsent('name', () => m.group(1)!.trim());
      break;
    }
  }
  final sku = capture(r'\bSKU\s*[:#=-]\s*([A-Z0-9][A-Z0-9/_-]{2,39})');
  if (sku != null) f['sku'] = sku;
  final pn = capture(r'\bP/N\s*[:#=-]?\s*([A-Z0-9][A-Z0-9/_-]{2,39})');
  if (pn != null) f['partNumber'] = pn;
  final manufactured = capture(
    r'\bManufactur(?:e|ing|ed)(?:\s*Date)?\s*[:=-]\s*([A-Z0-9 /.-]{4,30})',
  );
  if (manufactured != null) f['manufactured'] = manufactured;
  final codes = [
    ...barcodes,
    ...lines
        .where((s) => RegExp(r'^\d{8,14}$').hasMatch(s.replaceAll(' ', '')))
        .map((s) => s.replaceAll(' ', '')),
  ].where((s) => RegExp(r'^\d{8,14}$').hasMatch(s)).toSet();
  if (codes.length == 1) {
    f['barcode'] = codes.first;
  } else if (codes.length > 1) {
    warnings.add('Multiple product codes found. Confirm the product barcode.');
  }
  for (final k in ['imei1', 'imei2']) {
    if (f[k] != null && !validImei(f[k]!)) {
      warnings.add(
        '${k == 'imei1' ? 'IMEI 1' : 'IMEI 2'} checksum could not be verified. Check the printed digits.',
      );
    }
  }
  if (f['imei1'] != null && f['imei1'] == f['imei2']) {
    warnings.add('IMEI 1 and IMEI 2 are identical. Confirm the second IMEI.');
  }
  if (f['name'] == null && f['modelCode'] != null) f['name'] = f['modelCode']!;
  return DeviceLabel(f, warnings: warnings.toSet().toList(), source: source);
}
