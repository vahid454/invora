import 'package:material_ui/material_ui.dart';

import '../presentation/design.dart';
import 'label_capture.dart';
import 'label_parser.dart';

class ScannedItem {
  final String code;
  final DeviceLabel? label;
  const ScannedItem(this.code, [this.label]);
}

Future<ScannedItem?> readItem(
  BuildContext context,
  Future<String?> Function(BuildContext) barcodeReader,
) async {
  final mode = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    builder: (c) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Scan item', style: Theme.of(c).textTheme.titleLarge),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => Navigator.pop(c, 'barcode'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Barcode / IMEI · find saved stock'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(c, 'label'),
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Full box label · read all details'),
          ),
          const SizedBox(height: 12),
          const Text(
            'A barcode may hold only an identifier. Use the full printed label for model, RAM, storage and colour.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || mode == null) return null;
  if (mode == 'label') {
    final label = await captureBoxLabel(context);
    return label == null ? null : ScannedItem(label.lookup, label);
  }
  final code = await barcodeReader(context);
  if (code == null || !context.mounted) return null;
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(code)) {
    toast(
      context,
      'This is a web/support QR. Scan the IMEI or product barcode, or read the full box label.',
    );
    return null;
  }
  return ScannedItem(code);
}
