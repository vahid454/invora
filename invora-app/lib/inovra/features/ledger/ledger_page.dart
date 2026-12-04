import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../data/report_service.dart';
import '../../presentation/components.dart';
import '../../presentation/export_actions.dart';

class LedgerPage extends StatefulWidget {
  final ShopController controller;
  const LedgerPage({super.key, required this.controller});
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  String query = '', balance = 'To collect';
  AccountSort sort = AccountSort.oldest;
  DateTime? from, to;
  Money? minimum, maximum;
  int page = 0, pageSize = 20;
  List<CustomerAccount> get filtered => LedgerFilter(
    query: query,
    balance: balance,
    from: from,
    to: to,
    minimum: minimum,
    maximum: maximum,
    sort: sort,
  ).apply(widget.controller.data.accounts);
  Future<void> filters() async {
    var balance = this.balance;
    var sort = this.sort;
    var from = this.from;
    var to = this.to;
    var minimum = this.minimum;
    var maximum = this.maximum;
    var minimumValid = true;
    var maximumValid = true;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ledger filters',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: balance,
                    decoration: const InputDecoration(
                      labelText: 'Show accounts',
                    ),
                    items: ['To collect', 'Credit', 'All entries']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => update(() => balance = v!),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<AccountSort>(
                    initialValue: sort,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sort by'),
                    items: AccountSort.values
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(
                              [
                                'Original date · oldest',
                                'Original date · newest',
                                'Customer name · A–Z',
                                'Amount · highest first',
                              ][s.index],
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => update(() => sort = v!),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Original unpaid date',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () async {
                          final d = await pickBusinessDate(
                            ctx,
                            from ?? DateTime.now(),
                          );
                          if (d != null && ctx.mounted) {
                            update(() {
                              from = d;
                              if (to != null && to!.isBefore(d)) to = d;
                            });
                          }
                        },
                        child: Text(
                          from == null ? 'From date' : dayLabel(from),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          final d = await pickBusinessDate(
                            ctx,
                            to ?? DateTime.now(),
                          );
                          if (d != null && ctx.mounted) {
                            update(() {
                              to = d;
                              if (from != null && from!.isAfter(d)) from = d;
                            });
                          }
                        },
                        child: Text(to == null ? 'To date' : dayLabel(to)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  AdaptivePair(
                    first: TextFormField(
                      initialValue: minimum?.decimal,
                      keyboardType: moneyKeyboard,
                      validator: amountError,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      decoration: const InputDecoration(
                        labelText: 'Amount min',
                        prefixText: '₹ ',
                      ),
                      onChanged: (v) {
                        try {
                          minimum = v.isEmpty ? null : Money.parse(v);
                          minimumValid = true;
                        } on FormatException {
                          minimumValid = false;
                        }
                      },
                    ),
                    second: TextFormField(
                      initialValue: maximum?.decimal,
                      keyboardType: moneyKeyboard,
                      validator: amountError,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      decoration: const InputDecoration(
                        labelText: 'Amount max',
                        prefixText: '₹ ',
                      ),
                      onChanged: (v) {
                        try {
                          maximum = v.isEmpty ? null : Money.parse(v);
                          maximumValid = true;
                        } on FormatException {
                          maximumValid = false;
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      if (!minimumValid || !maximumValid) {
                        showMessage(
                          ctx,
                          'Enter valid amounts before applying filters.',
                        );
                        return;
                      }
                      if (minimum != null &&
                          maximum != null &&
                          minimum!.compareTo(maximum!) > 0) {
                        showMessage(
                          ctx,
                          'Minimum amount must not exceed maximum.',
                        );
                        return;
                      }
                      setState(() {
                        this.balance = balance;
                        this.sort = sort;
                        this.from = from;
                        this.to = to;
                        this.minimum = minimum;
                        this.maximum = maximum;
                        page = 0;
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Apply filters'),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        this.balance = 'To collect';
                        this.sort = AccountSort.oldest;
                        this.from = null;
                        this.to = null;
                        this.minimum = null;
                        this.maximum = null;
                        page = 0;
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Reset filters'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() => page = 0);
  }

  void money(LedgerDirection direction, [ShopCustomer? customer]) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MoneyEntryPage(
            controller: widget.controller,
            direction: direction,
            customer: customer,
          ),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final accounts = filtered;
    final lastPage = accounts.isEmpty ? 0 : (accounts.length - 1) ~/ pageSize;
    final current = page > lastPage ? lastPage : page;
    final shown = accounts.skip(current * pageSize).take(pageSize).toList();
    final total = accounts.fold(Money.zero, (sum, a) => sum + a.ledger.lenaHai);
    return PageList(
      children: [
        const PageHeading(
          eyebrow: 'Give. Receive. Stay clear.',
          title: 'LenDen',
          subtitle: 'One customer. One ledger. Every rupee accounted for.',
        ),
        MetricCard(
          label: 'Lena hai · to collect',
          value: rupees(total),
          icon: Icons.call_received_rounded,
          detail: '${accounts.length} matching customer accounts',
          dark: true,
        ),
        const SizedBox(height: 16),
        AdaptivePair(
          first: FilledButton.icon(
            onPressed: () => money(LedgerDirection.give),
            icon: const Icon(Icons.north_east_rounded),
            label: const Text('Give money'),
          ),
          second: OutlinedButton.icon(
            onPressed: () => money(LedgerDirection.receive),
            icon: const Icon(Icons.south_west_rounded),
            label: const Text('Receive money'),
          ),
        ),
        if (!c.repository.supportsLedgerPosting) ...[
          const SizedBox(height: 16),
          const Notice(
            'Showing existing sale balances. Standalone Give / Receive needs the hosted ledger connection. No new ledger entries will be posted from this screen yet.',
          ),
        ],
        const SizedBox(height: 24),
        SearchBox(
          label: 'Find customer or mobile',
          onChanged: (v) => setState(() {
            query = v;
            page = 0;
          }),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: filters,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: const Text('Filter & sort'),
            ),
            StatusPill(balance),
            if (from != null ||
                to != null ||
                minimum != null ||
                maximum != null)
              const StatusPill('Filtered'),
          ],
        ),
        SectionHeading(
          'Customer register',
          action: PopupMenuButton<String>(
            tooltip: 'Export matching ledger accounts',
            onSelected: (value) => exportReport(
              context,
              value == 'balances'
                  ? ShopReportService().balances(accounts)
                  : ShopReportService().collection(accounts),
              c.identity!,
              pdf: value == 'pdf',
              demo: c.repository.isDemo,
            ),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'pdf',
                child: Text('A4 collection PDF'),
              ),
              const PopupMenuItem(
                value: 'csv',
                child: Text('Export collection CSV'),
              ),
              const PopupMenuItem(
                value: 'balances',
                child: Text('Account balances CSV'),
              ),
            ],
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_outlined, size: 20),
                  SizedBox(width: 6),
                  Text('Export'),
                ],
              ),
            ),
          ),
        ),
        if (shown.isEmpty)
          const EmptyState(
            title: 'Nothing to collect here',
            detail: 'No accounts match these filters. Customers without ledger entries are not listed.',
            icon: Icons.task_alt_rounded,
          ),
        for (final a in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.ledger.oldestUnpaidDate == null
                        ? 'NO UNPAID ORIGINAL DATE'
                        : 'ORIGINAL DATE  ${a.ledger.oldestUnpaidDate!.iso}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .6,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    a.customer.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    a.customer.phone.isEmpty
                        ? 'Phone not recorded'
                        : a.customer.phone,
                  ),
                  if (a.customer.safety != CustomerSafety.clear) ...[
                    const SizedBox(height: 10),
                    const StatusPill(
                      'Internally flagged · do not contact',
                      warning: true,
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    rupees(a.ledger.balance.absolute),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: InovraTheme.pine,
                      letterSpacing: -1,
                    ),
                  ),
                  Text(
                    a.ledger.balance.isNegative
                        ? 'Dena hai · customer credit held'
                        : a.ledger.balance.isPositive
                        ? 'Lena hai · customer pays shop'
                        : 'Settled',
                  ),
                  if (a.ledger.unpaidOrigins.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '${a.ledger.unpaidOrigins.length} separate unpaid dates · see statement',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilledButton(
                        onPressed: () =>
                            money(LedgerDirection.receive, a.customer),
                        child: const Text('Receive'),
                      ),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CustomerStatementPage(
                              controller: c,
                              customerId: a.customer.id,
                            ),
                          ),
                        ),
                        child: const Text('Statement'),
                      ),
                      TextButton(
                        onPressed: a.customer.safety != CustomerSafety.clear
                            ? null
                            : () => contactCustomer(context, c, a),
                        child: const Text('Remind'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        SurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text(
                    'Rows per page',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  DropdownButton<int>(
                    value: pageSize,
                    items: [20, 50, 100]
                        .map(
                          (n) => DropdownMenuItem(value: n, child: Text('$n')),
                        )
                        .toList(),
                    onChanged: (n) => setState(() {
                      pageSize = n!;
                      page = 0;
                    }),
                  ),
                  Text(
                    accounts.isEmpty
                        ? '0 accounts'
                        : '${current * pageSize + 1}–${current * pageSize + shown.length} of ${accounts.length}',
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: current == 0
                        ? null
                        : () => setState(() => page = current - 1),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Previous'),
                  ),
                  TextButton.icon(
                    onPressed: current >= lastPage
                        ? null
                        : () => setState(() => page = current + 1),
                    label: const Text('Next'),
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class MoneyEntryPage extends StatefulWidget {
  final ShopController controller;
  final LedgerDirection direction;
  final ShopCustomer? customer;
  const MoneyEntryPage({
    super.key,
    required this.controller,
    required this.direction,
    this.customer,
  });
  @override
  State<MoneyEntryPage> createState() => _MoneyEntryPageState();
}

class _MoneyEntryPageState extends State<MoneyEntryPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _phone = TextEditingController(),
      _amount = TextEditingController();
  final _address = TextEditingController(), _note = TextEditingController();
  final _companion = TextEditingController(),
      _companionPhone = TextEditingController();
  late final String command = newCommandId();
  ShopCustomer? customer;
  DateTime date = DateTime.now();
  DateTime? promise;
  bool busy = false;
  String? error;
  bool get giving => widget.direction == LedgerDirection.give;
  @override
  void initState() {
    super.initState();
    customer = widget.customer;
    if (customer != null) fill(customer!);
  }

  void fill(ShopCustomer c) {
    _name.text = c.name;
    _phone.text = c.phone;
    _address.text = c.address;
    _companion.text = c.companionName;
    _companionPhone.text = c.companionPhone;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _amount,
      _address,
      _note,
      _companion,
      _companionPhone,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!_form.currentState!.validate() ||
        busy ||
        !widget.controller.repository.supportsLedgerPosting) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final person = ShopCustomer(
        id: customer?.id ?? 'phone-${_phone.text.trim()}',
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        companionName: _companion.text.trim(),
        companionPhone: _companionPhone.text.trim(),
        safety: customer?.safety ?? CustomerSafety.clear,
      );
      await widget.controller.repository.recordMoney(
        commandId: command,
        customer: person,
        amount: Money.parse(_amount.text),
        direction: widget.direction,
        date: date,
        note: _note.text.trim(),
        promiseDate: promise,
      );
      if (!mounted) return;
      showMessage(
        context,
        widget.controller.repository.isDemo
            ? 'Saved in the demo ledger only.'
            : 'Money recorded.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(giving ? 'Give money' : 'Receive money')),
    body: PageList(
      children: [
        PageHeading(
          title: giving ? 'Money given.' : 'Money received.',
          subtitle: giving
              ? 'Adds to what the customer owes your shop.'
              : 'Reduces what the customer owes. No invoice selection needed.',
        ),
        if (!widget.controller.repository.supportsLedgerPosting)
          const Notice(
            'The hosted ledger is not connected yet. This form cannot post money to your live account.',
          ),
        if (error != null) Notice(error!, error: true),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.controller.data.customers.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        initialValue: customer?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Existing customer',
                        ),
                        items: widget.controller.data.customers
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  '${c.name} · ${c.phone}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) => setState(() {
                          customer = widget.controller.data.customers
                              .firstWhere((c) => c.id == id);
                          fill(customer!);
                        }),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          customer = null;
                          _name.clear();
                          _phone.clear();
                          _address.clear();
                          _companion.clear();
                          _companionPhone.clear();
                        }),
                        child: const Text('Use a new customer instead'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextFormField(
                      controller: _name,
                      validator: requiredText,
                      decoration: const InputDecoration(
                        labelText: 'Customer name *',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      validator: (v) =>
                          RegExp(r'^\+?\d{10,13}$').hasMatch(v ?? '')
                          ? null
                          : 'Enter a valid mobile number',
                      decoration: const InputDecoration(
                        labelText: 'Mobile number *',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _address,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Address (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    AdaptivePair(
                      first: TextFormField(
                        controller: _companion,
                        decoration: const InputDecoration(
                          labelText: 'Companion name',
                          helperText: 'Optional',
                        ),
                      ),
                      second: TextFormField(
                        controller: _companionPhone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Companion mobile',
                          helperText: 'Optional',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _amount,
                      keyboardType: moneyKeyboard,
                      validator: (v) => amountError(v, positive: true),
                      decoration: const InputDecoration(
                        labelText: 'Amount *',
                        prefixText: '₹ ',
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final d = await pickBusinessDate(context, date);
                        if (d != null && mounted) setState(() => date = d);
                      },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text('Original date · ${dayLabel(date)}'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _note,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Reason / register reference (optional)',
                      ),
                    ),
                    if (giving) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final d = await pickBusinessDate(
                            context,
                            promise ?? DateTime.now(),
                            future: true,
                          );
                          if (d != null && mounted) setState(() => promise = d);
                        },
                        icon: const Icon(Icons.event_outlined),
                        label: Text(
                          promise == null
                              ? 'Add promise date (optional)'
                              : 'Promise · ${dayLabel(promise)}',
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
              const SizedBox(height: 24),
              FilledButton(
                onPressed:
                    busy || !widget.controller.repository.supportsLedgerPosting
                    ? null
                    : submit,
                child: Text(
                  busy
                      ? 'Saving…'
                      : giving
                      ? 'Record money given'
                      : 'Record money received',
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class CustomerStatementPage extends StatelessWidget {
  final ShopController controller;
  final String customerId;
  const CustomerStatementPage({
    super.key,
    required this.controller,
    required this.customerId,
  });
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final a = controller.data.accounts
          .where((a) => a.customer.id == customerId)
          .firstOrNull;
      if (a == null) {
        final customer = controller.data.customers
            .where((c) => c.id == customerId)
            .firstOrNull;
        return Scaffold(
          appBar: AppBar(title: const Text('Customer details')),
          body: PageList(
            children: [
              PageHeading(
                title: customer?.name ?? 'Customer',
                subtitle:
                    '${customer?.phone ?? ''}\n${customer?.address ?? ''}',
              ),
              const EmptyState(
                title: 'No customer dues',
                detail: 'There are no entries in this customer’s ledger.',
                icon: Icons.task_alt_rounded,
              ),
            ],
          ),
        );
      }
      var running = Money.zero;
      final rows = <List<String>>[];
      for (final e in a.ledger.entries) {
        running += e.balanceChange;
        rows.add([
          e.originalDate.iso,
          e.direction == LedgerDirection.give ? 'Given / charged' : 'Received',
          e.amount.decimal,
          running.decimal,
          e.note,
        ]);
      }
      final report = ReportDocument(
        'Statement - ${a.customer.name}',
        ['Original date', 'Entry', 'INR amount', 'INR balance', 'Reference'],
        rows,
        '${a.customer.phone} | ${a.customer.address} | ${a.ledger.balance.isNegative ? 'Credit held' : 'To collect'} INR ${a.ledger.balance.absolute.decimal}',
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Customer statement')),
        body: PageList(
          children: [
            PageHeading(
              eyebrow: 'One continuous ledger',
              title: a.customer.name,
              subtitle: '${a.customer.phone}\n${a.customer.address}',
            ),
            MetricCard(
              label: a.ledger.balance.isNegative
                  ? 'Dena hai · credit held'
                  : 'Lena hai · to collect',
              value: rupees(a.ledger.balance.absolute),
              icon: Icons.account_balance_wallet_outlined,
              dark: true,
            ),
            const SizedBox(height: 16),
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
                  label: const Text('Print / share statement'),
                ),
                OutlinedButton(
                  onPressed: () => exportReport(
                    context,
                    report,
                    controller.identity!,
                    pdf: false,
                    demo: controller.repository.isDemo,
                  ),
                  child: const Text('CSV'),
                ),
              ],
            ),
            const SectionHeading('Ledger entries'),
            for (var i = 0; i < rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rows[i][0], style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 8),
                      Text(
                        rows[i][1],
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(rows[i][4]),
                      const SizedBox(height: 12),
                      DetailLine('Amount', '₹${rows[i][2]}', strong: true),
                      DetailLine('Running balance', '₹${rows[i][3]}'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

Future<void> contactCustomer(
  BuildContext context,
  ShopController controller,
  CustomerAccount account,
) async {
  if (!canContactCustomer(account.customer.safety)) return;
  if (controller.repository.isDemo) {
    showMessage(
      context,
      'Demo contact only. No real call or message will be opened.',
    );
    return;
  }
  final phone = account.customer.phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (phone.length < 10) {
    showMessage(
      context,
      'Add a valid customer mobile number before contacting.',
    );
    return;
  }
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(account.customer.name),
            subtitle: Text(account.customer.phone),
          ),
          ListTile(
            leading: const Icon(Icons.call_outlined),
            title: const Text('Open phone dialler'),
            onTap: () => Navigator.pop(ctx, 'call'),
          ),
          ListTile(
            leading: const Icon(Icons.chat_outlined),
            title: const Text('Review WhatsApp reminder'),
            subtitle: const Text('You review and send it in WhatsApp.'),
            onTap: () => Navigator.pop(ctx, 'whatsapp'),
          ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  final text =
      'Hello ${account.customer.name},\n\nThis is a payment reminder from ${controller.identity!.shopName}. Your outstanding shop balance is ${rupees(account.ledger.lenaHai)}. Please pay as promised to keep your account in good standing. If you need more time, please contact the shop to agree a new date.\n\nThank you,\n${controller.identity!.shopName}';
  final uri = action == 'call'
      ? Uri(scheme: 'tel', path: phone)
      : Uri.https('wa.me', '/${phone.length == 10 ? '91$phone' : phone}', {
          'text': text,
        });
  try {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      showMessage(context, 'No compatible app is available.');
    }
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'Could not open the contact app.');
    }
  }
}
