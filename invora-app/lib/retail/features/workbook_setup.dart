import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/workspace.dart';
import '../data/api_gateway.dart';
import '../data/workbook_connect.dart';
import '../domain/records.dart';
import '../presentation/async_views.dart';
import '../presentation/design.dart';

class WorkbookSetupPage extends StatefulWidget {
  final Workspace w;
  const WorkbookSetupPage({super.key, required this.w});
  @override
  State<WorkbookSetupPage> createState() => _WorkbookSetupPageState();
}

class _WorkbookSetupPageState extends State<WorkbookSetupPage> {
  bool busy = false;
  String? error;
  Record? linked;
  Future<Object?> _prepare() async {
    // Only a random setup request identifier is stored, never Google credentials.
    final api = widget.w.api;
    final scope = 'workbook-setup.${widget.w.user.id}';
    String? requestId;
    if (api is ApiGateway) requestId = await api.vault.read(scope);
    requestId ??= List.generate(
      24,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    if (api is ApiGateway) await api.vault.write(scope, requestId);
    return api.preview('/workbook/prepare', {'requestId': requestId});
  }

  Future<void> _connect(Record options) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final safeIds = jsonOf(
        jsonDecode(await connectGoogleWorkbook(jsonEncode(options.json))),
      );
      final result = Record(
        jsonOf(await widget.w.api.preview('/workbook/connect', safeIds)),
      );
      if (mounted) setState(() => linked = result);
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Shop workbook',
    body: ResourceView(
      load: _prepare,
      builder: (context, value, reload) {
        final r = linked ?? Record(jsonOf(value));
        return BodyList(
          children: [
            Text(
              r.flag('linked')
                  ? 'Your shop workbook'
                  : 'One shop. Your own workbook.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            const Text(
              'A private reporting copy of customers, stock, sales, purchases, money and LenDen. Firebase remains the primary record; changing Sheet cells does not change shop balances.',
            ),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse('https://invora-shop.web.app/privacy.html'),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('Privacy & data use'),
            ),
            const SizedBox(height: 16),
            if (r.flag('linked')) ...[
              Text('Linked owner: ${r.text('ownerEmail')}'),
              const SizedBox(height: 8),
              const InfoBox(
                'Automatic updates continue after setup. Allow a few minutes for the first full report. Check Data & recovery for the last confirmed revision.',
              ),
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(r.text('workbookUrl')),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Open shop workbook'),
              ),
            ] else if (!kIsWeb) ...[
              const InfoBox(
                'Connect once in your browser: sign in to Invora, then open Workspace → Data & recovery → Connect Google Sheets. The workbook will then also appear here.',
              ),
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://invora-shop.web.app'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_browser),
                label: const Text('Open web setup'),
              ),
            ] else if (r.flag('pendingGoogleOrigin')) ...[
              const InfoBox(
                'Google workbook setup is still being connected to this new address. Existing workbook updates continue. You can complete setup at the previous secure address using the same shop account.',
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse('https://smartplaza-12656.web.app'),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_browser),
                label: const Text('Open compatible Google setup'),
              ),
            ] else if (!r.flag('configured')) ...[
              InfoBox(
                r.text(
                  'message',
                  'Google Drive setup needs attention from Invora support. Your shop data is still saved in Firebase.',
                ),
              ),
            ] else ...[
              KeyValue('Workbook name', r.text('workbookName')),
              KeyValue('Google account', r.text('ownerEmail')),
              const SizedBox(height: 12),
              const InfoBox(
                'Google will ask permission to create this workbook in your Drive. Invora shares only this file with its reporting account so automatic updates can continue. Your other Drive files are not requested. No invitation email is sent.',
              ),
              if (error != null) InfoBox(error!, error: true),
              FilledButton.icon(
                onPressed: busy ? null : () => _connect(r),
                icon: const Icon(Icons.link),
                label: Text(busy ? 'Connecting…' : 'Connect Google Sheets'),
              ),
            ],
          ],
        );
      },
    ),
  );
}
