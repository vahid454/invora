import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:printing/printing.dart';

import '../data/report_service.dart';
import '../domain/shop_models.dart';
import 'components.dart';

String _fileName(String title) {
  final safe = title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '-');
  return safe.substring(0, safe.length > 100 ? 100 : safe.length);
}

Future<void> exportReport(
  BuildContext context,
  ReportDocument document,
  ShopIdentity shop, {
  required bool pdf,
  bool demo = false,
}) async {
  try {
    final service = ShopReportService();
    if (pdf) {
      final bytes = await service.pdf(document, shop, demo: demo);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(document.title)),
            body: PdfPreview(
              build: (_) async => bytes,
              canChangePageFormat: false,
              canChangeOrientation: false,
              allowPrinting: true,
              allowSharing: true,
              pdfFileName:
                  '${demo ? 'DEMO-' : ''}${_fileName(document.title)}-${isoDate(DateTime.now())}.pdf',
            ),
          ),
        ),
      );
    } else {
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/${demo ? 'DEMO-' : ''}${_fileName(document.title)}-${isoDate(DateTime.now())}.csv',
      );
      await file.writeAsBytes(service.csv(document), flush: true);
      final result = await OpenFile.open(file.path, type: 'text/csv');
      if (result.type != ResultType.done && context.mounted) {
        showMessage(
          context,
          'CSV created. Install a spreadsheet app to open CSV files.',
        );
      }
    }
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'Could not prepare this export. Please try again.');
    }
  }
}

Future<void> openInvoice(
  BuildContext context,
  SaleRecord sale,
  ShopIdentity shop, {
  bool demo = false,
}) async {
  try {
    final bytes = await ShopReportService().invoice(sale, shop, demo: demo);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Invoice')),
          body: PdfPreview(
            build: (_) async => bytes,
            canChangePageFormat: false,
            canChangeOrientation: false,
            pdfFileName: '${_fileName(sale.number)}.pdf',
          ),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'Could not prepare the invoice. Please try again.');
    }
  }
}
