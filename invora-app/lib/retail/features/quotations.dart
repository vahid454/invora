import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import 'sales.dart';
import 'operations.dart' show operationDialog;

class QuotationsPage extends StatelessWidget {
  final Workspace w;
  const QuotationsPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Quotations',
    body: PagedRecords(
      workspace: w,
      path: '/quotations',
      desktopColumns: const [
        'Quotation',
        'Customer',
        'Original date',
        'Status',
        'Total',
      ],
      desktopCells: (r) => [
        r.text('number'),
        r.text('customerName'),
        displayDate(r.text('businessDate')),
        r.text('status'),
        inr(r.money('total')),
      ],
      onDesktopOpen: (c, r, reload) async {
        await navigate(c, QuotationDetail(w: w, id: r.id));
        reload();
      },
      searchLabel: 'Customer, phone or quotation',
      header: [
        if (w.can('sales.create'))
          FilledButton.icon(
            onPressed: () =>
                navigate(context, CheckoutPage(w: w, quotation: true)),
            icon: const Icon(Icons.note_add_outlined),
            label: const Text('New quotation'),
          ),
        const SizedBox(height: 12),
        const InfoBox(
          'Share an estimate, then convert it into a reviewed sale. Quotations never change stock or customer balances.',
        ),
      ],
      row: (c, r, reload) => MenuTile(
        title: r.text('number'),
        subtitle:
            '${r.text('customerName')} · ${inr(r.money('total'))}\n${displayDate(r.text('businessDate'))} · ${r.text('status')}',
        icon: Icons.request_quote_outlined,
        onTap: () async {
          await navigate(c, QuotationDetail(w: w, id: r.id));
          reload();
        },
      ),
    ),
  );
}

class QuotationDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const QuotationDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Quotation',
    body: ResourceView(
      load: () => w.api.get('/quotations/$id'),
      builder: (c, raw, reload) {
        final r = Record(jsonOf(raw));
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
                  Text(r.text('customerName')),
                  if (r.text('validUntil').isNotEmpty)
                    Text('Valid until ${displayDate(r.text('validUntil'))}'),
                  Text('Revision ${r.integer('revisionNumber', 1)}'),
                  if (r.json['acceptance'] != null)
                    Text(
                      'Acceptance recorded: ${r.child('acceptance').text('name')} · ${r.child('acceptance').text('channel')}',
                    ),
                  KeyValue(
                    displayDate(r.text('businessDate')),
                    inr(r.money('total')),
                    strong: true,
                  ),
                  if (r.text('note').isNotEmpty) Text(r.text('note')),
                ],
              ),
            ),
            const Section('Estimated items'),
            for (final l in r.records('items'))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.text('description'),
                        style: TextStyle(
                          color: Pro.text(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      KeyValue(
                        'Quantity ${l.integer('quantity')}',
                        inr(l.money('total')),
                      ),
                    ],
                  ),
                ),
              ),
            FilledButton.icon(
              onPressed: () => document(
                c,
                w,
                '/quotations/$id/pdf',
                'Quotation ${r.text('number')}',
              ),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Open / print / share quotation'),
            ),
            const SizedBox(height: 12),
            if (['Open', 'Accepted'].contains(r.text('status')) &&
                w.can('sales.create'))
              OutlinedButton.icon(
                onPressed: () => navigate(
                  c,
                  CheckoutPage(
                    w: w,
                    quotationId: id,
                    quotationRequest: r.child('request').json,
                  ),
                ),
                icon: const Icon(Icons.shopping_cart_checkout_rounded),
                label: const Text('Convert to sale · review first'),
              ),
            if (['Open', 'Accepted'].contains(r.text('status')) &&
                w.can('sales.create'))
              TextButton.icon(
                onPressed: () => navigate(
                  c,
                  CheckoutPage(
                    w: w,
                    quotation: true,
                    quotationId: id,
                    quotationRequest: r.child('request').json,
                  ),
                ),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Create a new revision'),
              ),
            if (r.text('status') == 'Open' && w.can('sales.create'))
              OutlinedButton.icon(
                onPressed: () async {
                  final v = await operationDialog(
                    c,
                    'Record customer acceptance',
                    {
                      'customerName': 'Name of person who agreed *',
                      'channel': 'In person / Phone / WhatsApp *',
                      'note': 'Acceptance note',
                    },
                    values: {
                      'customerName': r.text('customerName'),
                      'channel': 'In person',
                    },
                  );
                  if (v == null) return;
                  try {
                    await w.command('/quotations/$id/accept', v);
                    reload();
                  } catch (e) {
                    if (c.mounted) toast(c, failureMessage(e));
                  }
                },
                icon: const Icon(Icons.task_alt_rounded),
                label: const Text('Record customer acceptance'),
              ),
            if (r.text('supersededBy').isNotEmpty)
              TextButton(
                onPressed: () => navigate(
                  c,
                  QuotationDetail(w: w, id: r.text('supersededBy')),
                ),
                child: const Text('Open newer revision'),
              ),
            if (r.text('revisionOf').isNotEmpty)
              TextButton(
                onPressed: () => navigate(
                  c,
                  QuotationDetail(w: w, id: r.text('revisionOf')),
                ),
                child: const Text('Previous revision'),
              ),
            if (r.text('status') == 'Converted')
              const InfoBox(
                'This quotation has already been converted. Find the posted document in Sales & invoices.',
              ),
          ],
        );
      },
    ),
  );
}
