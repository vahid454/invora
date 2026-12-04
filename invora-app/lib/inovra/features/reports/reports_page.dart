import 'package:material_ui/material_ui.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../data/report_service.dart';
import '../../presentation/components.dart';
import '../../presentation/export_actions.dart';

class ReportsPage extends StatefulWidget {
  final ShopController controller;
  const ReportsPage({super.key, required this.controller});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  DateTime? from, to;
  String provider = 'All providers';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final sales = c.data.sales
          .where(
            (s) =>
                (from == null ||
                    isoDate(s.date).compareTo(isoDate(from!)) >= 0) &&
                (to == null || isoDate(s.date).compareTo(isoDate(to!)) <= 0) &&
                (provider == 'All providers' || s.financeProvider == provider),
          )
          .toList();
      final value = sales.fold(
        Money.zero,
        (sum, s) => sum + s.settlement.total,
      );
      final receipts = sales.fold(
        Money.zero,
        (sum, s) => sum + s.settlement.actualReceipts,
      );
      final finance = sales.fold(Money.zero, (sum, s) => sum + s.finance);
      return Scaffold(
        appBar: AppBar(title: const Text('Reports')),
        body: PageList(
          children: [
            const PageHeading(
              eyebrow: 'The bigger picture',
              title: 'Know your numbers.',
              subtitle: 'Clear reports. Useful exports. Less guesswork.',
            ),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sales period',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                        label: Text(
                          from == null ? 'From date' : dayLabel(from),
                        ),
                        onPressed: () async {
                          final d = await pickBusinessDate(
                            context,
                            from ?? DateTime.now(),
                          );
                          if (d != null && mounted) {
                            setState(() {
                              from = d;
                              if (to != null && to!.isBefore(d)) to = d;
                            });
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                        label: Text(to == null ? 'To date' : dayLabel(to)),
                        onPressed: () async {
                          final d = await pickBusinessDate(
                            context,
                            to ?? DateTime.now(),
                          );
                          if (d != null && mounted) {
                            setState(() {
                              to = d;
                              if (from != null && from!.isAfter(d)) from = d;
                            });
                          }
                        },
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          from = null;
                          to = null;
                          provider = 'All providers';
                        }),
                        child: const Text('All time'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(provider),
                    initialValue: provider,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Finance provider',
                    ),
                    items: ['All providers', ...financeProviders]
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setState(() => provider = v!),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AdaptivePair(
              first: MetricCard(
                label: 'Sales value',
                value: rupees(value),
                icon: Icons.trending_up_rounded,
                detail: '${sales.length} matching invoices',
                dark: true,
              ),
              second: MetricCard(
                label: 'Recorded receipts',
                value: rupees(receipts),
                icon: Icons.payments_outlined,
                detail: 'Actual payment on these sales',
              ),
            ),
            const SizedBox(height: 16),
            SurfaceCard(
              child: Column(
                children: [
                  DetailLine('Finance company share', rupees(finance)),
                  DetailLine(
                    'Available stock cost',
                    rupees(c.data.stockValue),
                    strong: true,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Stock cost includes tax as entered. Finance amounts are invoice tags; provider settlements are not recorded here.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            const SectionHeading('Ready to hand over'),
            ActionTile(
              icon: Icons.receipt_long_outlined,
              title: 'Sales register',
              subtitle:
                  'Selected dates & finance provider · ${sales.length} rows',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportDetailPage(
                    controller: c,
                    report: ShopReportService().sales(sales),
                  ),
                ),
              ),
            ),
            ActionTile(
              icon: Icons.inventory_2_outlined,
              title: 'Inventory register',
              subtitle: 'All current stock records · dates, IMEI and cost',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportDetailPage(
                    controller: c,
                    report: ShopReportService().inventory(c.data.stock),
                  ),
                ),
              ),
            ),
            ActionTile(
              icon: Icons.assignment_outlined,
              title: 'A4 collection sheet',
              subtitle: 'Current outstanding dues · original dates & contacts',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportDetailPage(
                    controller: c,
                    report: ShopReportService().collection(
                      const LedgerFilter().apply(c.data.accounts),
                    ),
                  ),
                ),
              ),
            ),
            const Notice(
              'Use LenDen’s Export action for a collection sheet with its name, original-date and amount filters. Sales-period filters above apply only to sales reports.',
            ),
          ],
        ),
      );
    },
  );
}

class ReportDetailPage extends StatelessWidget {
  final ShopController controller;
  final ReportDocument report;
  const ReportDetailPage({
    super.key,
    required this.controller,
    required this.report,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(report.title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeading(title: report.title, subtitle: report.summary),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => exportReport(
                            context,
                            report,
                            controller.identity!,
                            pdf: true,
                            demo: controller.repository.isDemo,
                          ),
                          icon: const Icon(Icons.print_outlined),
                          label: const Text('A4 PDF / print'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => exportReport(
                            context,
                            report,
                            controller.identity!,
                            pdf: false,
                            demo: controller.repository.isDemo,
                          ),
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('CSV'),
                        ),
                      ],
                    ),
                    const SectionHeading('Included records'),
                    if (report.rows.isEmpty)
                      const EmptyState(
                        title: 'No matching records',
                        detail: 'Change the report filters to include records.',
                      ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.builder(
                itemCount: report.rows.length,
                itemBuilder: (ctx, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SurfaceCard(
                    child: Column(
                      children: [
                        for (var col = 0; col < report.headers.length; col++)
                          if (report.rows[i][col].isNotEmpty)
                            DetailLine(
                              report.headers[col],
                              report.rows[i][col],
                              strong: col == 0,
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
