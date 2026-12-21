import 'customer_phone.dart';

import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';
import 'design.dart';

bool canQueueLedgerReminder(Record account) {
  final phone = account.text('phone').replaceAll(RegExp(r'\D'), '');
  return account.money('netBalance').isPositive &&
      ['', 'Clear'].contains(account.text('safetyStatus')) &&
      phone.length >= 10 &&
      phone.length <= 15;
}

/// A compact account summary; full source history remains one tap away.
class CompactLedgerCard extends StatelessWidget {
  final Record account;
  final bool selected;
  final ValueChanged<bool>? onSelect;
  final VoidCallback? onReceive,
      onGive,
      onNotes,
      onPromise,
      onEditNotes,
      onRemind,
      onContactStatus,
      onCall;
  final ValueChanged<Record>? onEditEntry;
  final bool requestOwnerCollection;
  final VoidCallback onStatement;
  const CompactLedgerCard({
    super.key,
    required this.account,
    required this.selected,
    required this.onStatement,
    this.onSelect,
    this.onReceive,
    this.onGive,
    this.onNotes,
    this.onPromise,
    this.onEditNotes,
    this.onRemind,
    this.onContactStatus,
    this.onCall,
    this.onEditEntry,
    this.requestOwnerCollection = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = account, balance = r.money('netBalance');
    final safe = ['', 'Clear'].contains(r.text('safetyStatus'));
    final origins = r.records('origins');
    final note = r.text('latestNote');
    final phones = [
      r.text('phone'),
      r.text('alternatePhone'),
    ].where((s) => s.isNotEmpty).join(' / ');
    final details = <String>[
      if (origins.isNotEmpty)
        '${origins.length} outstanding ${origins.length == 1 ? 'entry' : 'entries'}',
      if (r.text('nextDueOrPromise').isNotEmpty)
        'Due ${displayDate(r.text('nextDueOrPromise'))}',
      if (r.text('nextContactDate').isNotEmpty)
        'Contact ${displayDate(r.text('nextContactDate'))}',
    ];
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          inr(balance.absolute),
          style: TextStyle(
            fontSize: 20,
            fontFeatures: const [FontFeature.tabularFigures()],
            fontWeight: FontWeight.w800,
            color: balance.isNegative
                ? Pro.negative(context)
                : Pro.positive(context),
          ),
        ),
        Text(
          balance.isNegative
              ? 'Dena hai'
              : balance.isPositive
              ? 'Lena hai'
              : 'Settled',
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
    return CustomerPhoneCopy(
      person: r,
      child: Panel(
        color: selected
            ? Color.alphaBlend(Pro.tint(context), Pro.surface(context))
            : null,
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 280 ||
                inr(balance.absolute).length > 13 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final actionButtons = <Widget>[
              if (onReceive != null)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Pro.green,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: onReceive,
                  child: Tooltip(
                    message: requestOwnerCollection
                        ? 'Ask the owner to collect this payment'
                        : 'Receive payment',
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        requestOwnerCollection ? 'Request' : 'Receive',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: onStatement,
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Statement',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: safe ? onCall : null,
                icon: const Icon(Icons.call_outlined, size: 18),
                label: const Text('Call'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More actions for ${r.name}',
                onSelected: (v) {
                  switch (v) {
                    case 'give':
                      onGive?.call();
                    case 'notes':
                      onNotes?.call();
                    case 'promise':
                      onPromise?.call();
                    case 'editNotes':
                      onEditNotes?.call();
                    case 'remind':
                      onRemind?.call();
                    case 'status':
                      onContactStatus?.call();
                  }
                },
                itemBuilder: (_) => [
                  if (onGive != null)
                    const PopupMenuItem(value: 'give', child: Text('Give')),
                  if (onNotes != null)
                    const PopupMenuItem(
                      value: 'notes',
                      child: Text('Add note'),
                    ),
                  if (onPromise != null)
                    const PopupMenuItem(
                      value: 'promise',
                      child: Text('Promise'),
                    ),
                  if (onEditNotes != null)
                    const PopupMenuItem(
                      value: 'editNotes',
                      child: Text('View / edit notes'),
                    ),
                  PopupMenuItem(
                    value: 'remind',
                    enabled: onRemind != null,
                    child: Text(
                      safe ? 'Review reminder / call' : 'Do not contact',
                    ),
                  ),
                  if (onContactStatus != null)
                    const PopupMenuItem(value: 'status', child: Text('Status')),
                ],
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: selected,
                      semanticLabel: 'Select ${r.name} for reminders',
                      onChanged: onSelect == null
                          ? null
                          : (v) => onSelect!(v == true),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (phones.isNotEmpty)
                            Text(phones, style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                    if (!stacked) ...[
                      const SizedBox(width: 8),
                      Expanded(child: amount),
                    ],
                  ],
                ),
                if (stacked)
                  Align(alignment: Alignment.centerRight, child: amount),
                const SizedBox(height: 4),
                Text(
                  'Original date · ${displayDate(r.text('firstOriginalDate', r.text('originalDate')))}',
                  style: const TextStyle(fontSize: 12),
                ),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Note: $note',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Pro.secondary(context),
                      ),
                    ),
                  ),
                if (r.flag('filteredSources'))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Matching entries above · full balance ${inr(r.money('accountNetBalance'))}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                if (!safe)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${customerContactStatusLabel(r.text('safetyStatus'))} · reminders off',
                      style: TextStyle(
                        color: Pro.negative(context),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                if (details.isNotEmpty ||
                    note.isNotEmpty ||
                    r.text('address').isNotEmpty ||
                    r.text('lastOutcome').isNotEmpty)
                  ExpansionTile(
                    key: PageStorageKey('ledger-details-${r.id}'),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    minTileHeight: 48,
                    title: Text(
                      details.isEmpty ? 'Account details' : details.join(' · '),
                      style: const TextStyle(fontSize: 12),
                    ),
                    children: [
                      if (r.text('address').isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(r.text('address')),
                        ),
                      if (note.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('Note: $note'),
                        ),
                      if (r.text('lastOutcome').isNotEmpty)
                        KeyValue('Last outcome', r.text('lastOutcome')),
                      for (final origin in origins)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                displayDate(origin.text('businessDate')),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              KeyValue(
                                'Original amount',
                                inr(origin.money('originalAmount')),
                              ),
                              KeyValue(
                                'Remaining',
                                inr(origin.money('remaining')),
                                strong: true,
                              ),
                              if (origin.text('note').isNotEmpty)
                                Text(origin.text('note')),
                              if (onEditEntry != null)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton.icon(
                                    onPressed: () => onEditEntry!(origin),
                                    icon: const Icon(
                                      Icons.edit_note_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Edit entry'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 4),
                if (constraints.maxWidth >= 250 &&
                    MediaQuery.textScalerOf(context).scale(14) < 18)
                  Row(
                    children: [
                      for (var i = 0; i < actionButtons.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        if (i == actionButtons.length - 1)
                          actionButtons[i]
                        else
                          Expanded(child: actionButtons[i]),
                      ],
                    ],
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actionButtons,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
