import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';

abstract interface class DraftGateway {
  String get draftOwner;
  Future<Json?> loadDraft(String key);
  Future<void> saveDraft(String key, Json value);
  Future<void> clearDraft(String key);
}

/// Local protected form recovery only. Never posts money or reserves stock.
class FormDraft with WidgetsBindingObserver {
  final DraftGateway store;
  final String key;
  final Json? Function() snapshot;
  final Future<void> Function(Json) restore;
  final status = ValueNotifier('');
  Timer? timer;
  bool ready = false, finished = false, writing = false;
  String last = '';
  final String owner;
  Future<void> serial = Future.value();
  FormDraft({
    required this.store,
    required this.key,
    required this.snapshot,
    required this.restore,
  }) : owner = store.draftOwner;
  Future<void> start(BuildContext context) async {
    if (store.draftOwner != owner || finished) return;
    WidgetsBinding.instance.addObserver(this);
    try {
      final saved = await store.loadDraft(key);
      if (!context.mounted || finished || store.draftOwner != owner) return;
      if (saved != null) {
        final choice = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (c) => AlertDialog(
            title: const Text('Restore unfinished work?'),
            content: const Text(
              'A draft is saved on this device. Restoring it does not post a sale, payment or stock receipt. Review current stock and totals before saving.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Start fresh'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Restore draft'),
              ),
            ],
          ),
        );
        if (finished || !context.mounted || store.draftOwner != owner) return;
        if (choice == true) {
          await restore(saved);
          if (!context.mounted || finished || store.draftOwner != owner) return;
          status.value = 'Draft restored · review before posting';
        } else if (choice == false) {
          await store.clearDraft(key);
        } else {
          return;
        }
      }
      ready = true;
      timer = Timer.periodic(const Duration(seconds: 1), (_) => flush());
    } catch (_) {
      if (!finished) {
        status.value =
            'Draft could not be restored. The saved copy is retained.';
      }
    }
  }

  Future<void> flush() async {
    if (!ready || finished || store.draftOwner != owner) return;
    final value = snapshot();
    if (value == null) return;
    final encoded = jsonEncode(value);
    if (encoded == last) return;
    last = encoded;
    status.value = 'Saving draft…';
    serial = serial.catchError((Object _) {}).then((_) async {
      try {
        if (store.draftOwner != owner) return;
        await store.saveDraft(key, value);
        if (!finished) status.value = 'Draft saved on this device';
      } catch (_) {
        last = '';
        if (!finished) status.value = 'Draft save failed. Keep this form open and check device storage.';
      }
    });
    await serial;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) flush();
  }

  Future<void> complete() async {
    finished = true;
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    await serial;
    try {
      if (store.draftOwner == owner) await store.clearDraft(key);
    } catch (_) {
      /* Posted work stays posted even if local cleanup fails. */
    }
  }

  void dispose() {
    flush();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

class FormDraftStatus extends StatelessWidget {
  final FormDraft? draft;
  const FormDraftStatus({super.key, this.draft});
  @override
  Widget build(BuildContext context) => draft == null
      ? const SizedBox.shrink()
      : ValueListenableBuilder<String>(
          valueListenable: draft!.status,
          builder: (c, value, _) => value.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(value, style: Theme.of(c).textTheme.bodySmall),
                ),
        );
}
