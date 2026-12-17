import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as image;

import '../presentation/design.dart';
import 'label_parser.dart';
import 'ocr_stub.dart'
    if (dart.library.io) 'ocr_native.dart'
    if (dart.library.js_interop) 'ocr_web.dart'
    as ocr;

Future<DeviceLabel?> captureBoxLabel(
  BuildContext context, {
  DeviceLabel? initial,
  Uint8List? photo,
}) => navigate<DeviceLabel>(
  context,
  LabelCapturePage(initial: initial, initialPhoto: photo),
);

Future<DeviceLabel> recognizeLabelPhoto(Uint8List bytes) async {
  if (bytes.length > 24 * 1024 * 1024) {
    throw const FormatException("Choose a photo smaller than 24 MB.");
  }
  final prepared = await compute(_prepare, {"bytes": bytes, "rotation": 0});
  final text = await ocr
      .readLabelText("", prepared)
      .timeout(const Duration(seconds: 100));
  return parseDeviceLabel(text, source: "Box label photo");
}

Uint8List _prepare(Map<String, Object> input) {
  final original = image.decodeImage(input['bytes'] as Uint8List);
  if (original == null || original.width * original.height > 30000000) {
    throw const FormatException(
      'Choose a clear JPEG/PNG photo below 30 megapixels.',
    );
  }
  var pic = image.bakeOrientation(original);
  final rotation = input['rotation'] as int;
  if (rotation != 0) pic = image.copyRotate(pic, angle: rotation);
  if (pic.width > 2200 || pic.height > 2200) {
    pic = image.copyResize(
      pic,
      width: pic.width >= pic.height ? 2200 : null,
      height: pic.height > pic.width ? 2200 : null,
    );
  }
  return Uint8List.fromList(image.encodeJpg(pic, quality: 92));
}

class LabelCapturePage extends StatefulWidget {
  final DeviceLabel? initial;
  final Uint8List? initialPhoto;
  const LabelCapturePage({super.key, this.initial, this.initialPhoto});
  @override
  State<LabelCapturePage> createState() => _LabelCaptureState();
}

class _LabelCaptureState extends State<LabelCapturePage> {
  final raw = TextEditingController();
  final fields = <String, TextEditingController>{
    for (final k in labels.keys) k: TextEditingController(),
  };
  static const labels = {
    'name': 'Item / model name',
    'brand': 'Brand',
    'modelCode': 'Model code',
    'ram': 'RAM',
    'storage': 'ROM / Storage',
    'color': 'Colour',
    'description': 'Printed description',
    'imei1': 'IMEI 1',
    'imei2': 'IMEI 2',
    'serial': 'Serial number',
    'barcode': 'Product barcode',
    'sku': 'SKU',
    'partNumber': 'Part number',
    'manufactured': 'Manufacture date',
  };
  bool busy = false, reviewed = false;
  String? error, path;
  Uint8List? photo;
  List<String> warnings = [];
  int rotation = 0;
  String source = 'Pasted label text';
  @override
  void initState() {
    super.initState();
    photo = widget.initialPhoto;
    if (widget.initial != null) {
      for (final e in fields.entries) {
        e.value.text = widget.initial!.get(e.key);
      }
      warnings = widget.initial!.warnings;
      source = widget.initial!.source;
      reviewed = true;
    }
    recover();
  }

  Future<void> recover() async {
    if (widget.initial != null ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.files?.isNotEmpty == true && mounted) {
        await usePhoto(lost.files!.first);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = 'The interrupted photo could not be recovered. Retake it; no stock was saved.',
        );
      }
    }
  }

  @override
  void dispose() {
    raw.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pick(ImageSource from) async {
    try {
      final p = await ImagePicker().pickImage(
        source: from,
        maxWidth: 2800,
        maxHeight: 2800,
        imageQuality: 95,
        requestFullMetadata: false,
      );
      if (p != null && mounted) await usePhoto(p);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = 'Could not open the camera/photo. Check permission or use pasted label text.',
        );
      }
    }
  }

  Future<void> usePhoto(XFile p) async {
    final bytes = await p.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 24 * 1024 * 1024) {
      setState(() => error = 'Choose a photo smaller than 24 MB.');
      return;
    }
    setState(() {
      photo = bytes;
      path = p.path;
      rotation = 0;
      source = 'Box label photo';
    });
    await readPhoto();
  }

  Future<void> readPhoto() async {
    if (photo == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final bytes = await compute(_prepare, {
        'bytes': photo!,
        'rotation': rotation,
      });
      final text = await ocr
          .readLabelText(path ?? '', bytes)
          .timeout(const Duration(seconds: 100));
      if (!mounted) return;
      raw.text = text;
      applyText();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException ? e.message : 'Could not read the full label. Rotate or retake the photo, or paste the printed text.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void applyText() {
    final value = parseDeviceLabel(raw.text, source: source);
    setState(() {
      for (final e in fields.entries) {
        e.value.text = value.get(e.key);
      }
      warnings = value.warnings;
      reviewed = value.hasFacts;
      error = null;
      if (!reviewed) error = 'No usable item details were found. Move closer to the printed label or enter them manually.';
    });
  }

  void accept() {
    final data = {
      for (final e in fields.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
    };
    for (final k in ['imei1', 'imei2']) {
      if (data[k] != null && !RegExp(r'^\d{15}$').hasMatch(data[k]!)) {
        setState(() => error = '${labels[k]} must contain exactly 15 digits.');
        return;
      }
    }
    if (data.isEmpty) {
      setState(() => error = 'Read or enter at least one item detail.');
      return;
    }
    Navigator.pop(context, DeviceLabel(data, source: source));
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Read full box label',
    busy: busy,
    bottom: FilledButton.icon(
      onPressed: busy ? null : accept,
      icon: const Icon(Icons.check_rounded),
      label: const Text('Use reviewed details'),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'Capture one complete label. Review all fields before using them. Photos are processed on this device and are not uploaded for recognition.',
        ),
        if (error != null) InfoBox(error!, error: true),
        Pair(
          compact: true,
          first: FilledButton.icon(
            onPressed: busy ? null : () => pick(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Camera'),
          ),
          second: OutlinedButton.icon(
            onPressed: busy ? null : () => pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Choose photo'),
          ),
        ),
        if (photo != null) ...[
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: RotatedBox(
              quarterTurns: rotation ~/ 90,
              child: Image.memory(photo!, fit: BoxFit.contain),
            ),
          ),
          TextButton.icon(
            onPressed: busy
                ? null
                : () {
                    setState(() => rotation = (rotation + 90) % 360);
                    readPhoto();
                  },
            icon: const Icon(Icons.rotate_right_rounded),
            label: const Text('Rotate & read again'),
          ),
        ],
        if (busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
          const Text('Reading label on your device…'),
        ],
        ExpansionTile(
          initiallyExpanded: photo == null,
          title: const Text('Paste / correct label text'),
          children: [
            TextField(
              controller: raw,
              minLines: 3,
              maxLines: 8,
              maxLength: 10000,
              decoration: const InputDecoration(
                labelText: 'Printed label text',
              ),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : applyText,
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Extract details'),
            ),
          ],
        ),
        const Section('Review extracted details'),
        for (final message in warnings) InfoBox(message, error: true),
        for (final e in fields.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: e.value,
              keyboardType: e.key.startsWith('imei')
                  ? TextInputType.number
                  : null,
              decoration: InputDecoration(
                labelText: labels[e.key],
                helperText: e.value.text.isEmpty
                    ? 'Not found on label · enter if applicable'
                    : null,
              ),
            ),
          ),
        const Text(
          'Model names are not guessed from IMEI prefixes. Cost, selling price and tax must be confirmed in the item form.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    ),
  );
}
