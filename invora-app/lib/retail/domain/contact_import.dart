import 'records.dart';

String normalizeContactPhone(String value) {
  final raw = value
      .trim()
      .replaceFirst(RegExp(r'^tel:', caseSensitive: false), '')
      .replaceFirst(RegExp(r"^'"), '');
  if (!RegExp(r'^[+\d\s().-]+$').hasMatch(raw)) {
    throw const FormatException('Invalid phone number.');
  }
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  }
  if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (!RegExp(r'^\d{10,15}$').hasMatch(digits)) {
    throw const FormatException('Use a phone number with 10–15 digits.');
  }
  return digits;
}

class ImportContact {
  final Json data;
  final String? error;
  const ImportContact(this.data, [this.error]);
  String get name => '${data['name'] ?? ''}';
  String get phone => '${data['phone'] ?? ''}';
  bool get valid => error == null;
}

List<ImportContact> prepareContacts(List<Json> raw) {
  if (raw.length > 10000) {
    throw const FormatException('Import up to 10,000 contacts at a time.');
  }
  final seen = <String>{};
  return raw.map((r) {
    try {
      final name = '${r['name'] ?? ''}'.trim();
      if (name.isEmpty || name.length > 120) {
        throw const FormatException('Customer name is missing or too long.');
      }
      final numbers = <String>{};
      for (final p
          in r['phones'] as List? ??
              [
                r['phone'],
                r['alternatePhone'],
                ...(r['additionalPhones'] as List? ?? []),
              ]) {
        if (p == null || '$p'.trim().isEmpty) continue;
        numbers.add(normalizeContactPhone('$p'));
      }
      if (numbers.isEmpty || numbers.length > 10) {
        throw const FormatException('Use 1–10 valid phone numbers.');
      }
      final list = numbers.toList();
      if (list.any(seen.contains)) {
        return ImportContact({
          ...r,
          'name': name,
          'phone': list.first,
        }, 'Duplicate phone in this file / device list.');
      }
      seen.addAll(numbers);
      return ImportContact({
        'name': name,
        'phone': list.first,
        'alternatePhone': list.length > 1 ? list[1] : '',
        'additionalPhones': list.skip(2).toList(),
        'address': '${r['address'] ?? ''}'.trim(),
        'email': '${r['email'] ?? ''}'.trim(),
        'notes': '${r['notes'] ?? ''}'.trim(),
      });
    } on FormatException catch (e) {
      return ImportContact(r, e.message);
    }
  }).toList();
}

List<ImportContact> parseContactFile(String source) {
  if (source.length > 2 * 1024 * 1024) {
    throw const FormatException('Choose a contacts file smaller than 2 MB.');
  }
  if (source.trimLeft().toUpperCase().startsWith('BEGIN:VCARD')) {
    return prepareContacts(_vcards(source));
  }
  return prepareContacts(_csv(source));
}

List<Json> _vcards(String source) {
  if (RegExp(
    r'ENCODING=QUOTED-PRINTABLE',
    caseSensitive: false,
  ).hasMatch(source)) {
    throw const FormatException(
      'Export UTF-8 vCard 3.0 / 4.0 or CSV. Quoted-printable names are not supported.',
    );
  }
  final lines = source
      .replaceAll(RegExp(r'\r?\n[ \t]'), '')
      .split(RegExp(r'\r?\n'));
  final result = <Json>[];
  Json? row;
  String fallback = '';
  String decode(String s) => s
      .replaceAll(RegExp(r'\\n', caseSensitive: false), '\n')
      .replaceAll(r'\,', ',')
      .replaceAll(r'\;', ';')
      .replaceAll(r'\\', r'\');
  for (final line in lines) {
    if (line.toUpperCase() == 'BEGIN:VCARD') {
      row = {'phones': <String>[]};
      fallback = '';
      continue;
    }
    if (line.toUpperCase() == 'END:VCARD') {
      if (row != null) {
        row['name'] ??= fallback;
        result.add(row);
      }
      row = null;
      continue;
    }
    if (row == null) continue;
    final split = line.indexOf(':');
    if (split < 0) continue;
    final key = line
            .substring(0, split)
            .split(';')
            .first
            .split('.')
            .last
            .toUpperCase(),
        value = decode(line.substring(split + 1));
    if (key == 'FN') row['name'] = value;
    if (key == 'N') {
      final parts = value.split(';');
      fallback = [
        ...parts.skip(1),
        parts.first,
      ].where((s) => s.isNotEmpty).join(' ');
    }
    if (key == 'TEL') (row['phones'] as List<String>).add(value);
    if (key == 'EMAIL') row['email'] ??= value;
    if (key == 'ADR') {
      row['address'] = value.split(';').where((s) => s.isNotEmpty).join(', ');
    }
  }
  if (row != null) throw const FormatException('The vCard file is incomplete.');
  if (result.isEmpty) {
    throw const FormatException('No contacts found in this file.');
  }
  return result;
}

List<Json> _csv(String source) {
  final rows = <List<String>>[];
  var row = <String>[], cell = '', quoted = false;
  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (c == '"') {
      if (quoted && i + 1 < source.length && source[i + 1] == '"') {
        cell += '"';
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == ',' && !quoted) {
      row.add(cell);
      cell = '';
    } else if ((c == '\n' || c == '\r') && !quoted) {
      if (c == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
      row.add(cell);
      if (row.any((v) => v.trim().isNotEmpty)) rows.add(row);
      row = [];
      cell = '';
    } else {
      cell += c;
    }
  }
  if (quoted) {
    throw const FormatException('The CSV has an unclosed quoted value.');
  }
  row.add(cell);
  if (row.any((v) => v.trim().isNotEmpty)) rows.add(row);
  if (rows.length < 2) {
    throw const FormatException('CSV needs a header and at least one contact.');
  }
  final keys = rows
      .removeAt(0)
      .map(
        (v) => v
            .replaceAll('\uFEFF', '')
            .toLowerCase()
            .replaceAll(RegExp('[^a-z0-9]'), ''),
      )
      .toList();
  if (keys.toSet().length != keys.length) {
    throw const FormatException('CSV headers must be unique.');
  }
  String read(List<String> r, List<String> aliases) {
    for (final a in aliases) {
      final i = keys.indexOf(a);
      if (i >= 0) return r[i].trim();
    }
    return '';
  }

  if (!keys.any(
    ['phone', 'mobile', 'mobilenumber', 'phonenumber', 'phone1value'].contains,
  )) {
    throw const FormatException(
      'CSV needs phone or Phone 1 - Value, plus name or First Name / Last Name headers.',
    );
  }
  return rows.map((r) {
    if (r.length != keys.length) {
      throw const FormatException('A CSV row has the wrong number of columns.');
    }
    var name = read(r, ['name', 'fullname', 'displayname']);
    if (name.isEmpty) {
      name = [
        read(r, ['firstname', 'givenname']),
        read(r, ['middlename', 'additionalname']),
        read(r, ['lastname', 'familyname']),
      ].where((s) => s.isNotEmpty).join(' ');
    }
    return <String, dynamic>{
      'name': name,
      'phone': read(r, [
        'phone',
        'mobile',
        'mobilenumber',
        'phonenumber',
        'phone1value',
      ]),
      'alternatePhone': read(r, ['alternatephone', 'phone2value']),
      'email': read(r, ['email', 'email1value']),
      'address': read(r, ['address', 'address1formatted']),
      'notes': read(r, ['notes']),
    };
  }).toList();
}
