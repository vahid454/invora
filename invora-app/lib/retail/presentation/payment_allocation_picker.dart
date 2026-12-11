import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import 'design.dart';

/// Selection is a receipt instruction; balances are checked again on the server.
class PaymentAllocationPicker extends StatefulWidget {
  final Workspace w;
  final String customerId, branchId;
  final TextEditingController amount;
  final bool enabled;
  final ValueChanged<List<Json>> onChanged;
  const PaymentAllocationPicker({
    super.key,
    required this.w,
    required this.customerId,
    required this.branchId,
    required this.amount,
    required this.enabled,
    required this.onChanged,
  });
  @override
  State<PaymentAllocationPicker> createState() =>
      PaymentAllocationPickerState();
}

class PaymentAllocationPickerState extends State<PaymentAllocationPicker> {
  List<Record> entries = [];
  final inputs = <String, TextEditingController>{};
  bool manual = false, loading = true;
  String? error;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant PaymentAllocationPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId ||
        oldWidget.branchId != widget.branchId) {
      manual = false;
      widget.onChanged([]);
      load();
    }
  }

  @override
  void dispose() {
    for (final c in inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    final token = ++generation;
    setState(() {
      loading = true;
      error = null;
      for (final c in inputs.values) {
        c.dispose();
      }
      inputs.clear();
      entries = [];
    });
    widget.onChanged([]);
    try {
      final raw = Record(
        jsonOf(
          await widget.w.api.get(
            '/customers/${widget.customerId}/open-dues',
            query: {...widget.w.query(), 'branchId': widget.branchId},
          ),
        ),
      );
      if (!mounted || token != generation) return;
      for (final c in inputs.values) {
        c.dispose();
      }
      inputs.clear();
      entries = raw.records('items');
      for (final e in entries) {
        inputs[e.id] = TextEditingController();
      }
      widget.onChanged([]);
    } catch (e) {
      if (!mounted || token != generation) return;
      error = failureMessage(e);
    }
    if (mounted && token == generation) setState(() => loading = false);
  }

  List<Json> get selection => !manual
      ? []
      : [
          for (final e in entries)
            if (inputs[e.id]!.text.trim().isNotEmpty &&
                moneyError(inputs[e.id]!.text) == null &&
                fieldMoney(inputs[e.id]!).isPositive)
              {
                'entryId': e.id,
                'amount': fieldMoney(inputs[e.id]!).decimal,
                'expectedRemaining': e.money('remaining').decimal,
              },
        ];
  String? validate(Money total) {
    if (!manual) return null;
    if (loading || error != null) {
      return 'Reload outstanding entries before splitting this payment.';
    }
    var allocated = 0;
    for (final e in entries) {
      final value = inputs[e.id]!.text.trim();
      if (value.isEmpty) continue;
      final invalid = moneyError(value);
      if (invalid != null) return invalid;
      final m = fieldMoney(inputs[e.id]!);
      if (m.compareTo(e.money('remaining')) > 0) {
        return 'An amount exceeds its remaining due.';
      }
      allocated += m.paise;
    }
    if (allocated != total.paise) {
      return 'Selected amounts must equal the total payment exactly.';
    }
    if (selection.length > 100) {
      return 'Split a payment across at most 100 entries.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Apply payment to',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      Wrap(
        spacing: 8,
        children: [
          ChoiceChip(
            label: const Text('Oldest first'),
            selected: !manual,
            onSelected: !widget.enabled
                ? null
                : (_) {
                    setState(() => manual = false);
                    widget.onChanged([]);
                  },
          ),
          ChoiceChip(
            label: const Text('Choose entries / split'),
            selected: manual,
            onSelected: !widget.enabled
                ? null
                : (_) {
                    setState(() => manual = true);
                    widget.onChanged(selection);
                  },
          ),
        ],
      ),
      if (!manual)
        const Text(
          'Automatically settles the oldest dues first. Any extra remains as customer credit.',
          style: TextStyle(fontSize: 12),
        ),
      if (manual) ...[
        if (loading) const LinearProgressIndicator(),
        if (error != null) InfoBox(error!, error: true),
        TextButton.icon(
          onPressed: loading || !widget.enabled ? null : load,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Reload outstanding entries'),
        ),
        if (!loading && error == null && entries.isEmpty)
          const InfoBox(
            'No outstanding dues. Use Oldest first to record an advance.',
          ),
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${displayDate(e.text('businessDate'))} · ${e.text('label')}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Original ${inr(e.money('originalAmount'))} · Remaining ${inr(e.money('remaining'))}',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: inputs[e.id],
                  enabled: widget.enabled && !loading && error == null,
                  keyboardType: decimalKeyboard,
                  decoration: InputDecoration(
                    labelText: 'Apply to this entry',
                    prefixText: '₹ ',
                    helperText: 'Entry ${e.id}',
                  ),
                  validator: (v) {
                    if (!manual || v == null || v.trim().isEmpty) return null;
                    final invalid = moneyError(v);
                    if (invalid != null) return invalid;
                    return fieldMoney(inputs[e.id]!)
                                .compareTo(e.money('remaining')) >
                            0
                        ? 'Exceeds remaining due'
                        : null;
                  },
                  onChanged: (_) {
                    setState(() {});
                    widget.onChanged(selection);
                  },
                ),
              ],
            ),
          ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.amount,
          builder: (context, _, _) {
            var sum = 0;
            for (final a in selection) {
              sum += parseMoney(a['amount']).paise;
            }
            Money? left;
            try {
              left = Money.fromPaise(fieldMoney(widget.amount).paise - sum);
            } catch (_) {
              /* Incomplete input. */
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  KeyValue(
                    'Allocated',
                    sum > Money.maxPaise
                        ? 'Above supported range'
                        : inr(Money.fromPaise(sum)),
                  ),
                  if (left != null)
                    KeyValue(
                      left.isNegative ? 'Over allocated' : 'Still to allocate',
                      inr(left.absolute),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    ],
  );
}
