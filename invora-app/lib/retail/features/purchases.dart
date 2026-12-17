import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'add_item.dart';
import 'inventory.dart' show StockSelection;
import 'parties.dart';
import 'sales.dart' show DraftPost;

class PurchasesPage extends StatelessWidget {
  final Workspace w;
  final String? initialFrom, initialTo;
  const PurchasesPage({
    super.key,
    required this.w,
    this.initialFrom,
    this.initialTo,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Purchases',
    body: PagedRecords(
      workspace: w,
      path: '/purchases',
      desktopColumns: const [
        'Purchase',
        'Supplier invoice',
        'Original date',
        'Status',
        'Total',
      ],
      desktopCells: (r) => [
        r.text('number', 'Purchase draft'),
        r.text('supplierInvoice'),
        displayDate(r.text('businessDate')),
        r.text('status'),
        inr(r.money('total')),
      ],
      onDesktopOpen: (c, r, reload) async {
        await navigate(c, PurchaseDetail(w: w, id: r.id));
        reload();
      },
      filters: {'from': initialFrom, 'to': initialTo},
      searchLabel: 'Supplier invoice / purchase number',
      header: [
        if (initialFrom != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${displayDate(initialFrom!)} – ${displayDate(initialTo ?? initialFrom!)}',
            ),
          ),
        FilledButton.icon(
          onPressed: () => navigate(context, PurchaseEditor(w: w)),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Receive a purchase'),
        ),
        const SizedBox(height: 16),
      ],
      row: (c, r, reload) => MenuTile(
        title: r.text('number', 'Purchase draft'),
        subtitle:
            '${displayDate(r.text('businessDate'))} · ${r.text('status')} · ${inr(r.money('total'))}',
        icon: Icons.inventory_2_outlined,
        onTap: () async {
          await navigate(c, PurchaseDetail(w: w, id: r.id));
          reload();
        },
      ),
    ),
  );
}

class PurchaseDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const PurchaseDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Purchase details',
    body: ResourceView(
      load: () => w.api.get('/purchases/$id'),
      builder: (c, raw, reload) {
        final dto = Record(jsonOf(raw));
        final r = Record({...dto.child('purchase').json, ...dto.json});
        return BodyList(
          children: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tag(r.text('status')),
                  const SizedBox(height: 12),
                  Text(
                    r.text('number'),
                    style: Theme.of(c).textTheme.titleLarge,
                  ),
                  KeyValue('Supplier invoice', r.text('supplierInvoice')),
                  KeyValue(
                    'Original date',
                    displayDate(r.text('businessDate')),
                  ),
                  KeyValue('Total', inr(r.money('total')), strong: true),
                ],
              ),
            ),
            const Section('Received items'),
            for (final p in r.records('items'))
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.text('description', p.text('productVariantId'))),
                    KeyValue('Quantity', p.text('quantity')),
                    KeyValue('Cost', inr(p.money('unitCost'))),
                  ],
                ),
              ),
            if (r.text('status') == 'Draft')
              DraftPost(w: w, path: '/purchases/$id/complete', onDone: reload),
          ],
        );
      },
    ),
  );
}

class PurchaseEditor extends StatefulWidget {
  final Workspace w;
  const PurchaseEditor({super.key, required this.w});
  @override
  State<PurchaseEditor> createState() => _PurchaseEditorState();
}

class _PurchaseEditorState extends State<PurchaseEditor> {
  final invoice = TextEditingController();
  final keyId = newCommandId();
  Record? supplier, quote;
  String date = today(),
      source = 'Purchase',
      draft = '',
      purchasePricing = 'GstInclusive';
  String? error;
  final List<Record> lines = [];
  bool busy = false;
  @override
  void dispose() {
    invoice.dispose();
    super.dispose();
  }

  Json payload() => {
    'branchId': widget.w.branchId,
    'supplierId': supplier?.id,
    'supplierInvoice': invoice.text.trim(),
    'purchaseTaxMode': purchasePricing == 'Flat' ? 'Flat' : 'Gst',
    'businessDate': date,
    'items': [
      for (final l in lines)
        {
          'productVariantId': l.child('product').id,
          'quantity': l.integer('quantity'),
          'unitCost': l.text('unitCost'),
          'discount': '0.00',
          'taxInclusive': purchasePricing != 'GstExclusive',
          'devices': l.json['devices'] ?? [],
        },
    ],
  };
  Future<void> add() async {
    if (source == 'Opening stock') {
      final added = await navigate<StockSelection>(
        context,
        AddItemPage(w: widget.w),
      );
      if (added != null && mounted) Navigator.pop(context);
      return;
    }
    final result = await navigate<List<Record>>(
      context,
      AddItemPage(w: widget.w, purchaseLine: true),
    );
    if (result != null && mounted) {
      setState(() {
        lines.addAll(result);
        quote = null;
      });
    }
  }

  Future<void> review() async {
    if (lines.isEmpty || supplier == null || invoice.text.trim().isEmpty) {
      setState(
        () => error =
            'Choose the supplier, enter their invoice number and add stock.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.w.api.preview('/purchases/quote', payload());
      if (mounted) setState(() => quote = Record(jsonOf(r)));
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> post() async {
    if (quote == null || busy) return;
    if (!await confirm(
      context,
      'Receive this purchase?',
      'Stock and the supplier payable will be posted together. Check all identities and the invoice total.',
      'Receive stock',
    )) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (draft.isEmpty) {
        final r = Record(
          jsonOf(
            await widget.w.command('/purchases', {
              ...payload(),
              if (quote!.text('quoteToken').isNotEmpty)
                'quoteToken': quote!.text('quoteToken'),
            }, key: '$keyId-draft'),
          ),
        );
        draft = r.id;
      }
      await widget.w.command('/purchases/$draft/complete', {
        if (quote!.text('quoteToken').isNotEmpty)
          'quoteToken': quote!.text('quoteToken'),
      }, key: '$keyId-complete');
      if (!mounted) return;
      toast(context, 'Purchase received. Stock and supplier account updated.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Receive stock',
    bottom: source == 'Opening stock'
        ? null
        : FilledButton(
            onPressed: busy
                ? null
                : quote == null
                ? review
                : post,
            child: Text(
              busy
                  ? 'Please wait…'
                  : quote == null
                  ? 'Review purchase'
                  : 'Confirm & receive',
            ),
          ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        const InfoBox(
          'Product models describe what you sell. Receiving stock adds the actual quantity or individual phones, with their IMEI, colour and memory.',
        ),
        if (lines.isEmpty)
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'Purchase',
                label: Text('Supplier purchase'),
              ),
              ButtonSegment(
                value: 'Opening stock',
                label: Text('Existing stock'),
              ),
            ],
            selected: {source},
            onSelectionChanged: (v) => setState(() {
              source = v.first;
              quote = null;
            }),
          ),
        const SizedBox(height: 16),
        if (source == 'Purchase')
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: draft.isNotEmpty
                      ? null
                      : () async {
                          final p = await chooseParty(
                            context,
                            widget.w,
                            supplier: true,
                          );
                          if (p != null && mounted) {
                            setState(() {
                              supplier = p;
                              quote = null;
                            });
                          }
                        },
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: Text(supplier?.name ?? 'Choose supplier / add new'),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: purchasePricing,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Supplier bill pricing',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'GstInclusive',
                      child: Text('GST included in cost'),
                    ),
                    DropdownMenuItem(
                      value: 'GstExclusive',
                      child: Text('GST added to cost'),
                    ),
                    DropdownMenuItem(
                      value: 'Flat',
                      child: Text('Flat cost · no supplier GST shown'),
                    ),
                  ],
                  onChanged: draft.isNotEmpty
                      ? null
                      : (v) => setState(() {
                          purchasePricing = v!;
                          quote = null;
                        }),
                ),
                const SizedBox(height: 12),
                const InfoBox(
                  'Supplier tax and sales GST are separate. A flat purchase does not make your later sale GST-free. Sales follow the shop GST registration, item rate and place of supply.',
                ),
                TextField(
                  controller: invoice,
                  enabled: draft.isEmpty,
                  onChanged: (_) => setState(() => quote = null),
                  decoration: const InputDecoration(
                    labelText: 'Supplier invoice number *',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: draft.isNotEmpty
                      ? null
                      : () async {
                          final d = await chooseDate(context, date);
                          if (d != null && mounted) {
                            setState(() {
                              date = d;
                              quote = null;
                            });
                          }
                        },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(displayDate(date)),
                ),
              ],
            ),
          ),
        Section(
          source == 'Purchase'
              ? 'Items on this purchase'
              : 'Receive stock already owned',
        ),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.child('product').name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${l.integer('quantity')} items · ${inr(l.money('unitCost'))} each',
                  ),
                  for (final d in l.records('devices'))
                    Text(
                      [
                        d.text('imei1'),
                        d.text('serial'),
                      ].where((v) => v.isNotEmpty).join(' / '),
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (draft.isEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() {
                        lines.remove(l);
                        quote = null;
                      }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Remove from purchase'),
                    ),
                ],
              ),
            ),
          ),
        if (draft.isEmpty)
          OutlinedButton.icon(
            onPressed: busy ? null : add,
            icon: const Icon(Icons.add_rounded),
            label: Text(
              source == 'Purchase' ? 'Add item / phones' : 'Add existing stock',
            ),
          ),
        if (source == 'Opening stock')
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: InfoBox(
              'Existing stock is saved when you confirm each item. It does not create a supplier bill. Use a supplier purchase when money is owed to a supplier.',
            ),
          ),
        if (quote != null) ...[
          const Section('Server-calculated purchase'),
          Panel(
            child: Column(
              children: [
                KeyValue('Taxable value', inr(quote!.money('taxable'))),
                KeyValue('GST', inr(quote!.money('tax'))),
                KeyValue(
                  'Purchase total',
                  inr(quote!.money('total')),
                  strong: true,
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

class DeviceEntry {
  final imei = TextEditingController(),
      imei2 = TextEditingController(),
      serial = TextEditingController(),
      ram = TextEditingController(),
      storage = TextEditingController(),
      color = TextEditingController();
  void dispose() {
    for (final c in [imei, imei2, serial, ram, storage, color]) {
      c.dispose();
    }
  }

  Json get identity => {
    'imei1': imei.text.trim().isEmpty ? null : imei.text.trim(),
    'imei2': imei2.text.trim().isEmpty ? null : imei2.text.trim(),
    'serial': serial.text.trim().isEmpty ? null : serial.text.trim(),
  };
}

class ReceiptLineEditor extends StatelessWidget {
  final Workspace w;
  final bool opening;
  const ReceiptLineEditor({super.key, required this.w, this.opening = false});
  @override
  Widget build(BuildContext context) =>
      AddItemPage(w: w, purchaseLine: !opening);
}
