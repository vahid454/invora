import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../application/shop_controller.dart';
import '../../presentation/components.dart';
import '../stock/stock_page.dart';
import '../sales/sales_page.dart';
import '../sales/sale_form.dart';
import '../reports/reports_page.dart';

class TodayPage extends StatelessWidget {
  final ShopController controller;
  final ValueChanged<int> changeTab;
  const TodayPage({
    super.key,
    required this.controller,
    required this.changeTab,
  });
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final data = c.data;
    return PageList(
      children: [
        PageHeading(
          eyebrow: DateFormat('EEEE, d MMMM').format(DateTime.now()),
          title: 'A good day\nfor your business.',
          subtitle:
              '${c.identity!.shopName} · Welcome, ${c.identity!.name.split(' ').first}.',
        ),
        MetricCard(
          label: 'Customer dues · lena hai',
          value: rupees(data.receivable),
          icon: Icons.account_balance_wallet_outlined,
          detail:
              '${data.accounts.where((a) => a.ledger.balance.isPositive).length} accounts to collect from',
          dark: true,
        ),
        const SizedBox(height: 12),
        AdaptivePair(
          first: MetricCard(
            label: 'Stock at cost',
            value: rupees(data.stockValue),
            icon: Icons.inventory_2_outlined,
            detail: 'Tax-inclusive purchase value',
          ),
          second: MetricCard(
            label: 'Available items',
            value: '${data.stock.where((s) => !s.sold).length}',
            icon: Icons.widgets_outlined,
            detail: '${data.stock.where((s) => s.sold).length} sold items',
          ),
        ),
        const SectionHeading('At your fingertips'),
        AdaptivePair(
          first: FilledButton.icon(
            onPressed: () => changeTab(2),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New sale'),
          ),
          second: OutlinedButton.icon(
            onPressed: () => changeTab(3),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: const Text('Open LenDen'),
          ),
        ),
        const SizedBox(height: 16),
        if (c.identity!.isOwner)
          ActionTile(
            icon: Icons.add_box_outlined,
            title: 'Receive stock',
            subtitle: 'One place for purchases and inventory',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReceiveStockPage(controller: c),
              ),
            ),
          ),
        ActionTile(
          icon: Icons.bar_chart_rounded,
          title: 'Reports & exports',
          subtitle: 'Your shop numbers, ready to share',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => ReportsPage(controller: c)),
          ),
        ),
        SectionHeading(
          'Recent sales',
          action: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => InvoiceListPage(controller: c),
              ),
            ),
            child: const Text('View all'),
          ),
        ),
        if (data.sales.isEmpty)
          const EmptyState(
            title: 'Your next sale starts here',
            detail: 'Receive stock, then select an item from Sell.',
            icon: Icons.receipt_long_outlined,
          ),
        for (final s in data.sales.take(3))
          SaleCard(
            sale: s,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => InvoiceDetailPage(sale: s, controller: c),
              ),
            ),
          ),
      ],
    );
  }
}
