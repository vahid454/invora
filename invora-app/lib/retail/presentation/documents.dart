import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import 'design.dart';

Future<void> document(
  BuildContext context,
  Workspace w,
  String path,
  String title, {
  Json query = const {},
  bool csv = false,
}) async {
  try {
    final bytes = await w.api.file(path, query: w.query(query));
    if (!context.mounted) return;
    final name = title.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '-');
    final safe =
        '${w.api.isDemo ? 'DEMO-' : ''}${name.substring(0, name.length > 70 ? 70 : name.length)}-${today()}';
    if (csv) {
      final file = XFile.fromData(
        bytes,
        mimeType: 'text/csv',
        name: '$safe.csv',
      );
      if (!context.mounted) return;
      await navigate(
        context,
        Screen(
          title: title,
          body: BodyList(
            children: [
              const Empty(
                title: 'CSV report is ready',
                message: 'Use Share / save file to download the report or open it in your spreadsheet app.',
                icon: Icons.table_view_outlined,
              ),
              OutlinedButton.icon(
                onPressed: () => SharePlus.instance.share(
                  ShareParams(
                    files: [file],
                    fileNameOverrides: ['$safe.csv'],
                    title: title,
                    subject: title,
                  ),
                ),
                icon: const Icon(Icons.ios_share_outlined),
                label: const Text('Share / save file'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Reports contain customer or shop information. Choose the recipient in the system share sheet.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      );
    } else {
      if (bytes.length < 4 || String.fromCharCodes(bytes.take(4)) != '%PDF') {
        throw const FormatException('A PDF was not returned. Please retry.');
      }
      await navigate(
        context,
        Screen(
          title: title,
          body: PdfPreview(
            build: (_) async => bytes,
            canChangePageFormat: false,
            canChangeOrientation: false,
            pdfFileName: '$safe.pdf',
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) toast(context, failureMessage(e));
  }
}
