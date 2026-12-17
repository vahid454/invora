import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';
import 'design.dart';
import 'business_charts.dart';

const methodIcons = <int, IconData>{
  1: Icons.payments_outlined,
  2: Icons.qr_code_2_rounded,
  3: Icons.credit_card_rounded,
  4: Icons.account_balance_outlined,
  5: Icons.description_outlined,
  6: Icons.wallet_outlined,
};

/// A shared financial surface: period flows are distinct from current balances.
class MetricCard extends StatelessWidget {
  final String label, value, caption;
  final IconData icon;
  final Color tint;
  final VoidCallback? onTap;
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.caption = '',
    this.tint = Pro.blue,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(20),
    child: Panel(
      color: Pro.surface(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Pro.semantic(context, tint), size: 20),
              ),
              const Spacer(),
              Icon(
                onTap != null
                    ? Icons.north_east_rounded
                    : Icons.insights_outlined,
                size: 14,
                color: Pro.semantic(context, tint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
                color: Pro.text(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              caption,
              style: TextStyle(fontSize: 12, color: Pro.text(context)),
            ),
          ],
        ],
      ),
    ),
  );
}

class CounterHero extends StatelessWidget {
  final String shop, value, caption;
  final VoidCallback? scan;
  const CounterHero({
    super.key,
    required this.shop,
    required this.value,
    required this.caption,
    this.scan,
  });
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFF122E36), Color(0xFF164F53)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(24),
    ),
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.storefront_outlined,
              color: Color(0xFF94E6CB),
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                shop,
                style: TextStyle(
                  color: Color(0xFFD0E5E2),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Tag('LIVE', color: Color(0xFF94E6CB)),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'SALES TODAY',
          style: TextStyle(
            color: Color(0xFFBCD5D2),
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 36,
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
          ),
        ),
        Text(caption, style: TextStyle(color: Color(0xFFD0E5E2), fontSize: 12)),
        if (scan != null) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFA8F0CF),
                foregroundColor: const Color(0xFF123B34),
              ),
              onPressed: scan,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('Scan & bill'),
            ),
          ),
        ],
      ],
    ),
  );
}

class PaymentBoard extends StatelessWidget {
  final List<Record> rows;
  final void Function(int)? onMethod;
  final bool showReceiptsChart;
  const PaymentBoard({
    super.key,
    required this.rows,
    this.onMethod,
    this.showReceiptsChart = false,
  });
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Actual money in and out. Finance assignments are separate.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        if (showReceiptsChart &&
            rows.any((r) => r.money('received').isPositive)) ...[
          BusinessChart(
            title: 'Receipts by payment method',
            caption: 'Actual recorded receipts · finance assignments excluded',
            kind: BusinessChartKind.donut,
            values: [
              for (final r in rows.where((r) => r.money('received').isPositive))
                ChartValue(
                  methods[r.integer('method')] ?? 'Other',
                  r.money('received').paise,
                ),
            ],
            onOpen: onMethod == null
                ? null
                : (i) => onMethod!(
                    rows
                        .where((r) => r.money('received').isPositive)
                        .elementAt(i)
                        .integer('method'),
                  ),
          ),
          const SizedBox(height: 12),
        ],
        for (final r in rows.where(
          (r) => r.money('received').isPositive || r.money('paid').isPositive,
        ))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: onMethod == null
                  ? null
                  : () => onMethod!(r.integer('method')),
              child: Panel(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Pro.blue.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            methodIcons[r.integer('method')] ??
                                Icons.wallet_outlined,
                            color: Pro.blue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                methods[r.integer('method')] ?? 'Other',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Pro.text(context),
                                ),
                              ),
                              Text(
                                'Paid out ${inr(r.money('paid'))}',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          inr(r.money('received')),
                          style: TextStyle(
                            color: Pro.positive(context),
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (!rows.any(
          (r) => r.money('received').isPositive || r.money('paid').isPositive,
        ))
          const Panel(child: Text('No payments in this period.')),
      ],
    );
  }
}

class MoneyPicture extends StatelessWidget {
  final Record r;
  const MoneyPicture({super.key, required this.r});
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: Pro.blue,
              size: 20,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Money picture',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: Pro.text(context),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'CURRENT BALANCES',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        _balance(
          context,
          'Customer LenDen pending',
          r.money('customerOutstanding'),
          Pro.green,
        ),
        _balance(
          context,
          'Supplier payable',
          r.money('supplierPayable'),
          Pro.red,
        ),
        if (r.optionalMoney('stockPurchaseValue') != null)
          _balance(
            context,
            'Stock investment · incl. GST',
            r.money('stockPurchaseValue'),
            Pro.blue,
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text(
            'Credits, expenses & margin',
            style: TextStyle(fontSize: 13),
          ),
          children: [
            KeyValue('Customer credit held', inr(r.money('customerCredit'))),
            KeyValue(
              'Supplier refunds / credit',
              inr(r.money('supplierReceivable')),
            ),
            KeyValue('Period expenses', inr(r.money('expenses'))),
            if (r.optionalMoney('workInProgressCost') != null)
              KeyValue(
                'Parts in repair jobs · cost',
                inr(r.money('workInProgressCost')),
              ),
            if (r.optionalMoney('inventoryLossCost') != null)
              KeyValue(
                'Noncash stock write-offs',
                inr(r.money('inventoryLossCost')),
              ),
            if (r.optionalMoney('grossProfit') != null)
              KeyValue(
                'Period gross profit · excl. GST',
                inr(r.money('grossProfit')),
                strong: true,
              ),
          ],
        ),
      ],
    ),
  );
  Widget _balance(BuildContext context, String label, Money m, Color color) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 30,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: TextStyle(fontSize: 12))),
            Text(
              inr(m),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Pro.text(context),
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
}
