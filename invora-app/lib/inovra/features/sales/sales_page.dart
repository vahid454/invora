import 'package:material_ui/material_ui.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../presentation/components.dart';
import '../stock/stock_page.dart';
import 'sale_form.dart';

class SellPage extends StatefulWidget {
  final ShopController controller;
  const SellPage({super.key, required this.controller});
  @override
  State<SellPage> createState() => _SellPageState();
}

class _SellPageState extends State<SellPage> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final items = c.data.stock
        .where((s) => !s.sold && s.matches(query))
        .toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          key: const PageStorageKey('sell-scroll'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeading(
                      eyebrow: 'The counter is open',
                      title: 'Ready to sell.',
                      subtitle: 'Find the exact item. Add your customer. Make the bill.',
                      action: OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => InvoiceListPage(controller: c),
                          ),
                        ),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Sales & invoices'),
                      ),
                    ),
                    SearchBox(
                      label: 'Search name, IMEI or serial',
                      onChanged: (v) => setState(() => query = v),
                      trailing: IconButton(
                        tooltip: 'Scan to find item',
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final result = await scanIdentity(context);
                          if (result != null && mounted) {
                            setState(() => query = result);
                          }
                        },
                      ),
                    ),
                    SectionHeading('${items.length} available items'),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              SliverToBoxAdapter(
                child: EmptyState(
                  title: 'No matching stock',
                  detail:
                      'Check the identity or receive the item before billing.',
                  action: c.identity?.isOwner == true
                      ? FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReceiveStockPage(controller: c),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Receive stock'),
                        )
                      : null,
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, i) => StockCard(
                  item: items[i],
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SaleFormPage(controller: c, item: items[i]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class InvoiceListPage extends StatefulWidget {
  final ShopController controller;
  const InvoiceListPage({super.key, required this.controller});
  @override
  State<InvoiceListPage> createState() => _InvoiceListPageState();
}

class _InvoiceListPageState extends State<InvoiceListPage> {
  String query = '', finance = 'All providers';
  DateTime? from, to;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final items = widget.controller.data.sales.where((s) {
        final text = '${s.customerName} ${s.phone} ${s.number} ${s.itemName}'
            .toLowerCase();
        return text.contains(query.toLowerCase()) &&
            (finance == 'All providers' || s.financeProvider == finance) &&
            (from == null || isoDate(s.date).compareTo(isoDate(from!)) >= 0) &&
            (to == null || isoDate(s.date).compareTo(isoDate(to!)) <= 0);
      }).toList();
      return Scaffold(
        appBar: AppBar(title: const Text('Sales & invoices')),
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
                        const PageHeading(
                          title: 'Every sale, clearly.',
                          subtitle: 'Find a bill by customer, phone or invoice number.',
                        ),
                        SearchBox(
                          label: 'Find invoice or customer',
                          onChanged: (v) => setState(() => query = v),
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          initialValue: finance,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Finance provider',
                          ),
                          items: ['All providers', ...financeProviders]
                              .map(
                                (s) =>
                                    DropdownMenuItem(value: s, child: Text(s)),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => finance = v!),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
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
                              label: Text(
                                to == null ? 'To date' : dayLabel(to),
                              ),
                              onPressed: () async {
                                final d = await pickBusinessDate(
                                  context,
                                  to ?? DateTime.now(),
                                );
                                if (d != null && mounted) {
                                  setState(() {
                                    to = d;
                                    if (from != null && from!.isAfter(d)) {
                                      from = d;
                                    }
                                  });
                                }
                              },
                            ),
                            if (from != null || to != null)
                              TextButton(
                                onPressed: () => setState(() {
                                  from = null;
                                  to = null;
                                }),
                                child: const Text('Reset dates'),
                              ),
                          ],
                        ),
                        SectionHeading('${items.length} invoices'),
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      title: 'No invoices found',
                      detail: 'Try a different search, finance provider or date range.',
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) => SaleCard(
                      sale: items[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => InvoiceDetailPage(
                            sale: items[i],
                            controller: widget.controller,
                          ),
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
    },
  );
}

class SaleCard extends StatelessWidget {
  final SaleRecord sale;
  final VoidCallback onTap;
  const SaleCard({super.key, required this.sale, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: InovraTheme.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sale.number,
                style: const TextStyle(
                  fontSize: 11,
                  letterSpacing: .6,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                sale.customerName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${sale.itemName} · ${dayLabel(sale.date)}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    rupees(sale.settlement.total),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: InovraTheme.ink,
                    ),
                  ),
                  StatusPill(
                    sale.financeProvider.isNotEmpty
                        ? sale.financeProvider
                        : sale.settlement.customerDue.isPositive
                        ? 'Part paid'
                        : 'Paid',
                    warning: sale.settlement.customerDue.isPositive,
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
