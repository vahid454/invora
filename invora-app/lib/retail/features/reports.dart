import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../domain/gateway.dart' show RetailFailure;
import '../presentation/design.dart';
import '../scanning/scan_input.dart';
import '../presentation/money_views.dart';
import '../presentation/retail_components.dart';
import '../presentation/business_charts.dart';
import '../presentation/workspace_views.dart';
import 'parties.dart';
import 'purchases.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';
import 'add_item.dart';
import 'sales.dart' show CheckoutPage, InvoicesPage;
import 'ledger.dart' show LiveLedgerPage;
import 'operations.dart';

Future<void> scanForSale(BuildContext context, Workspace w) async {
  final input = await readItem(context, (c) => scan(c, allowBoxPayload: true));
  if (input == null || !context.mounted) return;
  final code = input.code;
  if (code.isEmpty && input.label != null) {
    final added = await navigate<StockSelection>(
      context,
      AddItemPage(w: w, initialLabel: input.label),
    );
    if (added != null && context.mounted) {
      await navigate(context, CheckoutPage(w: w, initial: added));
    }
    return;
  }
  try {
    final r = Record(
      jsonOf(
        await w.api.get('/inventory/scan', query: w.query({'value': code})),
      ),
    );
    final unit = r.text('kind') == 'unit' ? r.child('unit') : null;
    if (unit != null && unit.text('status') != 'InStock') {
      throw const FormatException('This device is not available to sell.');
    }
    final scannedProduct = r.child('product');
    final p = scannedProduct.id.isNotEmpty
        ? scannedProduct
        : Record(
            jsonOf(await w.api.get('/products/${r.text('productVariantId')}')),
          );
    if (unit == null && p.flag('serialized')) {
      throw const FormatException(
        'Scan the individual device IMEI or serial label.',
      );
    }
    if (!context.mounted) return;
    await navigate(
      context,
      CheckoutPage(w: w, initial: StockSelection(p, unit ?? p, unit?.id)),
    );
  } catch (e) {
    if (!context.mounted) return;
    if (e is RetailFailure &&
        e.status == 404 &&
        !code.startsWith('INVORA:') &&
        w.can('inventory.adjust') &&
        await confirm(
          context,
          'Item not found',
          'Add this item with its scanned identity, then continue billing?',
          'Add item',
        )) {
      if (!context.mounted) return;
      final added = await navigate<StockSelection>(
        context,
        AddItemPage(w: w, initialCode: code, initialLabel: input.label),
      );
      if (added != null && context.mounted) {
        await navigate(context, CheckoutPage(w: w, initial: added));
      }
    } else if (context.mounted) {
      toast(context, failureMessage(e));
    }
  }
}

class OverviewPage extends StatefulWidget {
  final Workspace w;
  final VoidCallback sell, ledger, stock;
  const OverviewPage({
    super.key,
    required this.w,
    required this.sell,
    required this.ledger,
    required this.stock,
  });
  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  Workspace get w => widget.w;
  String period = 'Today';
  String get periodFrom {
    final now = DateTime.now();
    return switch (period) {
      'Yesterday' => day(now.subtract(const Duration(days: 1))),
      'This week' => day(now.subtract(Duration(days: now.weekday - 1))),
      'This month' => day(DateTime(now.year, now.month)),
      _ => today(),
    };
  }

  String get periodTo => period == 'Yesterday' ? periodFrom : today();
  @override
  Widget build(BuildContext context) => ResourceView(
    key: ValueKey(w.branchId),
    refreshToken: '${w.revision}-${w.refreshRevision}-$period',
    load: () => w.api.get(
      '/dashboard/summary',
      query: w.query({'from': periodFrom, 'to': periodTo}),
    ),
    builder: (c, raw, reload) {
      final r = Record(jsonOf(raw));
      final canSell = w.can('sales.create');
      final canPurchase = w.can('purchase.create');
      final canScan = canSell && w.can('inventory.view');
      final secondaryActionStyle = OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFF9ABFB6)),
      );
      final saleAction = OutlinedButton.icon(
        style: secondaryActionStyle,
        onPressed: widget.sell,
        icon: const Icon(Icons.point_of_sale_outlined),
        label: const Text('New sale'),
      );
      final purchaseAction = OutlinedButton.icon(
        style: secondaryActionStyle,
        onPressed: () => navigate(c, PurchaseEditor(w: w)),
        icon: const Icon(Icons.move_to_inbox_outlined),
        label: const Text('Purchase'),
      );
      final transactionActions = canSell && canPurchase
          ? Pair(compact: true, first: saleAction, second: purchaseAction)
          : canSell
          ? saleAction
          : purchaseAction;
      final scanAction = FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFB5F2DD),
          foregroundColor: const Color(0xFF123E34),
        ),
        onPressed: () => scanForSale(c, w),
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text('Scan & bill'),
      );

      return BodyList(
        maxWidth: Ui.maxContent,
        children: [
          if (canSell || canPurchase) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Ui.radius),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF123E34), Color(0xFF115B54)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: canScan
                    ? LayoutBuilder(
                        builder: (context, box) => box.maxWidth >= 600
                            ? Pair(
                                first: scanAction,
                                second: transactionActions,
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  scanAction,
                                  const SizedBox(height: 8),
                                  transactionActions,
                                ],
                              ),
                      )
                    : transactionActions,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ShortcutGrid(
            actions: [
              if (w.can('inventory.adjust'))
                ShopShortcut(
                  'Bulk stock',
                  Icons.add_box_outlined,
                  () => navigate(c, AddItemPage(w: w)),
                ),
              if (w.can('reports.view'))
                ShopShortcut(
                  'Reports',
                  Icons.bar_chart_rounded,
                  () => navigate(
                    c,
                    ReportsPage(
                      w: w,
                      initialFrom: periodFrom,
                      initialTo: periodTo,
                    ),
                  ),
                ),
              if (w.can('customers.view'))
                ShopShortcut(
                  'Customers',
                  Icons.people_alt_rounded,
                  () => navigate(c, PartiesPage(w: w)),
                ),
              if (w.can('sales.view'))
                ShopShortcut(
                  'Invoices',
                  Icons.receipt_long_rounded,
                  () => navigate(c, InvoicesPage(w: w)),
                ),
            ],
          ),
          const Section('Statistics'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final choice in [
                  'Today',
                  'Yesterday',
                  'This week',
                  'This month',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text(
                        switch (choice) {
                          'This week' => 'Week',
                          'This month' => 'Month',
                          _ => choice,
                        },
                        semanticsLabel: choice,
                        style: const TextStyle(fontSize: 12),
                      ),
                      showCheckmark: false,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      selected: period == choice,
                      onSelected: (_) => setState(() => period = choice),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '${displayDate(periodFrom)} – ${displayDate(periodTo)} · This branch',
              style: Theme.of(c).textTheme.bodySmall,
            ),
          ),
          SummaryGrid(
            minWidth: 160,
            children: [
              MetricCard(
                label: period == 'Today' ? 'SALES TODAY' : 'Net sales',
                value: inr(r.money('netSales')),
                icon: Icons.point_of_sale_rounded,
                caption:
                    '${r.integer('invoices')} invoices · ${r.integer('phonesSold')} phones sold',
                onTap: w.can('sales.view')
                    ? () => navigate(
                        c,
                        InvoicesPage(
                          w: w,
                          initialFrom: periodFrom,
                          initialTo: periodTo,
                        ),
                      )
                    : null,
              ),
              if (r.json.containsKey('purchaseValue'))
                MetricCard(
                  label: 'Purchase value',
                  value: inr(r.money('purchaseValue')),
                  icon: Icons.move_to_inbox_rounded,
                  caption:
                      '${r.integer('purchaseInvoices')} completed purchases',
                  onTap: () => navigate(
                    c,
                    PurchasesPage(
                      w: w,
                      initialFrom: periodFrom,
                      initialTo: periodTo,
                    ),
                  ),
                ),
              if (r.json.containsKey('operatingProfit'))
                MetricCard(
                  label: 'Operating profit',
                  value: inr(r.money('operatingProfit')),
                  icon: Icons.insights_outlined,
                  tint: Pro.green,
                  caption: 'After recorded expenses and stock losses; before income tax',
                  onTap: () => navigate(
                    c,
                    ReportsPage(
                      w: w,
                      initialFrom: periodFrom,
                      initialTo: periodTo,
                    ),
                  ),
                ),
              if (r.json.containsKey('grossProfit'))
                MetricCard(
                  label: 'Gross profit',
                  value: inr(r.money('grossProfit')),
                  icon: Icons.trending_up_rounded,
                  tint: Pro.green,
                  caption: 'Sales less cost of sold items, before expenses',
                ),
              if (w.can('expenses.view'))
                MetricCard(
                  label: 'Expenses',
                  value: inr(r.money('expenses')),
                  icon: Icons.south_east_rounded,
                  tint: Pro.red,
                  onTap: () => navigate(
                    c,
                    ExpensesPage(
                      w: w,
                      initialFrom: periodFrom,
                      initialTo: periodTo,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Pair(
            compact: true,
            equalHeight: true,
            first: MetricCard(
              label: period == 'Today' ? 'Received today' : 'Money received',
              value: inr(r.money('paymentsReceived')),
              caption: 'Customer receipts, net of refunds',
              icon: Icons.south_west_rounded,
              tint: Pro.green,
              onTap: () => navigate(
                c,
                PaymentsPage(w: w, from: periodFrom, to: periodTo),
              ),
            ),
            second: MetricCard(
              label: 'Devices in stock',
              value:
                  '${r.integer('availableDevices')} ${r.integer('availableDevices') == 1 ? 'unit' : 'units'}',
              caption: '${r.integer('quantityStock')} quantity items',
              icon: Icons.smartphone_rounded,
              onTap: () => navigate(
                c,
                InventoryPage(
                  w: w,
                  initialStatus: 'InStock',
                  grouped: false,
                  initialStockKind: 'unit',
                ),
              ),
            ),
          ),
          ...[
            const Section('Needs attention'),
            ResourceView(
              load: () => w.api.get('/dashboard/actions', query: w.query()),
              builder: (ctx, value, retry) {
                final actions = Record(jsonOf(value)).records('actions');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (actions.isEmpty)
                      const Panel(
                        child: Text(
                          'No urgent follow-ups in this branch. Open LenDen or Stock to review all records.',
                        ),
                      ),
                    for (final a in actions)
                      MenuTile(
                        title: a.text('title'),
                        subtitle: a.text('subtitle'),
                        icon: a.text('kind') == 'collection'
                            ? Icons.person_outline_rounded
                            : a.text('kind') == 'repair'
                            ? Icons.build_circle_outlined
                            : Icons.inventory_2_outlined,
                        onTap: () {
                          if (a.text('kind') == 'repair') {
                            navigate(
                              ctx,
                              RepairDetail(w: w, id: a.text('jobId')),
                            );
                          } else if (a.text('kind') == 'stock') {
                            navigate(
                              ctx,
                              InventoryPage(
                                w: w,
                                initialProductId: a.text('productVariantId'),
                                grouped: false,
                              ),
                            );
                          } else {
                            navigate(
                              ctx,
                              Screen(
                                title: 'Customer collection',
                                body: LiveLedgerPage(
                                  w: w,
                                  initialSearch: a.text('title'),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Pair(
              compact: true,
              first: OutlinedButton.icon(
                onPressed: widget.ledger,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Collect dues'),
              ),
              second: w.can('shifts.use')
                  ? OutlinedButton.icon(
                      onPressed: () => navigate(c, ShiftsPage(w: w)),
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: const Text('My shift'),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
          if (w.user.owner) ...[
            const Section('Money picture'),
            MoneyPicture(r: r),
            const Section('Payment methods'),
            PaymentBoard(
              rows: r.records('methods'),
              onMethod: (m) => navigate(
                c,
                PaymentsPage(w: w, from: periodFrom, to: periodTo, method: m),
              ),
            ),
            const SizedBox(height: 12),
            MetricCard(
              label: period == 'Today'
                  ? 'Assigned to finance today'
                  : 'Assigned to finance',
              value: inr(r.money('financeAssigned')),
              caption: 'Not confirmation of payout',
              icon: Icons.account_balance_outlined,
              onTap: () => navigate(
                c,
                ReportsPage(
                  w: w,
                  initialView: 'Finance',
                  initialFrom: periodFrom,
                  initialTo: periodTo,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Pair(
              compact: true,
              first: FilledButton.tonalIcon(
                onPressed: () => navigate(
                  c,
                  ReportsPage(
                    w: w,
                    initialFrom: periodFrom,
                    initialTo: periodTo,
                  ),
                ),
                icon: const Icon(Icons.insights_rounded, size: 18),
                label: const Text('Business pulse'),
              ),
              second: OutlinedButton.icon(
                onPressed: () => navigate(c, OwnerReviewPage(w: w)),
                icon: const Icon(Icons.fact_check_outlined, size: 18),
                label: const Text('Owner review'),
              ),
            ),
          ],
        ],
      );
    },
  );
}

class ReportsPage extends StatefulWidget {
  final Workspace w;
  final String initialView;
  final String? initialFrom, initialTo;
  const ReportsPage({
    super.key,
    required this.w,
    this.initialView = 'Business',
    this.initialFrom,
    this.initialTo,
  });
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late String from =
          widget.initialFrom ??
          day(DateTime(DateTime.now().year, DateTime.now().month)),
      to = widget.initialTo ?? today();
  late String view = widget.initialView;
  String dimension = 'model';
  String category = '', brand = '', finance = '', staff = '';
  Json get reportQuery => {
    'from': from,
    'to': to,
    'category': category,
    'brand': brand,
    'finance': finance,
    'actorId': staff,
  };
  Future<void> filters(Record options) async {
    var cat = category, br = brand, fi = finance, st = staff;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Report filters', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: cat,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All categories'),
                  ),
                  for (final v in {
                    ...widget.w.categories.map((c) => c.name),
                    ...((options.json['categories'] as List?) ?? []).map(
                      (c) => c.toString(),
                    ),
                    if (cat.isNotEmpty) cat,
                  })
                    DropdownMenuItem(value: v, child: Text(v)),
                ],
                onChanged: (v) => change(() => cat = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: br,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Brand'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All brands')),
                  for (final v in {
                    ...widget.w.brands.map((c) => c.name),
                    ...((options.json['brands'] as List?) ?? []).map(
                      (c) => c.toString(),
                    ),
                    if (br.isNotEmpty) br,
                  })
                    DropdownMenuItem(value: v, child: Text(v)),
                ],
                onChanged: (v) => change(() => br = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: fi,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Finance provider',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All providers'),
                  ),
                  for (final v in providers)
                    DropdownMenuItem(value: v, child: Text(v)),
                ],
                onChanged: (v) => change(() => fi = v!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: st,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sale posted by'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('All staff')),
                  for (final v in options.records('staff'))
                    DropdownMenuItem(value: v.id, child: Text(v.name)),
                ],
                onChanged: (v) => change(() => st = v!),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  setState(() {
                    category = cat;
                    brand = br;
                    finance = fi;
                    staff = st;
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Apply filters'),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    category = '';
                    brand = '';
                    finance = '';
                    staff = '';
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Clear filters'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Business pulse',
    body: ResourceView(
      key: ValueKey(widget.w.branchId),
      refreshToken:
          '$from-$to-$view-$category-$brand-$finance-$staff-${widget.w.revision}',
      load: () => widget.w.api.get(
        view == 'GST'
            ? '/reports/gst'
            : view == 'Stock'
            ? '/reports/operations'
            : '/reports/business',
        query: widget.w.query(reportQuery),
      ),
      builder: (c, raw, reload) {
        final r = Record(jsonOf(raw));
        return BodyList(
          maxWidth: Ui.maxContent,
          children: [
            Text(
              'Know what moves your shop.',
              style: Theme.of(c).textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => filters(r.child('filterOptions')),
              icon: const Icon(Icons.tune_rounded),
              label: Text(
                [
                      category,
                      brand,
                      finance,
                      if (staff.isNotEmpty) 'Staff selected',
                    ].where((s) => s.isNotEmpty).isEmpty
                    ? 'Filter category, brand, finance or staff'
                    : [
                        category,
                        brand,
                        finance,
                        if (staff.isNotEmpty) 'Staff selected',
                      ].where((s) => s.isNotEmpty).join(' · '),
              ),
            ),
            if (category.isNotEmpty ||
                brand.isNotEmpty ||
                finance.isNotEmpty ||
                staff.isNotEmpty)
              const InfoBox(
                'Sales, returns and receipts show whole matching invoices, including other items in mixed baskets. Receipts include only those linked to matching invoices. Current balances and expenses remain branch-wide; stock uses category and brand.',
              ),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await showDateRangePicker(
                  context: c,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                  initialDateRange: DateTimeRange(
                    start: DateTime.parse(from),
                    end: DateTime.parse(to),
                  ),
                );
                if (d != null && mounted) {
                  setState(() {
                    from = day(d.start);
                    to = day(d.end);
                  });
                }
              },
              icon: const Icon(Icons.date_range_outlined, size: 18),
              label: Text(
                '${displayDate(from)} – ${displayDate(to)}',
                style: TextStyle(fontSize: 12),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final x in ['Today', '7 days', 'This month'])
                  ActionChip(
                    label: Text(x),
                    onPressed: () => setState(() {
                      to = today();
                      from = x == 'Today'
                          ? to
                          : x == '7 days'
                          ? day(
                              DateTime.now().subtract(const Duration(days: 6)),
                            )
                          : day(
                              DateTime(
                                DateTime.now().year,
                                DateTime.now().month,
                              ),
                            );
                    }),
                  ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final v in [
                    'Business',
                    'Growth',
                    'Payments',
                    'Finance',
                    'Stock',
                    'GST',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(v),
                        selected: view == v,
                        onSelected: (_) => setState(() => view = v),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (view == 'Business') ...[
              Pair(
                compact: true,
                first: MetricCard(
                  label: 'Net sales',
                  value: inr(r.money('netSales')),
                  icon: Icons.trending_up_rounded,
                  caption: 'After returns · includes GST',
                ),
                second: MetricCard(
                  label: 'Phones sold',
                  value: '${r.integer('phonesSold')}',
                  icon: Icons.smartphone_rounded,
                  caption:
                      '${r.integer('unitsSold')} total units · ${r.integer('invoices')} invoices',
                ),
              ),
              const SizedBox(height: 12),
              Pair(
                compact: true,
                first: MetricCard(
                  label: 'Received at checkout',
                  value: inr(r.money('downPaymentReceived')),
                  icon: Icons.south_west_rounded,
                  tint: Pro.green,
                  caption: 'Financed invoices · this period',
                ),
                second: MetricCard(
                  label: 'Finance assigned',
                  value: inr(r.money('financeAssigned')),
                  icon: Icons.account_balance_outlined,
                  caption: 'After finance credits · not cash',
                ),
              ),
              const SizedBox(height: 12),
              MoneyPicture(r: r),
              if (r.optionalMoney('operatingProfit') != null) ...[
                KeyValue(
                  'Operating profit',
                  inr(r.money('operatingProfit')),
                  strong: true,
                ),
                Text(
                  r.text('profitBasis'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 10),
              const InfoBox(
                'Sales and receipts follow the selected period. Outstanding balances and stock show the current position.',
              ),
            ],
            if (view == 'Growth') ...[
              DropdownButtonFormField<String>(
                initialValue: dimension,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Break down sales by',
                ),
                items: const [
                  DropdownMenuItem(value: 'model', child: Text('Model')),
                  DropdownMenuItem(value: 'category', child: Text('Category')),
                  DropdownMenuItem(value: 'brand', child: Text('Brand')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                ],
                onChanged: (v) => setState(() => dimension = v!),
              ),
              const SizedBox(height: 12),
              BusinessChart(
                title: 'Sales by $dimension',
                caption: 'Net sales · selected period · includes returns',
                values: [
                  for (final item in r.child('breakdowns').records(dimension))
                    ChartValue(
                      item.text('label'),
                      item.money('netSales').paise,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final item in r.child('breakdowns').records(dimension))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => navigate(
                      c,
                      InvoicesPage(
                        w: widget.w,
                        initialFrom: from,
                        initialTo: to,
                        initialProductId: dimension == 'model' ? item.id : null,
                        initialBrand: dimension == 'brand' ? item.id : null,
                        initialCategory: dimension == 'category'
                            ? item.id
                            : null,
                        initialStaff: dimension == 'staff' ? item.id : null,
                      ),
                    ),
                    child: Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.text('label'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Pro.text(context),
                            ),
                          ),
                          KeyValue(
                            '${item.integer('quantity')} units',
                            inr(item.money('netSales')),
                            strong: true,
                          ),
                          if (item.optionalMoney('grossProfit') != null)
                            KeyValue(
                              'Gross profit · excl. GST',
                              inr(item.money('grossProfit')),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              const InfoBox(
                'Sales follow the selected period and include returns in that period. Open a row to see matching invoices; a return may relate to an earlier invoice.',
              ),
              MetricCard(
                label: 'Customer ledger receipts',
                value: inr(r.money('collectionsReceived')),
                caption: 'Gross receipts in this period',
                icon: Icons.south_west_rounded,
                tint: Pro.green,
              ),
              if (r.optionalMoney('inventoryLossCost') != null)
                KeyValue(
                  'Noncash inventory write-offs',
                  inr(r.money('inventoryLossCost')),
                ),
            ],
            if (view == 'Payments') ...[
              MetricCard(
                label: 'Customer receipts, net',
                value: inr(r.money('paymentsReceived')),
                icon: Icons.wallet_outlined,
                caption: 'Received less refunds · this period',
                tint: Pro.green,
              ),
              const SizedBox(height: 14),
              PaymentBoard(
                showReceiptsChart: true,
                rows: r.records('methods'),
                onMethod: (m) => navigate(
                  c,
                  PaymentsPage(w: widget.w, from: from, to: to, method: m),
                ),
              ),
            ],
            if (view == 'Finance') ...[
              MetricCard(
                label: 'Assigned to providers',
                value: inr(r.money('financeAssigned')),
                icon: Icons.account_balance_outlined,
                caption: 'Not confirmation of provider settlement',
              ),
              const SizedBox(height: 14),
              if (r.records('financeProviders').isEmpty)
                const Empty(
                  title: 'No financed invoices',
                  message:
                      'Change the reporting period or issue a financed sale.',
                ),
              for (final f in r.records('financeProviders'))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Tag(f.text('provider')),
                            const Spacer(),
                            Text(
                              '${f.integer('invoices')} invoices',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          inr(f.money('assigned')),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Pro.text(context),
                          ),
                        ),
                        const Text(
                          'Assigned after finance credits',
                          style: TextStyle(fontSize: 12),
                        ),
                        const Divider(),
                        KeyValue('Invoice value', inr(f.money('invoiceValue'))),
                        KeyValue(
                          'Customer paid at checkout',
                          inr(f.money('receivedAtCheckout')),
                        ),
                      ],
                    ),
                  ),
                ),
              const InfoBox(
                'Only the unpaid cash down payment goes into customer LenDen. Provider payouts are tagged separately and tracked offline.',
              ),
            ],
            if (view == 'Stock') ...[
              Pair(
                compact: true,
                first: MetricCard(
                  label: 'Available devices',
                  value:
                      '${r.integer('availableDevices')} ${r.integer('availableDevices') == 1 ? 'unit' : 'units'}',
                  icon: Icons.smartphone_rounded,
                ),
                second: MetricCard(
                  label: 'Quantity items',
                  value: '${r.integer('quantityStock')}',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
              const Section('Stock age · current inventory'),
              BusinessChart(
                title: 'Inventory ageing',
                caption:
                    'Current device counts, not sales in the selected period',
                money: false,
                values: [
                  for (final item in r.records('aging'))
                    ChartValue(item.text('label'), item.integer('devices')),
                ],
              ),

              for (final a in r.records('aging'))
                Panel(
                  child: KeyValue(
                    a.text('label'),
                    '${a.integer('devices')} devices',
                    strong: true,
                  ),
                ),
              if (r.records('daily').isNotEmpty) ...[
                const SizedBox(height: 12),
                BusinessChart(
                  title: 'Daily net sales',
                  caption: 'Recorded transaction dates · includes returns',
                  kind: BusinessChartKind.line,
                  values: [
                    for (final item in r.records('daily'))
                      ChartValue(
                        displayDate(item.text('date')),
                        item.money('netSales').paise,
                      ),
                  ],
                ),
              ],
              const Section('Best sellers · selected period'),
              for (final p in r.records('topProducts'))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.text('description'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Pro.text(context),
                          ),
                        ),
                        KeyValue(
                          '${p.integer('quantity')} units',
                          inr(p.money('netSales')),
                          strong: true,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (view == 'GST') ...[
              const Section('GST on sales'),
              for (final g in r.records('sales')) gstCard(g),
              const Section('Reversed on returns'),
              for (final g in r.records('creditNotes')) gstCard(g),
              const InfoBox(
                'Internal GST summary. Review with your accountant before filing.',
              ),
            ],
            if (widget.w.can('reports.export')) ...[
              const Section('Export records'),
              OutlinedButton.icon(
                onPressed: () => document(
                  c,
                  widget.w,
                  '/reports/business/pdf',
                  'Business pulse $from to $to',
                  query: reportQuery,
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('A4 business summary'),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final x in [
                    ('sales', 'Sales'),
                    ('purchases', 'Purchases'),
                    ('payments', 'Payments'),
                    ('inventory', 'Inventory'),
                  ])
                    OutlinedButton.icon(
                      onPressed: () => document(
                        c,
                        widget.w,
                        '/exports/${x.$1}',
                        '${x.$2} $from to $to',
                        query: x.$1 == 'sales' || x.$1 == 'payments'
                            ? reportQuery
                            : x.$1 == 'inventory'
                            ? {'category': category, 'brand': brand}
                            : {'from': from, 'to': to},
                        csv: true,
                      ),
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: Text('${x.$2} CSV'),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
  Widget gstCard(Record g) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Panel(
      child: Column(
        children: [
          KeyValue(
            'HSN ${g.text('hsn')}',
            'GST ${g.text('rate')}%',
            strong: true,
          ),
          KeyValue('Taxable', inr(g.money('taxable'))),
          KeyValue('CGST', inr(g.money('cgst'))),
          KeyValue('SGST / UTGST', inr(g.money('sgst'))),
          KeyValue('IGST', inr(g.money('igst'))),
        ],
      ),
    ),
  );
}

class PaymentsPage extends StatelessWidget {
  final Workspace w;
  final String? from, to;
  final int? method;
  const PaymentsPage({
    super.key,
    required this.w,
    this.from,
    this.to,
    this.method,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Payment history',
    body: PagedRecords(
      workspace: w,
      path: '/payments',
      filters: {'from': from, 'to': to, 'method': method},
      searchLabel: 'Customer, supplier, phone or reference',
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Tag(
                    r.text('direction') == 'In' ? 'Received' : 'Paid',
                    color: r.text('direction') == 'In' ? Pro.green : Pro.blue,
                  ),
                  if (r.flag('reversed')) const Tag('Reversed', color: Pro.red),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                r.text('partyName'),
                style: Theme.of(c).textTheme.titleMedium,
              ),
              KeyValue(
                methods[r.integer('method')] ?? r.text('method'),
                inr(r.money('amount')),
                strong: true,
              ),
              Text(
                '${displayDate(r.text('businessDate'))} · ${r.text('reference')}',
              ),
              if (r.text('note').isNotEmpty) Text(r.text('note')),
              if (r.records('allocations').isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'Applied to original dues',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final a in r.records('allocations'))
                  KeyValue(
                    '${displayDate(a.text('originalDate'))} · ${a.text('label')}',
                    '${inr(a.money('amount'))} · left ${inr(a.money('remainingAfter'))}',
                  ),
                const Text(
                  'Balances shown are immediately after this receipt.',
                  style: TextStyle(fontSize: 11),
                ),
              ],
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => document(
                      c,
                      w,
                      '/payments/${r.id}/receipt/pdf',
                      'Payment receipt',
                    ),
                    icon: const Icon(Icons.receipt_outlined, size: 18),
                    label: const Text('Receipt'),
                  ),
                  if ((w.user.owner || r.text('partyType') == 'Supplier') &&
                      w.can('payments.reverse') &&
                      r.json['canReverse'] != false &&
                      !r.flag('isReversed') &&
                      !r.flag('reversed') &&
                      r.text('reversesPaymentId').isEmpty)
                    TextButton(
                      onPressed: () async {
                        final reason = await reasonDialog(
                          c,
                          'Reverse this payment',
                        );
                        if (reason == null) return;
                        if (!c.mounted) return;
                        try {
                          await w.command('/payments/${r.id}/reverse', {
                            'reason': reason,
                          });
                          reload();
                        } catch (e) {
                          if (c.mounted) toast(c, failureMessage(e));
                        }
                      },
                      child: const Text('Reverse error'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<String?> reasonDialog(BuildContext context, String title) async {
  final c = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        decoration: const InputDecoration(labelText: 'Reason (required)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
          },
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  c.dispose();
  return result;
}

class ExpensesPage extends StatelessWidget {
  final Workspace w;
  final String? initialFrom, initialTo;
  const ExpensesPage({
    super.key,
    required this.w,
    this.initialFrom,
    this.initialTo,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Expenses',
    body: PagedRecords(
      workspace: w,
      path: '/expenses',
      filters: {'from': initialFrom, 'to': initialTo},
      searchLabel: 'Description or category',
      header: [
        if (initialFrom != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${displayDate(initialFrom!)} – ${displayDate(initialTo ?? initialFrom!)}',
            ),
          ),
        FilledButton.icon(
          onPressed: () => navigate(context, ExpenseEditor(w: w)),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Record expense'),
        ),
        const SizedBox(height: 16),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.text('description'),
                style: Theme.of(c).textTheme.titleMedium,
              ),
              KeyValue(
                r.text('category'),
                inr(r.money('amount')),
                strong: true,
              ),
              Text(displayDate(r.text('businessDate'))),
            ],
          ),
        ),
      ),
    ),
  );
}

class ExpenseEditor extends StatefulWidget {
  final Workspace w;
  const ExpenseEditor({super.key, required this.w});
  @override
  State<ExpenseEditor> createState() => _ExpenseEditorState();
}

class _ExpenseEditorState extends State<ExpenseEditor> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final category = TextEditingController(),
      description = TextEditingController(),
      amount = TextEditingController();
  String date = today();
  int method = 1;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    category.dispose();
    description.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Record expense',
    bottom: FilledButton(
      onPressed: busy
          ? null
          : () async {
              if (!form.currentState!.validate()) return;
              setState(() => busy = true);
              try {
                await widget.w.command('/expenses', {
                  'branchId': widget.w.branchId,
                  'category': category.text.trim(),
                  'description': description.text.trim(),
                  'amount': fieldMoney(amount).decimal,
                  'method': method,
                  'businessDate': date,
                }, key: keyId);
                if (mounted && context.mounted) Navigator.pop(context);
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: Text(busy ? 'Saving…' : 'Record expense'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: category,
                  validator: requiredValue,
                  decoration: const InputDecoration(
                    labelText: 'Category *',
                    hintText: 'Rent, electricity, salary…',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: description,
                  validator: requiredValue,
                  decoration: const InputDecoration(labelText: 'Description *'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: amount,
                  keyboardType: decimalKeyboard,
                  validator: (v) => moneyError(v, positive: true),
                  decoration: const InputDecoration(labelText: 'Amount (₹) *'),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: method,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Paid by'),
                  items: methods.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => method = v!),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await chooseDate(context, date);
                    if (d != null && mounted) setState(() => date = d);
                  },
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text(displayDate(date)),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class TransfersPage extends StatelessWidget {
  final Workspace w;
  const TransfersPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Stock transfers',
    body: ResourceView(
      load: () => w.api.get('/stock-transfers', query: w.query()),
      builder: (c, raw, reload) => BodyList(
        children: [
          if (w.branches.length > 1)
            FilledButton.icon(
              onPressed: () async {
                await navigate(c, TransferEditor(w: w));
                reload();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Dispatch stock'),
            )
          else
            const InfoBox(
              'Transfers move stock between your branches. Add another branch in the owner configuration first.',
            ),
          const SizedBox(height: 16),
          for (final t in recordsOf(raw))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag(t.text('status')),
                    const SizedBox(height: 10),
                    Text(
                      t.text('number'),
                      style: Theme.of(c).textTheme.titleMedium,
                    ),
                    Text(t.text('note')),
                    if ([
                      'InTransit',
                      'PartiallyReceived',
                    ].contains(t.text('status')))
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () async {
                              if (!await confirm(
                                c,
                                'Receive transferred stock?',
                                'Confirm every outstanding item has arrived at the destination branch.',
                                'Receive all',
                              )) {
                                return;
                              }
                              try {
                                await w.command(
                                  '/stock-transfers/${t.id}/receive',
                                  {},
                                );
                                reload();
                              } catch (e) {
                                if (c.mounted) toast(c, failureMessage(e));
                              }
                            },
                            child: const Text('Receive all'),
                          ),
                          TextButton(
                            onPressed: () async {
                              final reason = await reasonDialog(
                                c,
                                'Cancel remaining transfer',
                              );
                              if (reason == null) return;
                              try {
                                await w.command(
                                  '/stock-transfers/${t.id}/cancel',
                                  {'reason': reason},
                                );
                                reload();
                              } catch (e) {
                                if (c.mounted) toast(c, failureMessage(e));
                              }
                            },
                            child: const Text('Cancel remainder'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class TransferEditor extends StatefulWidget {
  final Workspace w;
  const TransferEditor({super.key, required this.w});
  @override
  State<TransferEditor> createState() => _TransferEditorState();
}

class _TransferEditorState extends State<TransferEditor> {
  final keyId = newCommandId();
  final note = TextEditingController();
  final List<StockSelection> items = [];
  String? destination, error;
  bool busy = false;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Dispatch transfer',
    bottom: FilledButton(
      onPressed: busy
          ? null
          : () async {
              if (destination == null || items.isEmpty) {
                setState(() => error = 'Choose a destination and add items.');
                return;
              }
              if (!await confirm(
                context,
                'Dispatch stock?',
                'Items will be in transit until received by the destination branch.',
                'Dispatch',
              )) {
                return;
              }
              setState(() => busy = true);
              try {
                await widget.w.command('/stock-transfers', {
                  'fromBranchId': widget.w.branchId,
                  'toBranchId': destination,
                  'note': note.text.trim(),
                  'items': [
                    for (final s in items)
                      {
                        'productVariantId': s.product.id,
                        'stockUnitId': s.unitId,
                        'quantity': 1,
                      },
                  ],
                }, key: keyId);
                if (mounted && context.mounted) Navigator.pop(context);
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: Text(busy ? 'Dispatching…' : 'Dispatch stock'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        DropdownButtonFormField<String>(
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Destination branch *'),
          items: widget.w.branches
              .where((b) => b.id != widget.w.branchId)
              .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
              .toList(),
          onChanged: (v) => setState(() => destination = v),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: note,
          decoration: const InputDecoration(labelText: 'Transfer note'),
        ),
        const Section('Items · one unit per line'),
        for (final s in items)
          MenuTile(
            title: s.product.name,
            subtitle: s.stock.strings('identifiers').join(' · '),
            icon: Icons.inventory_2_outlined,
            onTap: () => setState(() => items.remove(s)),
          ),
        OutlinedButton.icon(
          onPressed: () async {
            final s = await navigate<StockSelection>(
              context,
              InventoryPage(w: widget.w, choosing: true),
            );
            if (s != null && mounted && context.mounted) {
              if (s.unitId != null && items.any((i) => i.unitId == s.unitId)) {
                toast(context, 'Phone already added.');
                return;
              }
              setState(() => items.add(s));
            }
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add stock item'),
        ),
      ],
    ),
  );
}
