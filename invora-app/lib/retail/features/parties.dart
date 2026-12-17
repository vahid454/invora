import 'lenden_notes.dart';
import '../presentation/customer_phone.dart';

import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'ledger.dart';
import 'contact_import.dart';
import 'business_workspace.dart';

class PartiesPage extends StatelessWidget {
  final Workspace w;
  final bool supplier, choosing;
  const PartiesPage({
    super.key,
    required this.w,
    this.supplier = false,
    this.choosing = false,
  });
  String get path => supplier ? '/suppliers' : '/customers';
  @override
  Widget build(BuildContext context) => Screen(
    title: choosing
        ? 'Choose ${supplier ? 'supplier' : 'customer'}'
        : supplier
        ? 'Suppliers'
        : 'Customers',
    actions: [
      if (!supplier && !choosing && w.can('customers.manage'))
        IconButton(
          tooltip: 'Import phone contacts / file',
          icon: const Icon(Icons.contact_page_outlined),
          onPressed: () async {
            await navigate(context, ContactImportPage(w: w));
            w.changed();
          },
        ),
      if (w.can(supplier ? 'supplier.manage' : 'customers.manage'))
        IconButton(
          tooltip: 'Add new contact',
          icon: const Icon(Icons.person_add_alt_1_outlined),
          onPressed: () async {
            final person = await navigate<Record>(
              context,
              PartyEditor(w: w, supplier: supplier),
            );
            if (person != null && context.mounted) {
              if (choosing) {
                Navigator.pop(context, person);
              } else {
                w.changed();
              }
            }
          },
        ),
    ],
    body: PagedRecords(
      workspace: w,
      path: path,
      desktopColumns: const [
        'Customer / supplier',
        'Mobile',
        'Alternate mobile',
        'Contact status',
      ],
      desktopCells: (r) => [
        r.name,
        r.text('phone'),
        r.text('alternatePhone'),
        customerContactStatusLabel(r.text('safetyStatus')),
      ],
      onDesktopLongPress: (c, r) => copyCustomerPhone(c, r),
      onDesktopOpen: (c, r, reload) async {
        if (choosing) {
          Navigator.pop(c, r);
          return;
        }
        await navigate(c, PartyProfile(w: w, person: r, supplier: supplier));
        reload();
      },
      searchLabel: 'Name or either mobile number',
      header: [
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Text(
            choosing
                ? 'Find an existing contact or add one here.'
                : supplier
                ? 'Purchases, payments and supplier credit.'
                : 'Contact details, dues and every customer interaction.',
          ),
        ),
      ],
      row: (ctx, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Pro.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Pro.border(context)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 9,
            ),
            leading: CircleAvatar(
              backgroundColor: Pro.tint(context),
              foregroundColor: Pro.blue,
              child: Text(
                r.name.isEmpty ? '?' : r.name.substring(0, 1).toUpperCase(),
              ),
            ),
            title: Text(
              r.name,
              style: TextStyle(
                color: Pro.text(context),
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    r.text('phone'),
                    r.text('alternatePhone'),
                  ].where((s) => s.isNotEmpty).join(' / '),
                ),
                if (!supplier &&
                    !['', 'Clear'].contains(r.text('safetyStatus')))
                  Tag(r.text('safetyStatus')),
              ],
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onLongPress: () => copyCustomerPhone(ctx, r),
            onTap: () async {
              if (choosing) {
                Navigator.pop(ctx, r);
                return;
              }
              await navigate(
                ctx,
                PartyProfile(w: w, person: r, supplier: supplier),
              );
              reload();
            },
          ),
        ),
      ),
    ),
  );
}

Future<Record?> chooseParty(
  BuildContext context,
  Workspace w, {
  bool supplier = false,
}) => navigate<Record>(
  context,
  PartiesPage(w: w, supplier: supplier, choosing: true),
);

class PartyEditor extends StatefulWidget {
  final Workspace w;
  final Record? original;
  final bool supplier;
  const PartyEditor({
    super.key,
    required this.w,
    this.original,
    this.supplier = false,
  });
  @override
  State<PartyEditor> createState() => _PartyEditorState();
}

class _PartyEditorState extends State<PartyEditor> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  final keyId = newCommandId();
  String state = '';
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final name in [
      'name',
      'phone',
      'alternatePhone',
      'address',
      'gstin',
      'email',
    ]) {
      fields[name] = TextEditingController(
        text: widget.original?.text(name) ?? '',
      );
    }
    state =
        widget.original?.text('stateCode') ??
        widget.w.billing.text('stateCode');
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final data = <String, dynamic>{
      for (final f in fields.entries) f.key: f.value.text.trim(),
      'stateCode': state,
      'creditLimit': widget.original?.json['creditLimit'],
    };
    try {
      final base = widget.supplier ? '/suppliers' : '/customers';
      final id = await widget.w.command(
        widget.original == null ? base : '$base/${widget.original!.id}',
        data,
        key: keyId,
        method: widget.original == null ? 'POST' : 'PUT',
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        Record({
          ...data,
          'id': id is String ? id : widget.original?.id,
          'safetyStatus':
              widget.original?.text('safetyStatus', 'Clear') ?? 'Clear',
        }),
      );
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title:
        '${widget.original == null ? 'Add' : 'Edit'} ${widget.supplier ? 'supplier' : 'customer'}',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Saving…' : 'Save contact'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: fields['name'],
                  validator: requiredValue,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name *'),
                ),
                const SizedBox(height: 16),
                for (final field in [
                  ('phone', 'Mobile number *'),
                  ('alternatePhone', 'Second mobile (optional)'),
                ]) ...[
                  TextFormField(
                    controller: fields[field.$1],
                    keyboardType: TextInputType.phone,
                    validator: (v) =>
                        (field.$1 == 'alternatePhone' &&
                                (v?.isEmpty ?? true)) ||
                            RegExp(r'^[+\d ()-]{7,20}$').hasMatch(v ?? '')
                        ? null
                        : 'Enter a valid phone number',
                    decoration: InputDecoration(labelText: field.$2),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: fields['address'],
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: state.isEmpty ? null : state,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'State / place of supply',
                  ),
                  items: widget.w.states
                      .map(
                        (s) => DropdownMenuItem(
                          value: s.text('code'),
                          child: Text(
                            '${s.text('code')} · ${s.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => state = v!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: fields['gstin'],
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (v) {
                    final code = v.length >= 2 ? v.substring(0, 2) : '';
                    if (widget.w.states.any((s) => s.text('code') == code)) {
                      setState(() => state = code);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'GSTIN (optional)',
                    helperText: 'GSTIN state is used when provided',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: fields['email'],
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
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

class PartyProfile extends StatelessWidget {
  final Workspace w;
  final Record person;
  final bool supplier;
  const PartyProfile({
    super.key,
    required this.w,
    required this.person,
    this.supplier = false,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: person.name,
    body: ResourceView(
      load: () => w.api.get(
        '${supplier ? '/suppliers' : '/customers'}/${person.id}',
        query: w.query(),
      ),
      builder: (ctx, raw, reload) {
        final detail = Record(jsonOf(raw)), contact = detail.child('party');
        final balance = detail.optionalMoney('balance');
        return BodyList(
          children: [
            CustomerPhoneCopy(
              person: contact,
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      style: Theme.of(ctx).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      [
                        contact.text('phone'),
                        contact.text('alternatePhone'),
                      ].where((s) => s.isNotEmpty).join(' / '),
                    ),
                    TextButton.icon(
                      onPressed: () => copyCustomerPhone(ctx, contact),
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      label: const Text('Copy phone'),
                    ),
                    if (contact.flag('contactNeedsReview'))
                      const InfoBox(
                        'This source register entry has no valid primary phone. Verify and edit the contact before using reminders.',
                      ),
                    if (contact.text('sourceCustomerId').isNotEmpty)
                      KeyValue(
                        'Source customer ID',
                        contact.text('sourceCustomerId'),
                      ),
                    if (contact.text('notes').isNotEmpty)
                      Text(contact.text('notes')),
                    if (contact.text('address').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(contact.text('address')),
                      ),
                    if (contact.text('gstin').isNotEmpty)
                      KeyValue('GSTIN', contact.text('gstin')),
                    if (!supplier) ...[
                      const SizedBox(height: 12),
                      Tag(contact.text('safetyStatus', 'Clear')),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (w.can(
                              supplier ? 'supplier.manage' : 'customers.manage',
                            ) &&
                            (supplier ||
                                w.user.owner ||
                                !contact.flag('hasLedgerHistory')))
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit contact'),
                            onPressed: () async {
                              await navigate(
                                ctx,
                                PartyEditor(
                                  w: w,
                                  supplier: supplier,
                                  original: contact,
                                ),
                              );
                              reload();
                            },
                          ),
                        if (!supplier &&
                            w.user.owner &&
                            w.can('customers.manage'))
                          TextButton(
                            onPressed: () async {
                              await navigate(
                                ctx,
                                SafetyPage(w: w, person: contact),
                              );
                              reload();
                            },
                            child: const Text('Internal safety flag'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (balance != null)
              Stat(
                label: supplier
                    ? balance.isNegative
                          ? 'Supplier owes us'
                          : 'We pay supplier'
                    : balance.isNegative
                    ? 'Dena hai · credit held'
                    : 'Lena hai · customer pays shop',
                value: inr(balance.absolute),
                icon: Icons.account_balance_wallet_outlined,
                dark: true,
              ),
            const SizedBox(height: 16),
            if (w.can('payments.create'))
              Pair(
                first: FilledButton.icon(
                  onPressed: () async {
                    await navigate(
                      ctx,
                      MoneyPage(
                        w: w,
                        person: contact,
                        supplier: supplier,
                        receive: !supplier,
                      ),
                    );
                    reload();
                  },
                  icon: const Icon(Icons.south_west_rounded),
                  label: Text(
                    supplier
                        ? 'Pay supplier'
                        : w.canCollectCustomerDues
                        ? 'Receive money'
                        : 'Request',
                  ),
                ),
                second: OutlinedButton(
                  onPressed: !supplier && !w.canCreateLenDen
                      ? null
                      : () async {
                          await navigate(
                            ctx,
                            MoneyPage(
                              w: w,
                              person: contact,
                              supplier: supplier,
                              receive: supplier,
                            ),
                          );
                          reload();
                        },
                  child: Text(supplier ? 'Receive refund' : 'Give money'),
                ),
              ),
            if (!supplier && !w.canCollectCustomerDues)
              const InfoBox(
                'The owner collects existing LenDen dues. Receive payment for a new sale during billing.',
              ),
            if (!supplier) ...[
              if (contact.text('companionName').isNotEmpty ||
                  contact.text('companionPhone').isNotEmpty)
                KeyValue(
                  'Companion contact',
                  '${contact.text('companionName')} · ${contact.text('companionPhone')}',
                ),
              MenuTile(
                title: 'Complete customer history',
                subtitle:
                    'Invoices, returns, receipts, LenDen, promises and repairs',
                icon: Icons.history_rounded,
                onTap: () => navigate(
                  ctx,
                  RecordHistoryPage(
                    w: w,
                    path: '/customers/${person.id}/history',
                    title: 'Customer history',
                  ),
                ),
              ),
            ],
            Section(
              'Account history',
              trailing:
                  !supplier &&
                      w.can('reports.export') &&
                      w.can('customers.credit.view')
                  ? TextButton.icon(
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Statement'),
                      onPressed: () => document(
                        ctx,
                        w,
                        '/customers/${person.id}/statement/pdf',
                        'Customer statement',
                      ),
                    )
                  : null,
            ),
            if (w.can('customers.credit.view'))
              MenuTile(
                title: 'Full ledger',
                subtitle: 'All charges and receipts, in one timeline',
                icon: Icons.list_alt_rounded,
                onTap: () => navigate(
                  ctx,
                  LedgerTimeline(w: w, person: contact, supplier: supplier),
                ),
              ),
            if (!supplier && w.can('customers.credit.view'))
              MenuTile(
                title: 'Payment promises & notes',
                subtitle: w.user.owner
                    ? 'Add a note or edit an existing note'
                    : 'View notes and promises',
                icon: Icons.event_note_outlined,
                onTap: () =>
                    navigate(ctx, LenDenNotesPage(w: w, person: contact)),
              ),
            for (final n in detail.records('notes'))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(child: Text(n.text('text'))),
              ),
          ],
        );
      },
    ),
  );
}

Future<bool?> editCustomerContactStatus(
  BuildContext context,
  Workspace w,
  Record person,
) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => SafetyPage(w: w, person: person, sheet: true),
  );
}

class SafetyPage extends StatefulWidget {
  final Workspace w;
  final Record person;
  final bool sheet;
  const SafetyPage({
    super.key,
    required this.w,
    required this.person,
    this.sheet = false,
  });
  @override
  State<SafetyPage> createState() => _SafetyPageState();
}

class _SafetyPageState extends State<SafetyPage> {
  final reason = TextEditingController();
  String keyId = newCommandId(), status = 'Clear', expectedStatus = 'Clear';
  Record current = const Record({});
  bool busy = false, ready = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      ready = false;
      error = null;
    });
    try {
      final value = await widget.w.detail('/customers/${widget.person.id}');
      if (!mounted) return;
      final person = value.json['party'] is Map ? value.child('party') : value;
      setState(() {
        current = person;
        expectedStatus = person.text('safetyStatus', 'Clear');
        status = expectedStatus == 'Blacklist'
            ? 'Blocked'
            : expectedStatus.isEmpty
            ? 'Clear'
            : expectedStatus;
        ready = true;
        keyId = newCommandId();
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    }
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!ready || busy) return;
    if (reason.text.trim().isEmpty || reason.text.trim().length > 500) {
      setState(() => error = 'Enter a reason for this internal change.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.w.command(
        '/customers/${widget.person.id}/safety',
        {
          'branchId': widget.w.branchId,
          'status': status,
          'reason': reason.text.trim(),
          'expectedStatus': expectedStatus,
        },
        method: 'PUT',
        key: keyId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final submit = FilledButton(
      onPressed: busy || !ready ? null : save,
      child: Text(busy ? 'Saving…' : 'Save contact status'),
    );
    final fields = <Widget>[
      Text(
        current.name.isEmpty ? widget.person.name : current.name,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 12),
      const InfoBox(
        'These labels are private to your shop. Do not contact stops reminders and calls. Blocked, Defaulter and Fraud concern also stop new dealings. Balances and history stay unchanged; receiving money remains possible.',
      ),
      if (error != null) ...[
        InfoBox(error!, error: true),
        TextButton(
          onPressed: busy ? null : load,
          child: const Text('Reload current status'),
        ),
      ],
      if (!ready && error == null) const LinearProgressIndicator(),
      if (ready) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('contact-status-$expectedStatus'),
          initialValue: status,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Status'),
          items:
              [
                    'Clear',
                    'DoNotContact',
                    'Blocked',
                    'Defaulter',
                    'Fraud',
                    if (![
                      'Clear',
                      'DoNotContact',
                      'Blocked',
                      'Defaulter',
                      'Fraud',
                    ].contains(status))
                      status,
                  ]
                  .map(
                    (v) => DropdownMenuItem(
                      value: v,
                      child: Text(customerContactStatusLabel(v)),
                    ),
                  )
                  .toList(),
          onChanged: busy
              ? null
              : (v) => setState(() {
                  status = v!;
                  keyId = newCommandId();
                }),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: reason,
          enabled: !busy,
          maxLength: 500,
          maxLines: 3,
          onChanged: (_) => keyId = newCommandId(),
          decoration: const InputDecoration(
            labelText: 'Internal reason *',
            hintText: 'Why should this contact status change?',
          ),
        ),
        if (current.text('safetyNote').isNotEmpty)
          Text(
            'Previous reason: ${current.text('safetyNote')}',
            style: TextStyle(fontSize: 12),
          ),
      ],
    ];
    if (widget.sheet) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          12,
          18,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Customer contact status',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close contact status',
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              ...fields,
              const SizedBox(height: 16),
              submit,
            ],
          ),
        ),
      );
    }
    return Screen(
      busy: busy,
      title: 'Customer contact status',
      bottom: submit,
      body: BodyList(children: fields),
    );
  }
}
