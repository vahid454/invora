import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import 'operations.dart';
import 'sales.dart';
import 'inventory.dart';
import 'parties.dart';
import 'settings_staff.dart';
import 'cloud_account.dart';
import 'ledger.dart';

class RecordHistoryPage extends StatelessWidget {
  final Workspace w;
  final String path, title;
  const RecordHistoryPage({
    super.key,
    required this.w,
    required this.path,
    required this.title,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: title,
    body: PagedRecords(
      workspace: w,
      path: path,
      searchLabel: 'Invoice, note, event or amount',
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Tag(r.text('kind')),
                  Text(displayDate(r.text('businessDate'))),
                ],
              ),
              const SizedBox(height: 8),
              Text(r.text('title'), style: Theme.of(c).textTheme.titleMedium),
              Text(r.text('detail')),
              if (['Invoice', 'Return'].contains(r.text('kind')) &&
                  w.can('sales.view'))
                TextButton(
                  onPressed: () =>
                      navigate(c, InvoiceDetail(w: w, id: r.text('sourceId'))),
                  child: const Text('Open invoice'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class DailyClosingPage extends StatelessWidget {
  final Workspace w;
  const DailyClosingPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Daily closing',
    body: PagedRecords(
      workspace: w,
      path: '/daily-closing',
      searchable: false,
      header: [
        FilledButton.icon(
          onPressed: () => navigate(context, ClosingEditor(w: w)),
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('Count & close a day'),
        ),
        const SizedBox(height: 12),
        const InfoBox(
          'Shop-wide actual receipts, payouts and expenses for one business date. Staff shifts remain separate.',
        ),
      ],
      row: (c, r, reload) => MenuTile(
        title: '${displayDate(r.text('businessDate'))} · ${r.text('status')}',
        subtitle:
            'Expected ${inr(r.money('expectedCash'))} · counted ${inr(r.money('actualCash'))}\nDifference ${inr(r.money('difference'))}',
        icon: Icons.fact_check_outlined,
        onTap: () async {
          await navigate(c, ClosingDetail(w: w, id: r.id));
          reload();
        },
      ),
    ),
  );
}

class ClosingEditor extends StatefulWidget {
  final Workspace w;
  final Record? previous;
  const ClosingEditor({super.key, required this.w, this.previous});
  @override
  State<ClosingEditor> createState() => _ClosingEditorState();
}

class _ClosingEditorState extends State<ClosingEditor> {
  final attemptKey = newCommandId();
  final opening = TextEditingController(text: '0.00'),
      actual = TextEditingController(),
      note = TextEditingController(),
      reason = TextEditingController();
  String date = today();
  Record? preview;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    if (widget.previous != null) {
      date = widget.previous!.text('businessDate');
      opening.text = widget.previous!.text('openingCash');
    }
    opening.addListener(invalidate);
  }

  void invalidate() {
    if (mounted) setState(() => preview = null);
  }

  @override
  void dispose() {
    for (final c in [opening, actual, note, reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> review() async {
    setState(() => busy = true);
    try {
      final r = await widget.w.api.get(
        '/daily-closing/preview',
        query: widget.w.query({
          'businessDate': date,
          'openingCash': fieldMoney(opening).decimal,
        }),
      );
      if (mounted) {
        setState(() {
          preview = Record(jsonOf(r));
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    if (preview == null || busy) return;
    if (actual.text.trim().isEmpty) {
      setState(() => error = 'Enter the cash physically counted.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.w.command('/daily-closing', {
        'branchId': widget.w.branchId,
        'businessDate': date,
        'openingCash': fieldMoney(opening).decimal,
        'actualCash': fieldMoney(actual).decimal,
        'previewToken': preview!.text('previewToken'),
        'note': note.text.trim(),
        if (widget.previous != null)
          'expectedRevision': widget.previous!.integer('revision'),
        if (widget.previous != null) 'reason': reason.text.trim(),
      }, key: attemptKey);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Count cash & submit',
    busy: busy,
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.parse(date),
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) {
                    setState(() {
                      date = day(d);
                      preview = null;
                    });
                  }
                },
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(displayDate(date)),
        ),
        TextField(
          controller: opening,
          keyboardType: decimalKeyboard,
          decoration: const InputDecoration(
            labelText: 'Opening cash in drawer (₹)',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: busy ? null : review,
          child: const Text('Review day totals'),
        ),
        if (preview != null) ...[
          const Section('Actual money movements'),
          for (final m in preview!.records('methods'))
            KeyValue(
              methodName(m.integer('method')),
              'In ${inr(m.money('received'))} · out ${inr(m.money('paid'))} · expenses ${inr(m.money('expenses'))}',
            ),
          KeyValue('Net invoiced sales', inr(preview!.money('sales'))),
          KeyValue(
            'Expected cash',
            inr(preview!.money('expectedCash')),
            strong: true,
          ),
          const InfoBox(
            'Sales are invoice value. Cash closing uses actual money movements, including LenDen and finance receipts.',
          ),
          TextField(
            controller: actual,
            keyboardType: decimalKeyboard,
            decoration: const InputDecoration(
              labelText: 'Cash physically counted (₹)',
            ),
          ),
          TextField(
            controller: note,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Closing note / explain any difference',
            ),
          ),
          if (widget.previous != null)
            TextField(
              controller: reason,
              decoration: const InputDecoration(
                labelText: 'Reason for revision *',
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: const Text('Submit for owner review'),
          ),
        ],
      ],
    ),
  );
}

class ClosingDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const ClosingDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Closing record',
    body: ResourceView(
      load: () => w.api.get('/daily-closing/$id', query: w.query()),
      builder: (c, v, reload) {
        final r = Record(jsonOf(v));
        return BodyList(
          children: [
            Tag(r.text('status')),
            Text(
              displayDate(r.text('businessDate')),
              style: Theme.of(c).textTheme.titleLarge,
            ),
            KeyValue('Opening cash', inr(r.money('openingCash'))),
            KeyValue('Expected cash', inr(r.money('expectedCash'))),
            KeyValue('Counted cash', inr(r.money('actualCash'))),
            KeyValue('Difference', inr(r.money('difference')), strong: true),
            Text(r.text('note')),
            Text('Submitted by ${r.text('submittedByName')}'),
            if (r.flag('lateChanges'))
              const InfoBox(
                'Later changes affect this day. Recount and submit a revision before owner review.',
                error: true,
              ),
            if (w.user.owner &&
                r.text('status') == 'Submitted' &&
                !r.flag('lateChanges'))
              FilledButton(
                onPressed: () async {
                  final values = await operationDialog(c, 'Review closing', {
                    'note': 'Owner review note *',
                  });
                  if (values == null) return;
                  try {
                    await w.command('/daily-closing/$id/review', {
                      'branchId': r.text('branchId'),
                      'businessDate': r.text('businessDate'),
                      'openingCash': r.text('openingCash'),
                      'expectedRevision': r.integer('revision'),
                      ...values,
                    });
                    reload();
                  } catch (e) {
                    if (c.mounted) toast(c, failureMessage(e));
                  }
                },
                child: const Text('Mark reviewed'),
              ),
            OutlinedButton(
              onPressed: () async {
                await navigate(c, ClosingEditor(w: w, previous: r));
                reload();
              },
              child: const Text('Recount / submit revision'),
            ),
            const Section('Previous closing versions'),
            for (final old in r.records('versions'))
              KeyValue(
                displayDate(old.text('submittedAtUtc')),
                'Counted ${inr(old.money('actualCash'))} · ${old.text('reason')}',
              ),
            if (r.text('reviewNote').isNotEmpty)
              Text('Owner: ${r.text('reviewNote')}'),
          ],
        );
      },
    ),
  );
}

String methodName(int m) => methods[m] ?? 'Other';

class FinanceWorkspacePage extends StatefulWidget {
  final Workspace w;
  const FinanceWorkspacePage({super.key, required this.w});
  @override
  State<FinanceWorkspacePage> createState() => _FinanceWorkspacePageState();
}

class _FinanceWorkspacePageState extends State<FinanceWorkspacePage> {
  String status = 'pending', provider = '', search = '';
  String? from, to;
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Finance reconciliation',
    body: PagedRecords(
      workspace: widget.w,
      path: '/finance',
      filters: {'status': status, 'provider': provider, 'from': from, 'to': to},
      searchLabel: 'Invoice, provider, customer or reference',
      onSearchChanged: (v) => setState(() => search = v),
      header: [
        const InfoBox(
          'Provider balances are separate from customer LenDen. Recording a receipt here never reduces the customer’s debt.',
        ),
        if (widget.w.can('reports.export'))
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final csv in [false, true])
                OutlinedButton.icon(
                  onPressed: () => document(
                    context,
                    widget.w,
                    csv ? '/finance/export' : '/finance/pdf',
                    'Finance provider balances',
                    csv: csv,
                    query: {
                      'status': status,
                      'provider': provider,
                      'from': from,
                      'to': to,
                      'search': search,
                    },
                  ),
                  icon: Icon(
                    csv
                        ? Icons.table_view_outlined
                        : Icons.picture_as_pdf_outlined,
                  ),
                  label: Text(csv ? 'Export CSV' : 'PDF report'),
                ),
            ],
          ),
        DropdownButtonFormField<String>(
          initialValue: provider,
          decoration: const InputDecoration(labelText: 'Finance provider'),
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('All providers')),
            for (final p in providers)
              DropdownMenuItem(value: p, child: Text(p)),
          ],
          onChanged: (v) => setState(() => provider = v ?? ''),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in {
              'pending': 'Pending',
              'settled': 'Settled',
              'credit': 'Provider credit',
              '': 'All',
            }.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: status == e.key,
                onSelected: (_) => setState(() => status = e.key),
              ),
            OutlinedButton(
              onPressed: () async {
                final d = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (d != null) {
                  setState(() {
                    from = day(d.start);
                    to = day(d.end);
                  });
                }
              },
              child: Text(from == null ? 'Invoice dates' : '$from – $to'),
            ),
            TextButton(
              onPressed: () => setState(() {
                from = null;
                to = null;
                status = 'pending';
              }),
              child: const Text('Reset'),
            ),
          ],
        ),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tag(r.text('provider')),
              Text(r.text('number'), style: Theme.of(c).textTheme.titleMedium),
              Text(
                '${r.text('customer')} · ${displayDate(r.text('businessDate'))}',
              ),
              KeyValue('Assigned after returns', inr(r.money('assigned'))),
              KeyValue('Net provider receipts', inr(r.money('received'))),
              KeyValue(
                r.money('remaining').isNegative
                    ? 'Credit owed to provider'
                    : 'Provider remaining',
                inr(r.money('remaining').absolute),
                strong: true,
              ),
              TextButton(
                onPressed: () async {
                  await navigate(
                    c,
                    FinanceInvoiceDetail(w: widget.w, id: r.id),
                  );
                  reload();
                },
                child: const Text('Receipts & settlement history'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class FinanceInvoiceDetail extends StatefulWidget {
  final Workspace w;
  final String id;
  const FinanceInvoiceDetail({super.key, required this.w, required this.id});
  @override
  State<FinanceInvoiceDetail> createState() => _FinanceInvoiceDetailState();
}

class _FinanceInvoiceDetailState extends State<FinanceInvoiceDetail> {
  Workspace get w => widget.w;
  String get id => widget.id;
  bool saving = false;
  Future<void> settle(Record r, VoidCallback reload) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      if ((await w.api.pending()).any(
        (p) => p['path'] == '/finance/$id/settlements',
      )) {
        if (mounted) {
          toast(
            context,
            'Resolve the existing entry from Pending actions before recording another settlement.',
          );
        }
        return;
      }
      if (!mounted) return;
      final values = await operationDialog(
        context,
        r.money('remaining').isNegative
            ? 'Refund provider credit'
            : 'Record provider receipt',
        {
          'amount': 'Actual amount (₹) *',
          'reference': 'Bank / payment reference *',
          'note': 'Note',
        },
      );
      if (values == null || !mounted) return;
      final method = await showDialog<int>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Payment method'),
          children: [
            for (final m in [1, 2, 3, 4])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, m),
                child: Text(methodName(m)),
              ),
          ],
        ),
      );
      if (method == null || !mounted) return;
      if (!await confirm(
        context,
        'Record actual settlement?',
        '${methodName(method)} · ₹${values['amount']}. This affects the provider balance and daily closing, not customer LenDen.',
        'Record',
      )) {
        return;
      }
      await w.command('/finance/$id/settlements', {
        'branchId': r.text('branchId'),
        'direction': r.money('remaining').isNegative ? 'Out' : 'In',
        'method': method,
        'businessDate': today(),
        ...values,
      }, key: newCommandId());
      reload();
    } catch (e) {
      if (mounted) toast(context, failureMessage(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Provider settlement',
    body: ResourceView(
      load: () => w.api.get('/finance/$id', query: w.query()),
      builder: (c, v, reload) {
        final data = Record(jsonOf(v)), r = data.child('invoice');
        if (r.id.isEmpty) {
          return const Empty(
            title: 'Invoice unavailable',
            message: 'Refresh or check branch access.',
          );
        }
        return BodyList(
          children: [
            Text(
              '${r.text('provider')} · ${r.text('number')}',
              style: Theme.of(c).textTheme.titleLarge,
            ),
            KeyValue('Assigned', inr(r.money('assigned'))),
            KeyValue('Net receipts', inr(r.money('received'))),
            KeyValue('Balance', inr(r.money('remaining')), strong: true),
            if (w.can('finance.settle') && r.money('remaining') != Money.zero)
              FilledButton(
                onPressed: saving ? null : () => settle(r, reload),
                child: Text(
                  r.money('remaining').isNegative
                      ? 'Record actual provider refund'
                      : 'Record actual provider receipt',
                ),
              ),
            const Section('Recorded settlements'),
            for (final s in data.records('settlements'))
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyValue(
                      '${displayDate(s.text('businessDate'))} · ${s.text('direction')}',
                      inr(s.money('amount')),
                    ),
                    Text(
                      '${methodName(s.integer('method'))} · ${s.text('reference')}',
                    ),
                    Text(s.text('note')),
                    if (s.flag('isReversed'))
                      Tag('Corrected · ${s.text('reverseReason')}'),
                    if (w.user.owner && !s.flag('isReversed'))
                      TextButton(
                        onPressed: saving
                            ? null
                            : () async {
                                final values = await operationDialog(
                                  c,
                                  'Correct an erroneous settlement',
                                  {'reason': 'Reason for correction *'},
                                );
                                if (values == null || !c.mounted) return;
                                if (!await confirm(
                                  c,
                                  'Correct this record?',
                                  'Use this for an entry recorded incorrectly. For actual money returned to a provider, record a provider refund. The original entry and reason stay in history.',
                                  'Correct',
                                )) {
                                  return;
                                }
                                try {
                                  await w.command(
                                    '/finance/$id/settlements/${s.id}/reverse',
                                    values,
                                  );
                                  reload();
                                } catch (e) {
                                  if (c.mounted) toast(c, failureMessage(e));
                                }
                              },
                        child: const Text('Correct erroneous entry'),
                      ),
                  ],
                ),
              ),
            TextButton(
              onPressed: () => navigate(c, InvoiceDetail(w: w, id: id)),
              child: const Text('Open invoice'),
            ),
          ],
        );
      },
    ),
  );
}

class OwnerAlertsPage extends StatelessWidget {
  final Workspace w;
  const OwnerAlertsPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Owner attention',
    body: PagedRecords(
      workspace: w,
      path: '/owner-alerts',
      searchable: false,
      emptyTitle: 'No items need your attention',
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(r.text('title'), style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(r.text('detail')),
              if (r.text('recordedAtUtc').isNotEmpty)
                Text(displayDateTime(r.text('recordedAtUtc'))),
              if (r.json['before'] != null && r.json['after'] != null)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('What changed'),
                  children: [
                    for (final entry in r.child('after').json.entries)
                      if (entry.value.toString() !=
                          r.child('before').text(entry.key))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                {
                                      'businessDate': 'Original date',
                                      'amount': 'Amount',
                                      'note': 'Note',
                                      'imei': 'IMEI',
                                      'color': 'Colour',
                                      'ram': 'RAM',
                                      'storage': 'Storage',
                                      'name': 'Item name',
                                      'brand': 'Brand',
                                      'model': 'Model',
                                      'hsn': 'HSN',
                                      'sellingPrice': 'Selling price',
                                    }[entry.key] ??
                                    entry.key,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Before: ${entry.key == 'businessDate' ? displayDate(r.child('before').text(entry.key)) : r.child('before').text(entry.key)}',
                              ),
                              Text(
                                'After: ${entry.key == 'businessDate' ? displayDate(entry.value.toString()) : entry.value}',
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new_outlined),
                label: const Text('Open related records'),
                onPressed: () {
                  final source = r.text('sourceId');
                  final Widget page = switch (r.text('target')) {
                    'invoice' => InvoiceDetail(w: w, id: source),
                    'device' => DeviceDetail(w: w, id: source),
                    'customer' => PartyProfile(
                      w: w,
                      person: Record({'id': source, 'name': 'Customer'}),
                    ),
                    'approvals' => OwnerReviewPage(w: w),
                    'stock' => InventoryPage(w: w),
                    _ => SyncStatusPage(w: w),
                  };
                  navigate(c, page);
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class SetupHealthPage extends StatelessWidget {
  final Workspace w;
  const SetupHealthPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Shop setup & health',
    body: ResourceView(
      load: () => w.api.get('/workspace-health'),
      builder: (c, v, reload) {
        final r = Record(jsonOf(v)), s = r.child('status');
        return BodyList(
          children: [
            Text(
              r.text('shopName'),
              style: Theme.of(c).textTheme.headlineLarge,
            ),
            const Text(
              'Complete the essentials. Staff, stock and opening dues depend on how your shop operates.',
            ),
            for (final check in r.records('checks'))
              MenuTile(
                title: check.text('title'),
                subtitle: check.flag('done')
                    ? 'Configured / records present'
                    : 'Review setup',
                icon: check.flag('done')
                    ? Icons.check_circle_outline
                    : Icons.radio_button_unchecked,
                onTap: () async {
                  final Widget target = switch (check.id) {
                    'shop' || 'tax' => ShopSettingsPage(w: w),
                    'staff' => StaffPage(w: w),
                    'stock' => InventoryPage(w: w),
                    'dues' => RegisterImportPage(w: w),
                    _ => SyncStatusPage(w: w),
                  };
                  await navigate(c, target);
                  reload();
                },
              ),
            const Section('Recovery & sync'),
            KeyValue('Backup schedule', r.text('backupSchedule')),
            KeyValue(
              'Last confirmed backup',
              displayDateTime(s.text('lastBackupUtc', 'Not confirmed')),
            ),
            KeyValue('Workbook', s.text('sheets', 'Not connected')),
            const InfoBox(
              'Cloud backups do not automatically create a physical file on every phone. Use Data & recovery to export an encrypted recovery file.',
            ),
            TextButton(
              onPressed: () => navigate(c, SyncStatusPage(w: w)),
              child: const Text('Open data & recovery'),
            ),
            const Section('Support'),
            const Text(
              'Support: vahidmansuri702@gmail.com\nNever share passwords, verification links or recovery keys. Invite temporary read-only support through Staff & permissions only when needed.',
            ),
            TextButton(
              onPressed: () => navigate(c, StaffPage(w: w)),
              child: const Text('Manage staff / support access'),
            ),
          ],
        );
      },
    ),
  );
}
