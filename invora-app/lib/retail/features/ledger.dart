import 'lenden_notes.dart';
import 'ledger_correction.dart';
import '../presentation/payment_allocation_picker.dart';
import '../presentation/customer_phone.dart';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:file_selector/file_selector.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../presentation/compact_ledger_card.dart';
import 'cloud_account.dart' show SyncStatusPage;
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'parties.dart';

class LiveLedgerPage extends StatefulWidget {
  final Workspace w;
  final String initialSearch;
  const LiveLedgerPage({super.key, required this.w, this.initialSearch = ""});
  @override
  State<LiveLedgerPage> createState() => _LiveLedgerPageState();
}

class _LiveLedgerPageState extends State<LiveLedgerPage> {
  String collection = 'all';
  String filter = 'owed', sort = 'originalDate', direction = 'asc';
  late final searchInput = TextEditingController(text: widget.initialSearch);
  late String search = widget.initialSearch;
  final minimum = TextEditingController(), maximum = TextEditingController();
  String amountMin = '', amountMax = '';
  final Map<String, Record> selected = {};
  Timer? searchTimer;
  bool pastingSearch = false;
  late int seenRevision, seenRefresh;
  late String seenBranch;
  @override
  void initState() {
    super.initState();
    seenRevision = widget.w.revision;
    seenRefresh = widget.w.refreshRevision;
    seenBranch = widget.w.branchId;
    widget.w.addListener(workspaceUpdated);
  }

  void workspaceUpdated() {
    if (!mounted) return;
    setState(() {
      if (seenRevision != widget.w.revision ||
          seenRefresh != widget.w.refreshRevision ||
          seenBranch != widget.w.branchId) {
        selected.clear();
      }
      seenRevision = widget.w.revision;
      seenRefresh = widget.w.refreshRevision;
      seenBranch = widget.w.branchId;
    });
  }

  @override
  void dispose() {
    widget.w.removeListener(workspaceUpdated);
    searchTimer?.cancel();
    searchInput.dispose();
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  String? from, to;
  int refresh = 0;
  Json get filters => {
    'filter': filter,
    'collection': collection,
    'search': search,
    'sortBy': sort,
    'sortDirection': direction,
    'originalFrom': from,
    'originalTo': to,
    'amountMin': amountMin,
    'amountMax': amountMax,
  };
  void resetFilters() {
    searchTimer?.cancel();
    setState(() {
      searchInput.clear();
      search = '';
      from = null;
      to = null;
      minimum.clear();
      maximum.clear();
      amountMin = '';
      amountMax = '';
      sort = 'originalDate';
      direction = 'asc';
      filter = 'owed';
      collection = 'all';
      selected.clear();
    });
  }

  Future<void> pasteSearch() async {
    if (pastingSearch) return;
    final previous = searchInput.value;
    setState(() => pastingSearch = true);
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || searchInput.value != previous) return;
      final value = (data?.text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (value.isEmpty) {
        toast(context, 'Clipboard has no text to paste.');
        return;
      }
      if (value.length > 200) {
        toast(
          context,
          'Paste a name, phone or short note up to 200 characters.',
        );
        return;
      }
      searchTimer?.cancel();
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() {
        searchInput.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
        search = value;
        selected.clear();
      });
    } catch (_) {
      if (mounted) {
        toast(context, 'Use long press or Ctrl/Cmd+V to paste into search.');
      }
    } finally {
      if (mounted) setState(() => pastingSearch = false);
    }
  }

  Future<void> copySearch() async {
    if (searchInput.text.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: searchInput.text));
      if (mounted) toast(context, 'Search copied.');
    } catch (_) {
      if (mounted) toast(context, 'Select the search text and use Copy.');
    }
  }

  Future<void> dates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      initialDateRange: from == null
          ? null
          : DateTimeRange(
              start: DateTime.parse(from!),
              end: DateTime.parse(to!),
            ),
    );
    if (range != null && mounted) {
      setState(() {
        from = day(range.start);
        to = day(range.end);
        selected.clear();
      });
    }
  }

  Widget _summary(Record? r, {bool failed = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        color: Pro.navy,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'TO COLLECT · MATCHING DUES',
              style: TextStyle(
                color: Color(0xFFBBD0F5),
                fontSize: 11,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              r == null ? '—' : inr(r.money('lenaHai')),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              r == null
                  ? (failed ? 'Totals unavailable' : 'Updating totals…')
                  : '${r.integer('accounts')} accounts · credit held ${inr(r.money('denaHai'))}',
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> money(bool receive, [Record? person]) async {
    await navigate(
      context,
      MoneyPage(w: widget.w, receive: receive, person: person),
    );
    if (mounted) setState(() => refresh++);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    return PagedRecords(
      key: ValueKey(w.branchId),
      refreshToken: refresh,
      workspace: w,
      path: '/lenden/accounts',
      searchable: false,
      filters: filters,
      searchLabel: 'Customer name or mobile',
      header: [
        TextField(
          controller: searchInput,
          enableInteractiveSelection: true,
          textInputAction: TextInputAction.search,
          maxLength: 200,
          onChanged: (v) {
            searchTimer?.cancel();
            setState(() => selected.clear());
            searchTimer = Timer(const Duration(milliseconds: 300), () {
              if (mounted) {
                setState(() {
                  search = v.trim();
                  selected.clear();
                });
              }
            });
          },
          onSubmitted: (v) {
            searchTimer?.cancel();
            setState(() {
              search = v.trim();
              selected.clear();
            });
          },
          decoration: InputDecoration(
            labelText: 'Search name, phone, notes or entry ID',
            counterText: '',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                searchTimer?.cancel();
                setState(() {
                  searchInput.clear();
                  search = '';
                  selected.clear();
                });
              },
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: pastingSearch ? null : pasteSearch,
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: Text(pastingSearch ? 'Pasting…' : 'Paste'),
            ),
            TextButton.icon(
              onPressed: searchInput.text.isEmpty ? null : copySearch,
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy'),
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
      pageHeader: (model) => [
        if (!model.hasLoaded || model.error != null)
          _summary(null, failed: model.error != null)
        else if (model.data.summary case final totals?)
          _summary(model.loading ? null : totals)
        else
          // Older shop servers provide totals through a separate route.
          ResourceView(
            placeholder: _summary(null),
            refreshToken: model.data,
            load: () => w.api.get('/lenden/summary', query: w.query(filters)),
            builder: (_, raw, _) =>
                _summary(model.loading ? null : Record(jsonOf(raw))),
          ),
        Pair(
          compact: true,
          first: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Pro.green,
              foregroundColor: Colors.white,
            ),
            onPressed: w.can('payments.create') ? () => money(true) : null,
            icon: const Icon(Icons.south_west_rounded, size: 18),
            label: Text(w.canCollectCustomerDues ? 'Receive' : 'Request'),
          ),
          second: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Pro.red,
              foregroundColor: Colors.white,
            ),
            onPressed: w.canCreateLenDen ? () => money(false) : null,
            icon: const Icon(Icons.north_east_rounded, size: 18),
            label: const Text('Give'),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in [
              ('owed', 'Lena hai'),
              ('credit', 'Dena hai'),
              ('', 'All'),
            ])
              ChoiceChip(
                label: Text(item.$2),
                selected: filter == item.$1,
                onSelected: (_) => setState(() {
                  filter = item.$1;
                  if (filter == 'credit') collection = 'all';
                  selected.clear();
                }),
              ),
          ],
        ),
        if (!w.canCollectCustomerDues)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: InfoBox(
              'Existing collections are disabled for your role. Ask the owner; payments with a new invoice remain allowed.',
            ),
          ),
        const SizedBox(height: 12),
        ExpansionTile(
          // A PageStorageKey here would also identify descendant text-field
          // scroll positions, colliding with ExpansionTile's stored bool.
          key: const ValueKey('ledger-filters-tools'),
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.tune_rounded, size: 20),
          title: const Text('Filters & tools'),
          subtitle:
              from != null ||
                  amountMin.isNotEmpty ||
                  amountMax.isNotEmpty ||
                  collection != 'all'
              ? const Text(
                  'Filters applied · exports follow these filters',
                  style: TextStyle(fontSize: 12),
                )
              : null,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: dates,
                  icon: const Icon(Icons.date_range_outlined, size: 18),
                  label: Text(
                    from == null
                        ? 'Original date · Any date'
                        : '${displayDate(from!)} – ${displayDate(to!)}',
                  ),
                ),
                if (from != null)
                  TextButton(
                    onPressed: () => setState(() {
                      from = null;
                      to = null;
                      selected.clear();
                    }),
                    child: const Text('Clear dates'),
                  ),
                TextButton(
                  onPressed: resetFilters,
                  child: const Text('Reset all filters'),
                ),
              ],
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('collection-$collection'),
              initialValue: collection,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Collection focus'),
              items: const [
                DropdownMenuItem(
                  value: 'all',
                  child: Text('All matching accounts'),
                ),
                DropdownMenuItem(
                  value: 'overdue',
                  child: Text('Overdue promises · safe to contact'),
                ),
                DropdownMenuItem(
                  value: 'contact_due',
                  child: Text('Follow up today / earlier'),
                ),
                DropdownMenuItem(
                  value: 'no_promise',
                  child: Text('No payment date agreed'),
                ),
                DropdownMenuItem(
                  value: 'flagged',
                  child: Text('Flagged · internal review only'),
                ),
              ],
              onChanged: (v) => setState(() {
                collection = v!;
                if (collection != 'all') filter = 'owed';
                selected.clear();
              }),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Filter & sort'),
              children: [
                const InfoBox(
                  'Dates and search select outstanding entries. Totals and exports follow those entries. Full customer balances remain available in the statement.',
                ),
                Pair(
                  compact: true,
                  first: DropdownButtonFormField<String>(
                    key: ValueKey('sort-$sort'),
                    initialValue: sort,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sort'),
                    items:
                        [
                              ('originalDate', 'Original date'),
                              ('name', 'Name A–Z'),
                              ('amount', 'Highest amount'),
                            ]
                            .map(
                              (v) => DropdownMenuItem(
                                value: v.$1,
                                child: Text(
                                  v.$2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: (v) => setState(() {
                      sort = v!;
                      direction = sort == 'amount' ? 'desc' : 'asc';
                      selected.clear();
                    }),
                  ),
                  second: DropdownButtonFormField<String>(
                    key: ValueKey('order-$direction'),
                    initialValue: direction,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Order'),
                    items: const [
                      DropdownMenuItem(
                        value: 'asc',
                        child: Text('Ascending / oldest'),
                      ),
                      DropdownMenuItem(
                        value: 'desc',
                        child: Text('Descending / newest'),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      direction = v!;
                      selected.clear();
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Amount range'),
                  subtitle: amountMin.isEmpty && amountMax.isEmpty
                      ? null
                      : Text(
                          '₹${amountMin.isEmpty ? '0' : amountMin} – ${amountMax.isEmpty ? 'any' : '₹$amountMax'}',
                        ),
                  children: [
                    Pair(
                      first: TextField(
                        controller: minimum,
                        keyboardType: decimalKeyboard,
                        decoration: const InputDecoration(
                          labelText: 'Minimum amount · ₹',
                        ),
                      ),
                      second: TextField(
                        controller: maximum,
                        keyboardType: decimalKeyboard,
                        decoration: const InputDecoration(
                          labelText: 'Maximum amount · ₹',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            try {
                              final low = minimum.text.trim(),
                                  high = maximum.text.trim();
                              final l = low.isEmpty
                                  ? Money.zero
                                  : Money.parse(low);
                              final h = high.isEmpty ? null : Money.parse(high);
                              if (l.paise < 0 ||
                                  (h != null && h.paise < l.paise)) {
                                throw const FormatException(
                                  'Use nonnegative amounts; maximum must be at least minimum.',
                                );
                              }
                              setState(() {
                                amountMin = low;
                                amountMax = high;
                                selected.clear();
                              });
                            } catch (e) {
                              toast(context, failureMessage(e));
                            }
                          },
                          child: const Text('Apply amounts'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            minimum.clear();
                            maximum.clear();
                            amountMin = '';
                            amountMax = '';
                            selected.clear();
                          }),
                          child: const Text('Clear amounts'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                if (w.can('reports.export'))
                  PopupMenuButton<String>(
                    tooltip: 'Export register',
                    onSelected: (v) => document(
                      context,
                      w,
                      v == 'pdf'
                          ? '/lenden/accounts/call-sheet/pdf'
                          : '/lenden/accounts/export',
                      'Collection register',
                      query: {...filters, 'search': searchInput.text.trim()},
                      csv: v == 'csv',
                    ),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'pdf',
                        child: Text('A4 collection PDF'),
                      ),
                      PopupMenuItem(value: 'csv', child: Text('Register CSV')),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(14),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.download_outlined, size: 18),
                          SizedBox(width: 7),
                          Text('Export register'),
                        ],
                      ),
                    ),
                  ),
                if (w.can('settings.manage'))
                  TextButton.icon(
                    onPressed: () => navigate(context, SyncStatusPage(w: w)),
                    icon: const Icon(Icons.cloud_done_outlined, size: 18),
                    label: const Text('Data & recovery'),
                  ),
                if (w.user.owner && w.can('ledger.adjust'))
                  TextButton.icon(
                    onPressed: () async {
                      await navigate(context, ExistingDuePage(w: w));
                      if (mounted) setState(() => refresh++);
                    },
                    icon: const Icon(Icons.post_add_outlined, size: 18),
                    label: const Text('Old register'),
                  ),
                if (w.user.owner && w.can('ledger.adjust'))
                  TextButton.icon(
                    onPressed: () async {
                      await navigate(context, RegisterImportPage(w: w));
                      if (mounted) setState(() => refresh++);
                    },
                    icon: const Icon(Icons.upload_file_outlined, size: 18),
                    label: const Text('Import CSV'),
                  ),
              ],
            ),
          ],
        ),
      ],
      pageActions: (ctx, rows, ready) {
        final enabled = ready && !(searchTimer?.isActive ?? false);
        final eligible = rows.where(canQueueLedgerReminder).toList();
        final count = eligible.where((r) => selected.containsKey(r.id)).length;
        final bool? checked = count == 0
            ? false
            : count == eligible.length
            ? true
            : null;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Checkbox(
                    key: const ValueKey('ledger-select-page'),
                    tristate: true,
                    value: checked,
                    semanticLabel: 'Select all eligible customers on this page',
                    onChanged: !enabled || eligible.isEmpty
                        ? null
                        : (_) => setState(() {
                            if (count == eligible.length) {
                              for (final r in eligible) {
                                selected.remove(r.id);
                              }
                            } else {
                              for (final r in eligible) {
                                selected[r.id] = r;
                              }
                            }
                          }),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Select all on this page',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '${eligible.length} eligible · ${selected.length} selected',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (selected.isNotEmpty)
                    TextButton(
                      onPressed: enabled
                          ? () => setState(selected.clear)
                          : null,
                      child: const Text('Clear'),
                    ),
                ],
              ),
              if (selected.isNotEmpty)
                FilledButton.icon(
                  onPressed: enabled
                      ? () => navigate(
                          context,
                          ReminderQueuePage(
                            w: w,
                            people: selected.values.toList(),
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.chat_outlined, size: 18),
                  label: Text('Review reminders (${selected.length})'),
                ),
              const Text(
                'Reminders skip flagged accounts and accounts without dues or a usable phone.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        );
      },
      row: (ctx, r, reload) {
        final person = Record({
          'id': r.id,
          'name': r.name,
          'phone': r.text('phone'),
          'alternatePhone': r.text('alternatePhone'),
          'address': r.text('address'),
          'safetyStatus': r.text('safetyStatus'),
        });
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: CompactLedgerCard(
            key: ValueKey('ledger-account-${r.id}'),
            account: r,
            selected: selected.containsKey(r.id),
            onSelect: canQueueLedgerReminder(r)
                ? (value) => setState(() {
                    if (value) {
                      selected[r.id] = r;
                    } else {
                      selected.remove(r.id);
                    }
                  })
                : null,
            onReceive: w.can('payments.create')
                ? () => money(true, person)
                : null,
            requestOwnerCollection: !w.canCollectCustomerDues,
            onCall:
                ['', 'Clear'].contains(r.text('safetyStatus')) &&
                    [r.text('phone'), r.text('alternatePhone')].any(
                      (p) =>
                          RegExp(r'^\+?\d{10,15}$')
                              .hasMatch(p.replaceAll(RegExp(r'[ ()-]'), '')),
                    ) &&
                    w.can('customers.view')
                ? () => callLedgerCustomer(ctx, w, person)
                : null,

            onGive: w.canCreateLenDen ? () => money(false, person) : null,
            onStatement: () =>
                navigate(ctx, LedgerTimeline(w: w, person: person)),
            onEditEntry: w.user.owner
                ? (entry) => navigate(
                    ctx,
                    ['OpeningDue', 'LenDenGiven'].contains(entry.text('kind'))
                        ? LedgerCorrectionPage(w: w, entry: entry)
                        : LenDenNoteEditor(
                            w: w,
                            record: entry,
                            ledgerEntry: true,
                          ),
                  )
                : null,

            onNotes: w.canFollowUpLenDen
                ? () => navigate(
                    ctx,
                    FollowUpPage(w: w, person: person, quick: true),
                  )
                : null,
            onPromise: w.canFollowUpLenDen
                ? () => navigate(
                    ctx,
                    FollowUpPage(
                      w: w,
                      person: person,
                      quick: true,
                      initialKind: 'Promise',
                    ),
                  )
                : null,
            onEditNotes: w.user.owner
                ? () async {
                    await navigate(
                      ctx,
                      LenDenNotesPage(
                        w: w,
                        person: person,
                        returnToLedgerOnSave: true,
                      ),
                    );
                    if (mounted) {
                      setState(() {
                        selected.clear();
                        refresh++;
                      });
                    }
                  }
                : null,
            onRemind: canQueueLedgerReminder(r)
                ? () => reminder(ctx, w, person)
                : null,
            onContactStatus: w.user.owner && w.can('customers.view')
                ? () async {
                    final changed = await editCustomerContactStatus(
                      ctx,
                      w,
                      person,
                    );
                    if (changed == true && mounted) {
                      setState(() {
                        selected.clear();
                        refresh++;
                      });
                    }
                  }
                : null,
          ),
        );
      },
    );
  }
}

class MoneyPage extends StatefulWidget {
  final Workspace w;
  final Record? person;
  final bool receive, supplier;
  const MoneyPage({
    super.key,
    required this.w,
    this.person,
    this.receive = true,
    this.supplier = false,
  });
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  bool get requestOnly =>
      widget.receive && !widget.supplier && !widget.w.canCollectCustomerDues;
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(),
      note = TextEditingController(),
      reference = TextEditingController();
  final keyId = newCommandId();
  final allocationKey = GlobalKey<PaymentAllocationPickerState>();
  Record? person;
  String date = today(), purpose = 'Given money';
  String? promise;
  int method = 1;
  bool busy = false, moneySaved = false;
  String? error;
  @override
  void initState() {
    super.initState();
    person = widget.person;
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || person == null || busy) {
      if (person == null) {
        setState(() => error = 'Choose a customer or supplier.');
      }
      return;
    }
    final allocations = allocationKey.currentState?.selection ?? <Json>[];
    final allocationError = allocationKey.currentState?.validate(
      fieldMoney(amount),
    );
    if (allocationError != null && !moneySaved) {
      setState(() => error = allocationError);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final w = widget.w;
    try {
      if (requestOnly) {
        await w.command('/lenden/collection-requests', {
          'branchId': w.branchId,
          'customerId': person!.id,
          'amount': fieldMoney(amount).decimal,
          'businessDate': date,
          'note': note.text.trim(),
        }, key: keyId);
        if (mounted) {
          toast(context, 'Owner review notified. No money was recorded.');
          Navigator.pop(context);
        }
        return;
      }
      if (!moneySaved) {
        final value = fieldMoney(amount);
        if (!widget.receive && !widget.supplier && purpose == 'Given money') {
          await w.command('/lenden/entries', {
            'branchId': w.branchId,
            'customerId': person!.id,
            'direction': 'Out',
            'amount': value.decimal,
            'method': method,
            'businessDate': date,
            'reference': reference.text.trim(),
            'note': note.text.trim(),
          }, key: keyId);
        } else {
          final refund = widget.supplier ? widget.receive : !widget.receive;
          await w.command('/payments', {
            'branchId': w.branchId,
            'partyId': person!.id,
            'amount': value.decimal,
            'method': method,
            'businessDate': date,
            'reference': reference.text.trim(),
            'note': note.text.trim(),
            'allocations': allocations,
            'autoAllocate': allocations.isEmpty,
            'refund': refund,
          }, key: keyId);
        }
        if (mounted) setState(() => moneySaved = true);
      }
      if (promise != null && !widget.supplier) {
        await w.command('/lenden/followups', {
          'branchId': w.branchId,
          'customerId': person!.id,
          'kind': 'Promise',
          'note': note.text.trim().isEmpty
              ? 'Payment promise recorded with this money entry.'
              : note.text.trim(),
          'promiseDate': promise,
          'amount': fieldMoney(amount).decimal,
        }, key: '$keyId-promise');
      }
      if (!mounted) return;
      toast(
        context,
        widget.w.api.isDemo
            ? 'Recorded in demo ledger only.'
            : 'Money recorded in the customer ledger.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              '${moneySaved ? 'Money is saved. The follow-up needs attention. ' : ''}${failureMessage(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: requestOnly
        ? 'Request collection'
        : widget.supplier
        ? widget.receive
              ? 'Supplier refund'
              : 'Pay supplier'
        : widget.receive
        ? 'Receive money'
        : 'Give money',
    bottom: FilledButton(
      onPressed: busy || (requestOnly && !widget.w.can('payments.create'))
          ? null
          : save,
      child: Text(
        busy
            ? 'Saving…'
            : requestOnly
            ? 'Send request'
            : moneySaved
            ? 'Retry follow-up only'
            : 'Confirm entry',
      ),
    ),
    body: BodyList(
      children: [
        if (widget.receive &&
            !widget.supplier &&
            !widget.w.canCollectCustomerDues)
          const InfoBox(
            'Enter the amount you were asked to collect. This notifies Owner review only; no payment or balance change is posted. The owner must collect personally.',
          ),
        if (error != null) InfoBox(error!, error: true),
        if (moneySaved)
          const InfoBox(
            'The money entry is already recorded. Retrying will not post the money twice.',
          ),
        Form(
          key: form,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: moneySaved
                      ? null
                      : () async {
                          final p = await chooseParty(
                            context,
                            widget.w,
                            supplier: widget.supplier,
                          );
                          if (p != null && mounted) {
                            setState(() {
                              person = p;
                            });
                          }
                        },
                  icon: const Icon(Icons.person_outline_rounded),
                  label: Text(person?.name ?? 'Choose contact / add new'),
                ),
                if (person != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: CustomerPhoneCopy(
                      person: person!,
                      child: Text(person!.text('phone')),
                    ),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: amount,
                  enabled: !moneySaved,
                  keyboardType: decimalKeyboard,
                  validator: (v) => moneyError(v, positive: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount *',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: 16),
                if (widget.receive &&
                    !widget.supplier &&
                    !requestOnly &&
                    person != null &&
                    widget.w.can('customers.credit.view')) ...[
                  // The subtree is scoped to the selected customer and branch.
                  KeyedSubtree(
                    key: ValueKey('${person!.id}-${widget.w.branchId}'),
                    child: PaymentAllocationPicker(
                      key: allocationKey,
                      w: widget.w,
                      customerId: person!.id,
                      branchId: widget.w.branchId,
                      amount: amount,
                      enabled: !moneySaved && !busy,
                      onChanged: (_) {},
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!widget.receive &&
                    !widget.supplier &&
                    widget.w.user.owner) ...[
                  DropdownButtonFormField<String>(
                    initialValue: purpose,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Purpose'),
                    items: ['Given money', 'Return customer credit']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: moneySaved
                        ? null
                        : (v) => setState(() => purpose = v!),
                  ),
                  const SizedBox(height: 16),
                ],
                if (!requestOnly)
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: method,
                    decoration: const InputDecoration(
                      labelText: 'Payment method',
                    ),
                    items: methods.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: moneySaved
                        ? null
                        : (v) => setState(() => method = v!),
                  ),
                const SizedBox(height: 16),
                if (!requestOnly)
                  OutlinedButton.icon(
                    onPressed: moneySaved
                        ? null
                        : () async {
                            final d = await chooseDate(context, date);
                            if (d != null && mounted) setState(() => date = d);
                          },
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text('Original date · ${displayDate(date)}'),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: note,
                  maxLength: requestOnly ? 500 : null,
                  enabled: !moneySaved,
                  validator: !widget.receive && !widget.supplier
                      ? requiredValue
                      : null,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: requestOnly
                        ? 'Note for owner (optional)'
                        : !widget.receive && !widget.supplier
                        ? 'Reason / register note *'
                        : 'Register note (optional)',
                  ),
                ),
                const SizedBox(height: 16),
                if (!requestOnly)
                  TextFormField(
                    controller: reference,
                    enabled: !moneySaved,
                    decoration: const InputDecoration(
                      labelText: 'Bank / UPI reference (optional)',
                    ),
                  ),
                if (!requestOnly &&
                    !widget.supplier &&
                    widget.w.user.owner &&
                    widget.w.can('customers.manage') &&
                    widget.w.can('customers.credit.view')) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await chooseDate(
                        context,
                        promise ?? today(),
                        future: true,
                      );
                      if (d != null && mounted) setState(() => promise = d);
                    },
                    icon: const Icon(Icons.event_outlined, size: 18),
                    label: Text(
                      promise == null
                          ? 'Promise date (optional)'
                          : 'Promise · ${displayDate(promise!)}',
                    ),
                  ),
                  if (promise != null)
                    TextButton(
                      onPressed: () => setState(() => promise = null),
                      child: const Text('Remove promise date'),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (!requestOnly &&
            !widget.supplier &&
            person != null &&
            widget.w.can('customers.credit.view'))
          ResourceView(
            key: ValueKey('balance-${person!.id}'),
            refreshToken: widget.w.revision,
            load: () => widget.w.api.get(
              '/customers/${person!.id}',
              query: widget.w.query(),
            ),
            builder: (c, raw, reload) {
              final data = Record(jsonOf(raw));
              final current = data.optionalMoney('balance');
              if (current == null) return const SizedBox.shrink();
              return ValueListenableBuilder<TextEditingValue>(
                valueListenable: amount,
                builder: (c, value, _) {
                  Money? after;
                  try {
                    if (!moneySaved && amount.text.trim().isNotEmpty) {
                      final money = fieldMoney(amount);
                      after = widget.receive
                          ? current - money
                          : current + money;
                    }
                  } catch (_) {
                    /* Incomplete amount stays editable. */
                  }
                  return Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Account review',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        KeyValue(
                          current.isNegative
                              ? 'Current credit held'
                              : 'Current customer due',
                          inr(current.absolute),
                        ),
                        if (after != null)
                          KeyValue(
                            after.isNegative
                                ? 'Credit after this entry'
                                : 'Due after this entry',
                            inr(after.absolute),
                            strong: true,
                          ),
                        const Text(
                          'Estimated from the current account. Other saved entries may change the final balance.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        const SizedBox(height: 14),
        if (!requestOnly)
          const InfoBox(
            'Receive reduces the customer balance. Give adds to it. No invoice selection is required; actual receipts are applied by the server.',
          ),
      ],
    ),
  );
}

class LedgerTimeline extends StatelessWidget {
  final Workspace w;
  final Record person;
  final bool supplier;
  const LedgerTimeline({
    super.key,
    required this.w,
    required this.person,
    this.supplier = false,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: '${person.name} · ledger',
    actions: [
      if (!supplier && w.can('reports.export'))
        IconButton(
          tooltip: 'Print statement',
          icon: const Icon(Icons.print_outlined),
          onPressed: () => document(
            context,
            w,
            '/customers/${person.id}/statement/pdf',
            'Customer statement',
          ),
        ),
    ],
    body: PagedRecords(
      workspace: w,
      path: '${supplier ? '/suppliers' : '/customers'}/${person.id}/ledger',
      searchable: true,
      filters: const {'scope': 'all'},
      searchLabel: 'Note, reference, kind or amount',
      row: (ctx, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayDate(r.text('businessDate')),
                style: const TextStyle(fontSize: 11),
              ),
              const SizedBox(height: 6),
              Text(r.text('kind'), style: Theme.of(ctx).textTheme.titleMedium),
              if (r.text('note').isNotEmpty) Text(r.text('note')),
              if (r.text('targetEntryId').isNotEmpty)
                Text(
                  'Applied to ${displayDate(r.text('allocationOriginalDate'))} · ${r.text('allocationLabel')} · Entry ${r.text('targetEntryId')}',
                  style: const TextStyle(fontSize: 12, color: Pro.blue),
                ),
              const SizedBox(height: 10),
              KeyValue(
                r.text('sourceReference').isNotEmpty
                    ? 'Opening remaining due'
                    : 'Given / charged',
                inr(r.money('debit')),
              ),
              if (r.text('sourceReference').isNotEmpty) ...[
                KeyValue('Source register entry', r.text('sourceReference')),
                KeyValue(
                  'Original amount in source',
                  inr(r.money('sourceOriginalAmount')),
                ),
                KeyValue(
                  'Historical receipts in source',
                  inr(r.money('sourceReceivedAmount')),
                ),
                KeyValue('Source status', r.text('sourceStatus')),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Imported history · already accounted for'),
                  children: [
                    const InfoBox(
                      'The opening due is the source register’s remaining amount. Historical receipts are evidence only and have not been posted as new cash.',
                    ),
                    for (final h in r.records('sourceTransactions'))
                      KeyValue(
                        '${h.text('date').isEmpty ? 'Date not recorded' : displayDate(h.text('date'))} · ${h.text('action')}',
                        inr(h.money('amount')),
                      ),
                  ],
                ),
              ],
              if (!supplier &&
                  w.api.user?.owner == true &&
                  ['OpeningDue', 'LenDenGiven'].contains(r.text('kind')) &&
                  !r.flag('reversed')) ...[
                if (r.text('lastCorrectionReason').isNotEmpty)
                  Text(
                    'Corrected: ${r.text('lastCorrectionReason')}',
                    style: const TextStyle(color: Pro.amber),
                  ),
                TextButton.icon(
                  onPressed: () async {
                    final saved = await navigate<bool>(
                      ctx,
                      LedgerCorrectionPage(w: w, entry: r),
                    );
                    if (saved == true) reload();
                  },
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('Correct entry / history'),
                ),
              ],
              if (!supplier && w.user.owner)
                TextButton.icon(
                  onPressed: () async {
                    final saved = await navigate<bool>(
                      ctx,
                      LenDenNoteEditor(w: w, record: r, ledgerEntry: true),
                    );
                    if (saved == true) reload();
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit existing note'),
                ),
              KeyValue('Received / credited', inr(r.money('credit'))),
              if (r.optionalMoney('runningBalance') != null)
                KeyValue(
                  r.money('runningBalance').isNegative
                      ? 'Credit held after entry'
                      : 'Due after entry',
                  inr(r.money('runningBalance').absolute),
                  strong: true,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class FollowUpPage extends StatefulWidget {
  final Workspace w;
  final Record person;
  final bool quick;
  final String initialKind;
  const FollowUpPage({
    super.key,
    required this.w,
    required this.person,
    this.quick = false,
    this.initialKind = 'Note',
  }) : assert(initialKind == 'Note' || initialKind == 'Promise');
  @override
  State<FollowUpPage> createState() => _FollowUpPageState();
}

class _FollowUpPageState extends State<FollowUpPage> {
  final note = TextEditingController();
  final keyId = newCommandId();
  late String kind = widget.initialKind;
  String? promise, contact;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (kind != 'Promise' && note.text.trim().isEmpty) {
      setState(() => error = 'Add a short conversation or register note.');
      return;
    }
    if (kind == 'Promise' && promise == null) {
      setState(
        () => error = 'Choose a promised payment date, or use Note when no date is agreed.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.w.command('/lenden/followups', {
        'branchId': widget.w.branchId,
        'customerId': widget.person.id,
        'kind': kind,
        'note': note.text.trim(),
        'promiseDate': kind == 'Promise' ? promise : null,
        'nextContactDate': contact,
      }, key: keyId);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.quick
        ? kind == 'Promise'
              ? 'Add payment promise'
              : 'Add note'
        : 'Promise / follow-up',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(
        busy
            ? 'Saving…'
            : widget.quick
            ? kind == 'Promise'
                  ? 'Save promise'
                  : 'Save note'
            : 'Save follow-up',
      ),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.person.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 18),
              if (!widget.quick)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Record type'),
                  items:
                      [
                            'Promise',
                            'Call',
                            'Note',
                            'ClearPromise',
                            'ClearContact',
                            'Contacted',
                            'Unreachable',
                            'Disputed',
                          ]
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s == 'ClearPromise'
                                    ? 'Clear earlier promise'
                                    : s == 'ClearContact'
                                    ? 'Clear next contact date'
                                    : s,
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: (v) => setState(() => kind = v!),
                ),
              if (!widget.quick) const SizedBox(height: 16),
              if (kind == 'Promise')
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await chooseDate(
                      context,
                      promise ?? today(),
                      future: true,
                    );
                    if (d != null && mounted) setState(() => promise = d);
                  },
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    promise == null ? 'Promise date *' : displayDate(promise!),
                  ),
                ),
              if (!widget.quick) const SizedBox(height: 12),
              if (!widget.quick)
                OutlinedButton(
                  onPressed: kind == 'ClearContact'
                      ? null
                      : () async {
                          final d = await chooseDate(
                            context,
                            contact ?? today(),
                            future: true,
                          );
                          if (d != null && mounted) setState(() => contact = d);
                        },
                  child: Text(
                    kind == 'ClearContact'
                        ? 'Next contact will be cleared'
                        : contact == null
                        ? 'Next contact (optional)'
                        : displayDate(contact!),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: note,
                maxLength: 2000,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: kind == 'Promise'
                      ? 'Note (optional)'
                      : 'Conversation / note *',
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ExistingDuePage extends StatefulWidget {
  final Workspace w;
  const ExistingDuePage({super.key, required this.w});
  @override
  State<ExistingDuePage> createState() => _ExistingDuePageState();
}

class _ExistingDuePageState extends State<ExistingDuePage> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final amount = TextEditingController(),
      ref = TextEditingController(),
      desc = TextEditingController();
  final companion = TextEditingController(),
      companionPhone = TextEditingController();
  Record? person;
  String date = today();
  String? due, error;
  bool busy = false;
  @override
  void dispose() {
    for (final c in [amount, ref, desc, companion, companionPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || person == null) {
      setState(
        () => error = 'Choose a customer and complete the required details.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      await widget.w.command('/lenden/existing-dues', {
        'branchId': widget.w.branchId,
        'customerId': person!.id,
        'reference': ref.text.trim(),
        'description': desc.text.trim(),
        'financeReference': '',
        'amount': fieldMoney(amount).decimal,
        'businessDate': date,
        'dueDate': due,
        'companionName': companion.text.trim(),
        'companionPhone': companionPhone.text.trim(),
      }, key: keyId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Bring forward an old due',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Saving…' : 'Add to customer ledger'),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'Use this for an old handwritten/register amount, not a sale already recorded here.',
        ),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final p = await chooseParty(context, widget.w);
                    if (p != null && mounted) setState(() => person = p);
                  },
                  icon: const Icon(Icons.person_outline),
                  label: Text(person?.name ?? 'Choose customer / add new'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: amount,
                  keyboardType: decimalKeyboard,
                  validator: (v) => moneyError(v, positive: true),
                  decoration: const InputDecoration(
                    labelText: 'Amount still due *',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: ref,
                  validator: requiredValue,
                  decoration: const InputDecoration(
                    labelText: 'Register reference *',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: desc,
                  validator: requiredValue,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Item / reason *',
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () async {
                    final d = await chooseDate(context, date);
                    if (d != null && mounted) setState(() => date = d);
                  },
                  child: Text('Original date · ${displayDate(date)}'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    final d = await chooseDate(
                      context,
                      due ?? today(),
                      future: true,
                    );
                    if (d != null && mounted) setState(() => due = d);
                  },
                  child: Text(
                    due == null
                        ? 'Due / promise date (optional)'
                        : displayDate(due!),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: companion,
                  decoration: const InputDecoration(
                    labelText: 'Accompanying person (optional)',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: companionPhone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Their mobile (optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class RegisterImportPage extends StatefulWidget {
  final Workspace w;
  const RegisterImportPage({super.key, required this.w});
  @override
  State<RegisterImportPage> createState() => _RegisterImportPageState();
}

class _RegisterImportPageState extends State<RegisterImportPage> {
  final text = TextEditingController();
  String keyId = newCommandId();
  Record? preview;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> validate() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await widget.w.command('/lenden/imports/validate', {
        'branchId': widget.w.branchId,
        'csv': text.text,
      }, key: newCommandId());
      if (mounted) setState(() => preview = Record(jsonOf(value)));
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> commit() async {
    if (preview == null || preview!.records('errors').isNotEmpty) return;
    if (!await confirm(
          context,
          'Import ${preview!.integer('rowCount')} entries?',
          'Customers are matched or created by name and phone. Review the dates and total before importing.',
          'Import register',
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.w.command(
        '/lenden/imports/${preview!.id}/commit',
        {},
        key: '$keyId-post',
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Import your register',
    bottom: FilledButton(
      onPressed:
          busy || (preview != null && preview!.records('errors').isNotEmpty)
          ? null
          : preview == null
          ? validate
          : commit,
      child: Text(
        busy
            ? 'Working…'
            : preview == null
            ? 'Validate & preview'
            : 'Confirm import',
      ),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'Use all template column headers, even when optional cells are blank. Dates use DD/MM/YYYY (ISO dates are also accepted). Import up to 500 rows per file. Customers are matched or created by name and phone only after you confirm the preview.',
        ),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(
              const ClipboardData(
                text: 'name,phone,alternatePhone,reference,description,financeReference,amount,originalDate,dueDate,companionName,companionPhone\n',
              ),
            );
            if (context.mounted) {
              toast(
                context,
                'CSV template headers copied. Keep reference unique for each old due.',
              );
            }
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copy CSV template headers'),
        ),
        if (error != null) InfoBox(error!, error: true),
        OutlinedButton.icon(
          icon: const Icon(Icons.folder_open_outlined),
          label: const Text('Choose CSV file'),
          onPressed: busy
              ? null
              : () async {
                  final f = await openFile(
                    acceptedTypeGroups: [
                      const XTypeGroup(
                        label: 'CSV',
                        extensions: ['csv'],
                        mimeTypes: ['text/csv', 'text/comma-separated-values'],
                      ),
                    ],
                  );
                  if (f == null) return;
                  if (await f.length() > 1024 * 1024) {
                    if (mounted && context.mounted) {
                      toast(context, 'Use a CSV under 1 MB.');
                    }
                    return;
                  }
                  final csv = await f.readAsString();
                  if (mounted) {
                    setState(() {
                      text.text = csv;
                      preview = null;
                      keyId = newCommandId();
                    });
                  }
                },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: text,
          maxLines: 8,
          onChanged: (_) => setState(() {
            preview = null;
            keyId = newCommandId();
          }),
          decoration: const InputDecoration(
            labelText: 'CSV data',
            hintText: 'name,phone,amount,originalDate\nCustomer,9000000000,1500,2026-01-01',
          ),
        ),
        if (preview != null) ...[
          const SizedBox(height: 18),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KeyValue('Rows', '${preview!.integer('rowCount')}'),
                KeyValue(
                  'Total',
                  inr(preview!.money('totalAmount')),
                  strong: true,
                ),
                for (final e in preview!.records('errors'))
                  InfoBox(
                    'Row ${e.integer('row')}: ${e.text('message')}',
                    error: true,
                  ),
                for (final row in preview!.records('preview').take(15))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.name),
                    subtitle: Text(
                      '${row.text('phone')} · ${displayDate(row.text('businessDate'))}',
                    ),
                    trailing: Text(inr(row.money('amount'))),
                  ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

Future<void> callLedgerCustomer(
  BuildContext context,
  Workspace w,
  Record person,
) async {
  if (w.api.isDemo) {
    toast(context, 'Demo contact: no real call is opened.');
    return;
  }
  try {
    final latest = Record(
      jsonOf(
        await w.api.get(
          '/customers/${person.id}',
          query: w.query({'contactCheck': newCommandId()}),
        ),
      ),
    ).child('party');
    if (!context.mounted) return;
    if (!['', 'Clear'].contains(latest.text('safetyStatus'))) {
      toast(
        context,
        'Calling is disabled for this flagged customer. Review their status first.',
      );
      return;
    }
    final phones = [latest.text('phone'), latest.text('alternatePhone')]
        .map((p) => p.replaceAll(RegExp(r'[ ()-]'), ''))
        .where((p) => RegExp(r'^\+?\d{10,15}$').hasMatch(p))
        .toSet()
        .toList();
    if (phones.isEmpty) {
      toast(context, 'No usable phone number is saved.');
      return;
    }
    String? phone = phones.first;
    if (phones.length > 1) {
      phone = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Call · ${latest.name}'),
              ),
              for (final p in phones)
                ListTile(
                  title: Text(p),
                  trailing: const Icon(Icons.call_outlined),
                  onTap: () => Navigator.pop(c, p),
                ),
            ],
          ),
        ),
      );
    }
    if (phone == null || !context.mounted) return;
    if (!await launchUrl(
          Uri(scheme: 'tel', path: phone),
          mode: LaunchMode.externalApplication,
        ) &&
        context.mounted) {
      toast(context, 'No compatible calling app is installed.');
    }
  } catch (e) {
    if (context.mounted) toast(context, failureMessage(e));
  }
}

Future<void> reminder(BuildContext context, Workspace w, Record person) async {
  if (!['', 'Clear'].contains(person.text('safetyStatus'))) return;
  if (w.api.isDemo) {
    toast(context, 'Demo contact: no real message or call is opened.');
    return;
  }
  try {
    final value = Record(
      jsonOf(
        await w.api.get(
          '/lenden/accounts/${person.id}/reminder',
          query: w.query(),
        ),
      ),
    );
    if (!context.mounted) return;
    final draft = ReminderDraft.fromApi(value);
    final message = draft.message;
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(person.name),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'call'),
            child: const Text('Call'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'whatsapp'),
            child: const Text('Open WhatsApp'),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    final url = chosen == 'call' ? draft.call : draft.whatsapp;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      toast(context, 'No compatible contact app is installed.');
    }
  } catch (e) {
    if (context.mounted) toast(context, failureMessage(e));
  }
}

class ReminderQueuePage extends StatefulWidget {
  final Workspace w;
  final List<Record> people;
  const ReminderQueuePage({super.key, required this.w, required this.people});
  @override
  State<ReminderQueuePage> createState() => _ReminderQueuePageState();
}

class _ReminderQueuePageState extends State<ReminderQueuePage> {
  final Set<String> reviewed = {};
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Review reminder queue',
    body: BodyList(
      children: [
        const InfoBox(
          'Each contact is checked again against the server safety flag before opening a reminder. WhatsApp and calls open only when you tap. No messages are sent automatically.',
        ),
        for (final p in widget.people)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: Theme.of(context).textTheme.titleMedium),
                  Text(p.text('phone')),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => reminder(context, widget.w, p),
                        icon: const Icon(Icons.chat_outlined, size: 18),
                        label: const Text('Review / contact'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => reviewed.add(p.id)),
                        child: Text(
                          reviewed.contains(p.id)
                              ? 'Reviewed'
                              : 'Mark reviewed',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
