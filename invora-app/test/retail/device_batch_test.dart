import 'package:flutter_test/flutter_test.dart';
import 'package:smart_plaza/retail/scanning/device_batch.dart';
import 'package:smart_plaza/retail/scanning/label_parser.dart';

void main() {
  test(
    'ten boxes remain ten devices, with two IMEIs belonging to each box',
    () {
      final b = DeviceBatch(
        expected: 10,
        defaults: {'ram': '8 GB', 'storage': '256 GB', 'color': 'Black'},
      );
      for (var i = 0; i < 10; i++) {
        b.add(
          DeviceLabel({
            'imei1': '3500000000000${i.toString().padLeft(2, '0')}',
            'imei2': '3600000000000${i.toString().padLeft(2, '0')}',
          }, source: 'Barcode'),
        );
      }
      expect(b.items.length, 10);
      expect(b.items.last.get('storage'), '256 GB');
      expect(b.items.first.warnings.join(), contains('shared defaults'));
      expect(
        () => b.add(const DeviceLabel({'imei1': '370000000000001'})),
        throwsFormatException,
      );
    },
  );
  test(
    'second IMEI or serial cannot appear again as another physical device',
    () {
      final b = DeviceBatch(expected: 2);
      b.add(
        const DeviceLabel({
          'imei1': '350000000000001',
          'imei2': '350000000000002',
          'serial': '001ABC',
        }),
      );
      expect(
        () => b.add(const DeviceLabel({'imei1': '350000000000002'})),
        throwsFormatException,
      );
      expect(
        () => b.add(
          const DeviceLabel({'imei1': '350000000000003', 'serial': '001abc'}),
        ),
        throwsFormatException,
      );
      expect(b.items.length, 1);
    },
  );
  test('structured box QR overrides shared colour and preserves leading-zero serial', () {
    final r = decodeBoxCodes([
      '{"brand":"Apple","model":"iPhone 18 Pro","RAM":"8 GB","ROM":"512 GB","colour":"Silver","IMEI1":"350000000000001","IMEI2":"350000000000002","SN":"001ABC"}',
    ]);
    final b = DeviceBatch(
      expected: 1,
      defaults: {'brand': 'Apple', 'storage': '256 GB', 'color': 'Black'},
    );
    b.add(r);
    expect(b.items.single.get('storage'), '512 GB');
    expect(b.items.single.get('color'), 'Silver');
    expect(b.items.single.get('serial'), '001ABC');
  });
  test('IMEI-only and support URL scans never fabricate specifications', () {
    final r = decodeBoxCodes([
      'https://example.invalid/support',
      '350000000000001',
    ]);
    expect(r.get('ram'), '');
    expect(r.get('color'), '');
    expect(r.get('name'), '');
  });
  test('wrong brands, invalid identities and oversized batches are blocked before posting', () {
    final b = DeviceBatch(expected: 2, defaults: {'brand': 'Apple'});
    expect(
      () => b.add(
        const DeviceLabel({'brand': 'Samsung', 'imei1': '350000000000001'}),
      ),
      throwsFormatException,
    );
    expect(
      () => b.add(const DeviceLabel({'imei1': '123'})),
      throwsFormatException,
    );
    expect(() => DeviceBatch(expected: 41), throwsFormatException);
    expect(b.items, isEmpty);
  });
  test('an initially unspecified brand is learned from the first box and mixed brands cannot enter the batch', () {
    final b = DeviceBatch(expected: 2, defaults: {'brand': 'Generic'});
    b.add(const DeviceLabel({'brand': 'Apple', 'imei1': '350000000000001'}));
    expect(
      () => b.add(
        const DeviceLabel({'brand': 'Samsung', 'imei1': '350000000000002'}),
      ),
      throwsFormatException,
    );
    expect(b.items.length, 1);
  });
  test('barcode-only boxes reuse the reviewed brand without overriding explicit label specifications', () {
    final b = DeviceBatch(
      expected: 2,
      defaults: {'brand': 'Generic', 'storage': '128 GB'},
    );
    b.add(
      const DeviceLabel({
        'brand': 'Apple',
        'imei1': '350000000000001',
        'storage': '512 GB',
      }),
    );
    final review = b.withDefaults(
      const DeviceLabel({'imei1': '350000000000002'}),
    );
    expect(review.get('brand'), 'Apple');
    b.add(review);
    expect(b.items.length, 2);
    expect(b.items.first.get('storage'), '512 GB');
  });
}
