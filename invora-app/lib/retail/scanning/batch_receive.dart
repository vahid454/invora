import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:image_picker/image_picker.dart';

import '../presentation/design.dart';
import '../presentation/retail_components.dart';
import 'device_batch.dart';
import 'label_parser.dart';
import 'label_capture.dart';

class BatchReceivePage extends StatefulWidget {
  final String model;
  final DeviceBatch batch;
  const BatchReceivePage({super.key, required this.model, required this.batch});
  @override
  State<BatchReceivePage> createState() => _BatchReceiveState();
}

class _BatchReceiveState extends State<BatchReceivePage> {
  late final batch = widget.batch;
  final camera = MobileScannerController(
    autoStart: false,
    returnImage: !kIsWeb,
    detectionSpeed: DetectionSpeed.normal,
  );
  DeviceLabel? candidate;
  Uint8List? frame;
  bool active = false, busy = false, external = false;
  final externalCode = TextEditingController();
  String? error;
  @override
  void dispose() {
    camera.dispose();
    externalCode.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (busy) return;
    setState(() {
      active = true;
      external = false;
      candidate = null;
      frame = null;
      error = null;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await camera.start();
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = 'Allow camera access or use photos / pasted identities.',
        );
      }
    }
  }

  void detected(BarcodeCapture capture) {
    if (!active || busy || candidate != null) return;
    final values = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .toList();
    final read = decodeBoxCodes(values);
    if (!read.hasFacts) return;
    setState(() {
      candidate = read;
      frame = capture.image;
    });
    if (capture.image != null &&
        [
          'name',
          'color',
          'ram',
          'storage',
          'serial',
        ].any((key) => read.get(key).isEmpty)) {
      fullFrame();
    }
  }

  Future<void> startExternal() async {
    await camera.stop();
    if (!mounted) return;
    setState(() {
      active = false;
      external = true;
      candidate = null;
      frame = null;
      error = null;
    });
  }

  Future<void> scanExternal(String raw) async {
    if (busy || raw.trim().isEmpty || batch.items.length >= batch.expected) {
      return;
    }
    final code = raw.trim();
    externalCode.clear();
    final key = batch.imeiRequired ? 'imei1' : 'serial';
    final isIdentity = batch.imeiRequired
        ? RegExp(r'^\d{15}$').hasMatch(code)
        : RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9/_-]{0,199}$').hasMatch(code);
    if (isIdentity) {
      await add(DeviceLabel({key: code}, source: 'External scanner'));
      return;
    }
    final read = decodeBoxCodes([code]);
    if (!read.hasFacts) {
      setState(
        () => error = 'Scan the device IMEI, serial or full label code.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      final reviewed = await captureBoxLabel(
        context,
        initial: batch.withDefaults(read),
      );
      if (mounted && reviewed != null) await add(reviewed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> add(DeviceLabel value) async {
    final issue = batch.problem(value);
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    if (active) {
      await camera.stop();
      if (!mounted) return;
    }
    setState(() {
      batch.add(value);
      candidate = null;
      frame = null;
      active = false;
      error = null;
    });
  }

  Future<void> fullFrame() async {
    if (frame == null || busy) return;
    setState(() => busy = true);
    try {
      final result = await recognizeLabelPhoto(frame!);
      if (!mounted) return;
      setState(
        () => candidate = reconcileLabelCapture(
          candidate ?? const DeviceLabel({}),
          result,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not read this frame. Use a closer box-label photo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> photos() async {
    await camera.stop();
    if (!mounted) return;
    setState(() => active = false);
    try {
      final picks = await ImagePicker().pickMultiImage(
        maxWidth: 2800,
        maxHeight: 2800,
        imageQuality: 95,
        requestFullMetadata: false,
      );
      if (picks.isEmpty || !mounted) return;
      if (picks.length > batch.expected - batch.items.length) {
        setState(
          () => error =
              'Choose at most ${batch.expected - batch.items.length} remaining box photos.',
        );
        return;
      }
      setState(() => busy = true);
      for (final p in picks) {
        final photo = await p.readAsBytes();
        final read = await recognizeLabelPhoto(photo);
        if (!mounted) return;
        final reviewed = await captureBoxLabel(
          context,
          initial: read,
          photo: photo,
        );
        if (!mounted) return;
        if (reviewed == null) break;
        final issue = batch.problem(reviewed);
        if (issue != null) {
          setState(() => error = '${p.name}: $issue');
          break;
        }
        setState(() => batch.add(reviewed));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'A photo could not be read. Try a clear upright label or paste the printed identities.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> paste() async {
    await camera.stop();
    if (!mounted) return;
    setState(() => active = false);
    final value = await showDialog<String>(
      context: context,
      builder: (_) => const _PasteIdentitiesDialog(),
    );
    if (value == null || !mounted) return;
    final incoming = value
        .split(RegExp(r'[\r\n,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final check = DeviceBatch(
      expected: batch.expected,
      imeiRequired: batch.imeiRequired,
      defaults: batch.defaults,
      initial: batch.items,
    );
    try {
      for (final s in incoming) {
        check.add(
          DeviceLabel({
            batch.imeiRequired ? 'imei1' : 'serial': s,
          }, source: 'Pasted identity · shared specifications'),
        );
      }
      setState(() {
        batch.items
          ..clear()
          ..addAll(check.items);
        error = null;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Receive ${batch.expected} devices',
    busy: busy,
    bottom: FilledButton.icon(
      onPressed: busy || batch.items.length != batch.expected
          ? null
          : () => Navigator.pop(context, List<DeviceLabel>.from(batch.items)),
      icon: const Icon(Icons.check_circle_outline),
      label: Text(
        'Use ${batch.items.length} / ${batch.expected} reviewed devices',
      ),
    ),
    body: BodyList(
      children: [
        PageIntro(
          title: widget.model,
          subtitle:
              '${batch.items.length} of ${batch.expected} devices reviewed',
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: batch.items.length / batch.expected),
        const SizedBox(height: 8),
        Text(
          '${batch.items.length} captured · ${batch.expected - batch.items.length} remaining. One box = one device; its two IMEIs belong together.',
        ),
        if (error != null) InfoBox(error!, error: true),
        const SizedBox(height: 12),
        if (batch.items.length < batch.expected)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : start,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scan next box'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : photos,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Read box photos'),
              ),
              TextButton.icon(
                onPressed: busy ? null : paste,
                icon: const Icon(Icons.content_paste),
                label: Text(
                  batch.imeiRequired ? 'Paste IMEIs' : 'Paste serials',
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : startExternal,
                icon: const Icon(Icons.keyboard_outlined),
                label: const Text('External scanner'),
              ),
            ],
          ),
        if (external && batch.items.length < batch.expected)
          TextField(
            autofocus: true,
            controller: externalCode,
            maxLength: 10000,
            textInputAction: TextInputAction.done,
            onEditingComplete: () {},
            onSubmitted: scanExternal,
            decoration: const InputDecoration(
              labelText: 'Scan the next device',
              helperText: 'Keyboard mode + Enter. Check identities and shared specs before saving.',
              helperMaxLines: 3,
              counterText: '',
            ),
          ),
        if (active) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 260,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: camera,
                    onDetect: detected,
                    errorBuilder: (_, e) => const Center(
                      child: Text('Camera unavailable · use photos or paste'),
                    ),
                  ),
                  const ScannerFrame(label: 'Keep the full box label inside'),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton.filled(
                      onPressed: camera.toggleTorch,
                      tooltip: 'Flashlight',
                      icon: const Icon(Icons.flash_on),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Keep the complete label inside the frame. Move closer and avoid glare.',
          ),
          if (candidate != null)
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    candidate!.get('imei1').isNotEmpty
                        ? 'IMEI 1 · ${candidate!.get('imei1')}'
                        : 'Serial · ${candidate!.get('serial')}',
                  ),
                  if (candidate!.get('imei2').isNotEmpty)
                    Text('IMEI 2 · ${candidate!.get('imei2')}'),
                  Text(
                    [
                      candidate!.get('name'),
                      candidate!.get('ram'),
                      candidate!.get('storage'),
                      candidate!.get('color'),
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  if (candidate!.warnings.isNotEmpty)
                    InfoBox(candidate!.warnings.join('\n')),
                  Text(
                    '${['brand', 'name', 'ram', 'storage', 'color', 'serial'].where((k) => candidate!.get(k).isNotEmpty).length} / 6 label details read · confirm missing details in review',
                    style: const TextStyle(fontSize: 12),
                  ),
                  if (frame != null)
                    OutlinedButton.icon(
                      onPressed: busy ? null : fullFrame,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Read printed details from this frame'),
                    ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            await camera.stop();
                            if (!context.mounted) return;
                            final reviewed = await captureBoxLabel(
                              context,
                              initial: batch.withDefaults(candidate!),
                              photo: frame,
                            );
                            if (reviewed != null && mounted) {
                              await add(reviewed);
                            }
                          },
                    child: const Text('Review & add this box'),
                  ),
                  TextButton(
                    onPressed: start,
                    child: const Text('Rescan this box'),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 12),
        const InfoBox(
          'An IMEI-only barcode does not contain RAM, storage or colour. Full-label photos or structured QR data fill those fields. Check any shared defaults before receiving.',
        ),
        for (var i = 0; i < batch.items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Device ${i + 1} · ${batch.identity(batch.items[i])}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    ['ram', 'storage', 'color']
                        .map(batch.items[i].get)
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                  ),
                  Text(
                    batch.items[i].source,
                    style: const TextStyle(fontSize: 12),
                  ),
                  if (batch.items[i].warnings.isNotEmpty)
                    Text(
                      batch.items[i].warnings.join('\n'),
                      style: const TextStyle(fontSize: 12, color: Pro.amber),
                    ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final read = await captureBoxLabel(
                                  context,
                                  initial: batch.items[i],
                                );
                                if (read == null || !mounted) return;
                                final issue = batch.problem(read, replacing: i);
                                setState(() {
                                  if (issue == null) {
                                    batch.items[i] = read;
                                  } else {
                                    error = issue;
                                  }
                                });
                              },
                        child: const Text('Review / edit'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() => batch.items.removeAt(i)),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _PasteIdentitiesDialog extends StatefulWidget {
  const _PasteIdentitiesDialog();
  @override
  State<_PasteIdentitiesDialog> createState() => _PasteIdentitiesState();
}

class _PasteIdentitiesState extends State<_PasteIdentitiesDialog> {
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Paste device identities'),
    content: TextField(
      controller: input,
      minLines: 4,
      maxLines: 8,
      decoration: const InputDecoration(
        labelText: 'One IMEI / serial per line',
        helperText: 'Shared RAM, storage and colour will be used.',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, input.text),
        child: const Text('Review identities'),
      ),
    ],
  );
}
