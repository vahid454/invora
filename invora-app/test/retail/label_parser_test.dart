import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/scanning/label_parser.dart';

void main() {
  test(
    'inline labels keep product name, colour and printed description separate',
    () {
      final label = parseDeviceLabel(
        'Brand: Apple Device Name: iPhone 16 Pro Colour: Desert Titanium '
        'RAM/ROM: 8 GB / 1 TB Description: Unlocked handset SN: 001ABC '
        'IMEI 1: 490154203237518',
      );
      expect(label.get('name'), 'iPhone 16 Pro');
      expect(label.get('color'), 'Desert Titanium');
      expect(label.get('description'), 'Unlocked handset');
      expect(label.get('ram'), '8 GB');
      expect(label.get('storage'), '1 TB');
      expect(label.get('serial'), '001ABC');
      expect(label.get('imei1'), '490154203237518');
    },
  );
  test('decoded identities survive OCR disagreement while explicit same-pair IMEI labels restore order', () {
    final read = reconcileLabelCapture(
      const DeviceLabel({'imei1': '490154203237518'}),
      const DeviceLabel({'imei1': '490154203237519', 'ram': '8 GB'}),
    );
    expect(read.get('imei1'), '490154203237518');
    expect(read.get('ram'), '8 GB');
    expect(read.warnings.join(' '), contains('disagree'));
    final swapped = reconcileLabelCapture(
      const DeviceLabel({
        'imei1': '490154203237518',
        'imei2': '356789012345686',
      }),
      const DeviceLabel({
        'imei1': '356789012345686',
        'imei2': '490154203237518',
      }),
    );
    expect(swapped.get('imei1'), '356789012345686');
    expect(swapped.get('imei2'), '490154203237518');
  });
  test(
    'full Nothing-style label keeps IMEIs and leading-zero serial separate',
    () {
      final r = parseDeviceLabel('''IMEI (1): 356789012345678
SN : 00294765S008447
IMEI (2): 356789012345686
Nothing Phone (4a)
Model: A069 Colour: Black
RAM/ROM: 8GB / 128GB
Manufacture Date: June/2026
SKU: A10400294''');
      expect(r.get('brand'), 'Nothing');
      expect(r.get('name'), 'Nothing Phone (4a)');
      expect(r.get('modelCode'), 'A069');
      expect(r.get('ram'), '8 GB');
      expect(r.get('storage'), '128 GB');
      expect(r.get('color'), 'Black');
      expect(r.get('serial'), '00294765S008447');
      expect(r.get('imei2'), '356789012345686');
    },
  );
  test('Motorola-style combined memory and vendor colour are extracted without losing identifiers', () {
    final r = parseDeviceLabel('''motorola
XT2625-5 moto g37
4+64GB
COLOR: PANTONE Capri (Cyan) MO#: 10255723
IMEI1: 356789012345678
IMEI2: 356789012345686
P/N: PBCM0006IN''');
    expect(r.get('brand'), 'Moto');
    expect(r.get('name'), 'moto g37');
    expect(r.get('ram'), '4 GB');
    expect(r.get('storage'), '64 GB');
    expect(r.get('color'), 'PANTONE Capri (Cyan)');
    expect(r.get('partNumber'), 'PBCM0006IN');
  });
  test('Vivo-style model codes stay model codes rather than invented marketing names', () {
    final r = parseDeviceLabel('''vivo
Model: V2553
RAM: 4GB
ROM: 128GB
Color: Mystic Blue
IMEI 1: 356789012345678
IMEI 2: 356789012345686
SN: 10WMGAHF5FL000BS''');
    expect(r.get('brand'), 'Vivo');
    expect(r.get('name'), 'V2553');
    expect(r.get('ram'), '4 GB');
    expect(r.get('storage'), '128 GB');
    expect(r.get('serial'), '10WMGAHF5FL000BS');
  });
  test('memory and colour without brand do not fabricate model or brand, and virtual RAM is excluded', () {
    final r = parseDeviceLabel('''For more information, visit www.mi.com
Sandy Purple
6GB / 128GB
*Including Virtual RAM. Virtual RAM may vary.
RAM: 6GB + 6GB Virtual
IMEI1: 356789012345678''');
    expect(r.get('brand'), '');
    expect(r.get('name'), '');
    expect(r.get('ram'), '6 GB');
    expect(r.get('storage'), '128 GB');
  });
  test('support URLs and barcode-only input never invent colour or memory', () {
    final r = parseDeviceLabel(
      '',
      barcodes: ['https://support.example.invalid/', '356789012345678'],
    );
    expect(r.get('ram'), '');
    expect(r.get('brand'), '');
    expect(r.get('imei1'), '356789012345678');
    expect(r.warnings, isNotEmpty);
  });
  test('labelled identities win over ambiguous scan order and suspicious values stay reviewable', () {
    final r = parseDeviceLabel(
      'IMEI 2: 356789012345686\nIMEI 1: 356789012345678',
      barcodes: ['356789012345686', '356789012345678'],
    );
    expect(r.get('imei1'), '356789012345678');
    expect(r.get('imei2'), '356789012345686');
    expect(validImei('490154203237518'), isTrue);
    expect(validImei('000'), isFalse);
  });
}
