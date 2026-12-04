import 'package:material_ui/material_ui.dart';

import '../domain/ledger.dart';
import '../domain/money.dart';
import 'invora_theme.dart';

/// No Firestore calls or arithmetic hidden in the view.
class LedgerAccountCard extends StatelessWidget {
  final String name;
  final String phone;
  final Money balance;
  final String? originalDate;
  final CustomerSafety safety;
  final VoidCallback? onGive;
  final VoidCallback? onReceive;
  final VoidCallback? onStatement;
  const LedgerAccountCard({
    super.key,
    required this.name,
    required this.phone,
    required this.balance,
    this.originalDate,
    this.safety = CustomerSafety.clear,
    this.onGive,
    this.onReceive,
    this.onStatement,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: InvoraTheme.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Original date · ${originalDate ?? 'No unpaid entry'}',
          style: const TextStyle(fontSize: 12, color: InvoraTheme.muted),
        ),
        const SizedBox(height: 10),
        Text(
          name,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        Text(
          phone,
          style: const TextStyle(fontSize: 14, color: InvoraTheme.muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '₹${balance.absolute.decimal}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            Text(
              balance.isPositive
                  ? 'Lena hai · Customer pays shop'
                  : balance.isNegative
                  ? 'Dena hai · Shop owes customer'
                  : 'Hisaab barabar',
              style: const TextStyle(fontSize: 13, color: InvoraTheme.muted),
            ),
          ],
        ),
        if (!canContactCustomer(safety)) ...[
          const SizedBox(height: 10),
          const Text(
            'Internally flagged · Do not contact',
            style: TextStyle(
              color: Color(0xFFA3332A),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: canContactCustomer(safety) ? onGive : null,
                child: const Text('Give'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: onReceive,
                child: const Text('Receive'),
              ),
            ),
          ],
        ),
        if (onStatement != null)
          TextButton(
            onPressed: onStatement,
            child: const Text('View statement'),
          ),
      ],
    ),
  );
}
