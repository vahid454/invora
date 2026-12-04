import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/shop_models.dart';

class ReportDocument {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final String summary;
  const ReportDocument(this.title, this.headers, this.rows, this.summary);
}

/// Export receives already-filtered records. It never reads a page of widgets
/// or re-queries unfiltered data. Each unpaid origin has its own dated row.
class ShopReportService {
  static Future<pw.ThemeData>? _fonts;
  static Future<pw.ThemeData> _theme() => _fonts ??= (() async {
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
    );
    return pw.ThemeData.withFont(base: regular, bold: bold);
  })();
  ReportDocument balances(List<CustomerAccount> accounts) => ReportDocument(
    'Customer balances',
    [
      'Original unpaid date',
      'Customer',
      'Phone',
      'Address',
      'Lena hai INR',
      'Dena hai INR',
      'Contact status',
    ],
    accounts
        .map(
          (a) => [
            a.ledger.oldestUnpaidDate?.iso ?? '',
            a.customer.name,
            [
              a.customer.phone,
              a.customer.otherPhone,
            ].where((p) => p.isNotEmpty).join(' / '),
            a.customer.address,
            a.ledger.lenaHai.decimal,
            a.ledger.denaHai.decimal,
            a.customer.safety == CustomerSafety.clear
                ? 'Allowed'
                : 'Do not contact',
          ],
        )
        .toList(),
    '${accounts.length} matching accounts | Given and received money in one balance',
  );

  ReportDocument collection(List<CustomerAccount> accounts) {
    final rows = <List<String>>[];
    var total = Money.zero;
    for (final account in accounts) {
      if (!account.ledger.balance.isPositive) continue;
      total += account.ledger.lenaHai;
      for (final origin in account.ledger.unpaidOrigins) {
        final source = account.ledger.entries.firstWhere(
          (e) => e.id == origin.entryId,
        );
        rows.add([
          origin.originalDate.iso,
          account.customer.name,
          [
            account.customer.phone,
            account.customer.otherPhone,
          ].where((p) => p.isNotEmpty).join(' / '),
          account.customer.address,
          source.note,
          origin.remaining.decimal,
          account.customer.safety == CustomerSafety.clear
              ? 'Call / collect'
              : 'Do not contact',
        ]);
      }
    }
    rows.sort((a, b) {
      final d = a[0].compareTo(b[0]);
      return d == 0 ? a[1].compareTo(b[1]) : d;
    });
    return ReportDocument(
      'Collection sheet',
      [
        'Original date',
        'Customer',
        'Contact',
        'Address',
        'Reference',
        'INR due',
        'Contact status',
      ],
      rows,
      'Total to collect: INR ${total.decimal} | ${accounts.where((a) => a.ledger.balance.isPositive).length} customers',
    );
  }

  ReportDocument inventory(List<StockItem> stock) => ReportDocument(
    'Inventory register',
    [
      'Purchase date',
      'Item',
      'Category',
      'Brand',
      'IMEI / serial',
      'Variant',
      'Status',
      'Cost INR',
    ],
    stock
        .map(
          (s) => [
            s.purchaseDate == null ? '' : isoDate(s.purchaseDate!),
            s.name,
            s.category,
            s.brand,
            s.identity,
            '${s.storage} ${s.color}'.trim(),
            s.sold ? 'Sold' : 'In stock',
            s.cost.decimal,
          ],
        )
        .toList(),
    '${stock.length} physical items | Cost includes tax as entered',
  );

  ReportDocument sales(List<SaleRecord> sales) => ReportDocument(
    'Sales register',
    [
      'Sale date',
      'Invoice',
      'Customer',
      'Phone',
      'Item',
      'Finance provider',
      'Total INR',
      'Received INR',
      'Customer due at posting INR',
    ],
    sales
        .map(
          (s) => [
            isoDate(s.date),
            s.number,
            s.customerName,
            s.phone,
            s.itemName,
            s.financeProvider,
            s.settlement.total.decimal,
            s.settlement.actualReceipts.decimal,
            s.settlement.customerDue.decimal,
          ],
        )
        .toList(),
    '${sales.length} sales | Amounts in INR',
  );

  Uint8List csv(ReportDocument report) {
    String cell(String value) {
      var text = value.replaceAll('\u0000', '');
      if (RegExp(r'^\s*[=+@-]').hasMatch(text)) text = "'$text";
      return '"${text.replaceAll('"', '""')}"';
    }

    return Uint8List.fromList(
      utf8.encode(
        '\uFEFF${[report.headers, ...report.rows].map((r) => r.map(cell).join(',')).join('\r\n')}\r\n',
      ),
    );
  }

  Future<Uint8List> pdf(
    ReportDocument report,
    ShopIdentity shop, {
    bool demo = false,
  }) async {
    final document = pw.Document(theme: await _theme());
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(28),
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 16),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                shop.shopName,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 5),
              pw.Text(
                '${demo ? 'DEMO - SAMPLE DATA | ' : ''}${report.title} | ${isoDate(DateTime.now())}',
              ),
              pw.SizedBox(height: 8),
              pw.Text(report.summary, style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        ),
        footer: (c) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Inovra | Internal shop report',
              style: const pw.TextStyle(fontSize: 8),
            ),
            pw.Text(
              'Page ${c.pageNumber} / ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
        ),
        build: (_) => [
          if (report.rows.isEmpty)
            pw.Text('No records match these filters.')
          else
            pw.TableHelper.fromTextArray(
              headers: report.headers,
              data: report.rows,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF183F31),
              ),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.all(7),
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF1F4EE),
              ),
              border: pw.TableBorder.all(color: PdfColors.grey300, width: .4),
            ),
        ],
      ),
    );
    return document.save();
  }

  Future<Uint8List> invoice(
    SaleRecord sale,
    ShopIdentity shop, {
    bool demo = false,
  }) async {
    final doc = pw.Document(theme: await _theme());
    pw.Widget line(String a, String b, {bool bold = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(a),
          pw.Text(
            b,
            style: pw.TextStyle(
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => [
          pw.Text(
            shop.shopName,
            style: pw.TextStyle(
              fontSize: 28,
              fontWeight: pw.FontWeight.bold,
              color: const PdfColor.fromInt(0xFF183F31),
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(demo ? 'DEMO SALES INVOICE - SAMPLE DATA' : 'SALES INVOICE'),
          pw.SizedBox(height: 20),
          line('Invoice number', sale.number),
          line('Date', isoDate(sale.date)),
          if (sale.financeProvider.isNotEmpty)
            line('Finance provider', sale.financeProvider),
          pw.Divider(color: PdfColors.grey300),
          pw.SizedBox(height: 14),
          pw.Text('BILL TO'),
          pw.SizedBox(height: 6),
          pw.Text(
            sale.customerName,
            style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold),
          ),
          if (sale.phone.isNotEmpty) pw.Text(sale.phone),
          if (sale.address.isNotEmpty) pw.Text(sale.address),
          pw.SizedBox(height: 24),
          pw.TableHelper.fromTextArray(
            headers: ['Description of goods / items', 'Qty', 'Amount INR'],
            data: [
              [
                '${sale.itemName}${sale.identity.isEmpty ? '' : '\nIMEI / serial: ${sale.identity}'}\nService Center Warranty',
                '${sale.quantity}',
                sale.subtotal.decimal,
              ],
            ],
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF183F31),
            ),
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.all(12),
            columnWidths: {
              0: const pw.FlexColumnWidth(5),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(2),
            },
            border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
          ),
          pw.SizedBox(height: 20),
          if (sale.discount.isPositive)
            line('Discount INR', sale.discount.decimal),
          line('TOTAL INR', sale.settlement.total.decimal, bold: true),
          if (sale.financeProvider.isEmpty) ...[
            line('Received INR', sale.settlement.actualReceipts.decimal),
            line(
              'Customer balance at posting INR',
              sale.settlement.customerDue.decimal,
            ),
          ],
          pw.SizedBox(height: 34),
          pw.Divider(color: PdfColors.grey300),
          pw.SizedBox(height: 12),
          pw.Text(
            'Service Center Warranty',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Warranty is covered by the brand or its authorised service partner, not the shop. Please visit the authorised service centre for warranty claims.',
            style: const pw.TextStyle(fontSize: 10, lineSpacing: 4),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Thank you for shopping with ${shop.shopName}.',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
        footer: (c) => pw.Text(
          'Generated with Inovra | ${c.pageNumber} / ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8),
        ),
      ),
    );
    return doc.save();
  }
}
