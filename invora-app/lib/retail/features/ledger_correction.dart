import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;

class LedgerCorrectionPage extends StatefulWidget {
  final Workspace w;
  final Record entry;
  const LedgerCorrectionPage({super.key, required this.w, required this.entry});
  @override
  State<LedgerCorrectionPage> createState() => _LedgerCorrectionPageState();
}

class _LedgerCorrectionPageState extends State<LedgerCorrectionPage> {
  final amount = TextEditingController(),
      note = TextEditingController(),
      reason = TextEditingController();
  final form = GlobalKey<FormState>();
  final commandKey = newCommandId();
  Record? detail;
  String day = '', branch = '', error = '';
  bool loading = true, busy = false;
  String get path => '/lenden/entries/${widget.entry.id}/corrections';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final d = Record(
        jsonOf(await widget.w.api.get(path, query: widget.w.query())),
      );
      if (!mounted) return;
      detail = d;
      final e = d.child('entry');
      amount.text = e.money('debit').decimal;
      note.text = e.text('note');
      day = e.text('businessDate');
      branch = e.text('branchId');
    } catch (e) {
      if (mounted) error = failureMessage(e);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    if (busy || loading || detail == null || !form.currentState!.validate()) {
      return;
    }
    if (fieldMoney(amount).compareTo(detail!.money('applied')) < 0) {
      setState(
        () => error = 'The amount cannot be lower than payments already applied. Review the receipt first.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await widget.w.command(path, {
        'branchId': branch,
        'amount': fieldMoney(amount).decimal,
        'businessDate': day,
        'note': note.text.trim(),
        'reason': reason.text.trim(),
        'expectedRevision': detail!.child('entry').integer('revision'),
        'expectedAccountRevision': detail!.integer('accountRevision'),
      }, key: commandKey);
      if (mounted) {
        toast(context, 'Correction saved with its reason and original values.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Correct LenDen entry',
    busy: busy,
    bottom: FilledButton(
      onPressed:
          busy || loading || detail == null || widget.w.api.user?.owner != true
          ? null
          : save,
      child: Text(busy ? 'Saving…' : 'Save correction with reason'),
    ),
    body: BodyList(
      children: [
        if (loading) const LinearProgressIndicator(),
        if (error.isNotEmpty) InfoBox(error, error: true),
        if (!loading)
          TextButton.icon(
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
            label: const Text('Reload latest entry'),
          ),
        if (detail != null) ...[
          Text(
            detail!.text('customerName'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const InfoBox(
            'Owner correction for a manual due or money given. A reason and the original values are retained in history. Correcting the date can change which dues automatic receipts settle. Selected receipt allocations stay attached to their original entry.',
          ),
          Form(
            key: form,
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            final d = await chooseDate(context, day);
                            if (d != null && mounted) setState(() => day = d);
                          },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text('Original date · ${displayDate(day)}'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: amount,
                    keyboardType: decimalKeyboard,
                    validator: (v) => moneyError(v, positive: true),
                    decoration: InputDecoration(
                      labelText:
                          detail!
                              .child('entry')
                              .text('sourceOriginalAmount')
                              .isEmpty
                          ? 'Amount given / due *'
                          : 'Opening remaining due *',
                      prefixText: '₹ ',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: note,
                    maxLines: 2,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Register note',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: reason,
                    validator: requiredValue,
                    maxLines: 2,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Reason for correction *',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: amount,
            builder: (c, _, _) {
              Money? next;
              try {
                next =
                    detail!.money('accountBalance') +
                    fieldMoney(amount) -
                    detail!.child('entry').money('debit');
              } catch (_) {
                /* Incomplete input. */
              }
              return Panel(
                child: Column(
                  children: [
                    KeyValue(
                      'Current entry date',
                      displayDate(detail!.child('entry').text('businessDate')),
                    ),
                    KeyValue(
                      'Current entry amount',
                      inr(detail!.child('entry').money('debit')),
                    ),
                    KeyValue(
                      'Already applied to entry',
                      inr(detail!.money('applied')),
                    ),
                    KeyValue(
                      'Customer balance before',
                      inr(detail!.money('accountBalance')),
                    ),
                    if (next != null)
                      KeyValue(
                        'Customer balance after',
                        inr(next),
                        strong: true,
                      ),
                  ],
                ),
              );
            },
          ),
          if (detail!.records('history').isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Correction history',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final h in detail!.records('history'))
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${displayDate(h.text('createdAtUtc'))} · ${h.text('actorName')}',
                    ),
                    Text('Reason: ${h.text('reason')}'),
                    KeyValue(
                      'Original date',
                      '${displayDate(h.child('before').text('businessDate'))} → ${displayDate(h.child('after').text('businessDate'))}',
                    ),
                    KeyValue(
                      'Due / given amount',
                      '${inr(h.child('before').money('debit'))} → ${inr(h.child('after').money('debit'))}',
                    ),
                    Text('Previous note: ${h.child('before').text('note')}'),
                    Text('Corrected note: ${h.child('after').text('note')}'),
                  ],
                ),
              ),
          ],
        ],
      ],
    ),
  );
}
