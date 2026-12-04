import 'package:material_ui/material_ui.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../presentation/components.dart';
import '../../presentation/export_actions.dart';

class SaleFormPage extends StatefulWidget {
  final ShopController controller;
  final StockItem item;
  const SaleFormPage({super.key, required this.controller, required this.item});
  @override
  State<SaleFormPage> createState() => _SaleFormPageState();
}

class _SaleFormPageState extends State<SaleFormPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _phone = TextEditingController(),
      _address = TextEditingController();
  final _otherPhone = TextEditingController(),
      _search = TextEditingController();
  final _price = TextEditingController(),
      _discount = TextEditingController(text: '0');
  final _cash = TextEditingController(text: '0'),
      _upi = TextEditingController(text: '0');
  final _card = TextEditingController(text: '0'),
      _finance = TextEditingController(text: '0');
  late final String command = newCommandId();
  String provider = 'None', query = '';
  ShopCustomer? selected;
  bool busy = false;
  String? error;
  DateTime date = DateTime.now();
  @override
  void initState() {
    super.initState();
    _price.text = widget.item.price.isPositive ? widget.item.price.decimal : '';
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _address,
      _otherPhone,
      _search,
      _price,
      _discount,
      _cash,
      _upi,
      _card,
      _finance,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Money amount(TextEditingController c) =>
      Money.parse(c.text.isEmpty ? '0' : c.text);
  SaleSettlement? get preview {
    try {
      return SaleSettlement.calculate(
        subtotal: amount(_price),
        discount: amount(_discount),
        cash: amount(_cash),
        upi: amount(_upi),
        card: amount(_card),
        financeReceivable: provider == 'None' ? Money.zero : amount(_finance),
        financeProvider: provider,
      );
    } on FormatException {
      return null;
    }
  }

  void choose(ShopCustomer c) => setState(() {
    selected = c;
    _name.text = c.name;
    _phone.text = c.phone;
    _otherPhone.text = c.otherPhone;
    _address.text = c.address;
    query = '';
    _search.clear();
  });
  Future<void> review() async {
    if (!_form.currentState!.validate() || busy) return;
    final settlement = preview;
    if (settlement == null) {
      setState(
        () => error = 'Check the discount, payment and finance amounts.',
      );
      return;
    }
    if (settlement.customerCredit.isPositive) {
      setState(
        () => error = 'Received money exceeds the customer share. Correct the entered amounts.',
      );
      return;
    }
    if (selected?.safety != null && selected!.safety != CustomerSafety.clear) {
      setState(
        () => error = 'This customer is internally blocked. Ask the owner before any new dealing.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Review this sale'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.item.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text('${_name.text} · ${_phone.text}'),
              const SizedBox(height: 16),
              DetailLine('Bill total', rupees(settlement.total), strong: true),
              DetailLine('Discount', rupees(amount(_discount))),
              DetailLine('Received now', rupees(settlement.actualReceipts)),
              if (provider != 'None')
                DetailLine(
                  '$provider share',
                  rupees(settlement.financeReceivable),
                ),
              const Divider(),
              DetailLine(
                'Customer still owes',
                rupees(settlement.customerDue),
                strong: true,
              ),
              const SizedBox(height: 12),
              const Text(
                'Check the amounts before posting. Sold stock cannot be sold twice.',
              ),
              if (widget.controller.repository.isDemo)
                const Text('Demo only — no real records will be changed.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm sale'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    final customer = ShopCustomer(
      id: selected?.id ?? 'phone-${_phone.text.trim()}',
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      otherPhone: _otherPhone.text.trim(),
      address: _address.text.trim(),
    );
    final draft = SaleDraft(
      commandId: command,
      itemId: widget.item.id,
      customer: customer,
      subtotal: amount(_price),
      discount: amount(_discount),
      cash: amount(_cash),
      upi: amount(_upi),
      card: amount(_card),
      finance: provider == 'None' ? Money.zero : amount(_finance),
      financeProvider: provider == 'None' ? '' : provider,
      quantity: 1,
      date: date,
    );
    try {
      await widget.controller.repository.sell(draft);
      if (!mounted) return;
      showMessage(
        context,
        widget.controller.repository.isDemo
            ? 'Demo sale recorded.'
            : 'Sale saved successfully.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = preview;
    final matches = query.isEmpty
        ? <ShopCustomer>[]
        : widget.controller.data.customers
              .where((c) => c.matches(query))
              .take(5)
              .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('New sale')),
      body: PageList(
        children: [
          PageHeading(
            eyebrow: 'At the counter',
            title: 'Make it a good sale.',
            subtitle: '${widget.item.name}\n${widget.item.identity}',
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
                      Text(
                        '1  Customer',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _search,
                        onChanged: (v) => setState(() => query = v),
                        decoration: const InputDecoration(
                          labelText: 'Find customer by name or phone',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                      ),
                      if (matches.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        for (final c in matches)
                          ListTile(
                            title: Text(c.name),
                            subtitle: Text(c.phone),
                            trailing: const Icon(Icons.add_circle_outline),
                            onTap: () => choose(c),
                          ),
                      ],
                      if (query.isNotEmpty && matches.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'New customer? Enter their details below.',
                          ),
                        ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _name,
                        validator: requiredText,
                        textCapitalization: TextCapitalization.words,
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
                        controller: _otherPhone,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Second mobile number (optional)',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _address,
                        minLines: 2,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Address (optional)',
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
                      Text(
                        '2  Price & finance',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _price,
                        keyboardType: moneyKeyboard,
                        onChanged: (_) => setState(() {}),
                        validator: (v) => amountError(v, positive: true),
                        decoration: const InputDecoration(
                          labelText: 'Selling price *',
                          prefixText: '₹ ',
                          helperText:
                              'Final item price, including applicable tax',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _discount,
                        keyboardType: moneyKeyboard,
                        onChanged: (_) => setState(() {}),
                        validator: amountError,
                        decoration: const InputDecoration(
                          labelText: 'Discount',
                          prefixText: '₹ ',
                          helperText:
                              'Discount reduces the bill and the customer due',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: provider,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Finance provider',
                        ),
                        items: ['None', ...financeProviders]
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => provider = v!),
                      ),
                      if (provider != 'None') ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _finance,
                          keyboardType: moneyKeyboard,
                          validator: (v) => amountError(v, positive: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Finance company amount',
                            prefixText: '₹ ',
                            helperText: 'Only the remaining customer share goes to LenDen',
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final d = await pickBusinessDate(context, date);
                          if (d != null && mounted) setState(() => date = d);
                        },
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text('Sale date · ${dayLabel(date)}'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '3  Payment received',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Enter money actually received. Leave unused methods at zero.',
                      ),
                      const SizedBox(height: 20),
                      for (final pair in [
                        (
                          name: 'Cash',
                          field: _cash,
                          icon: Icons.payments_outlined,
                        ),
                        (name: 'UPI', field: _upi, icon: Icons.qr_code_rounded),
                        (
                          name: 'Card',
                          field: _card,
                          icon: Icons.credit_card_rounded,
                        ),
                      ]) ...[
                        TextFormField(
                          controller: pair.field,
                          keyboardType: moneyKeyboard,
                          validator: amountError,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: '${pair.name} received',
                            prefixText: '₹ ',
                            prefixIcon: Icon(pair.icon),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      const Divider(),
                      const SizedBox(height: 12),
                      DetailLine(
                        'Bill total',
                        result == null ? 'Check amounts' : rupees(result.total),
                        strong: true,
                      ),
                      DetailLine(
                        'Received now',
                        result == null ? '—' : rupees(result.actualReceipts),
                      ),
                      if (provider != 'None')
                        DetailLine(
                          '$provider share',
                          result == null
                              ? '—'
                              : rupees(result.financeReceivable),
                        ),
                      DetailLine(
                        'Customer still owes',
                        result == null ? '—' : rupees(result.customerDue),
                        strong: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: busy ? null : review,
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(busy ? 'Saving sale…' : 'Review & confirm sale'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InvoiceDetailPage extends StatelessWidget {
  final SaleRecord sale;
  final ShopController controller;
  const InvoiceDetailPage({
    super.key,
    required this.sale,
    required this.controller,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Invoice details')),
    body: PageList(
      children: [
        PageHeading(
          eyebrow: sale.number,
          title: sale.customerName,
          subtitle: '${sale.phone}\n${dayLabel(sale.date)}',
        ),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StatusPill('Posted sale'),
              const SizedBox(height: 20),
              Text(
                sale.itemName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (sale.identity.isNotEmpty)
                Text('IMEI / serial · ${sale.identity}'),
              const SizedBox(height: 20),
              const Divider(),
              DetailLine('Item price', rupees(sale.subtotal)),
              DetailLine('Discount', rupees(sale.discount)),
              DetailLine(
                'Bill total',
                rupees(sale.settlement.total),
                strong: true,
              ),
              DetailLine('Cash received', rupees(sale.cash)),
              DetailLine('UPI received', rupees(sale.upi)),
              DetailLine('Card received', rupees(sale.card)),
              if (sale.financeProvider.isNotEmpty) ...[
                DetailLine('Finance provider', sale.financeProvider),
                DetailLine('Finance company share', rupees(sale.finance)),
              ],
              const Divider(),
              DetailLine(
                'Customer due at posting',
                rupees(sale.settlement.customerDue),
                strong: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => openInvoice(
            context,
            sale,
            controller.identity!,
            demo: controller.repository.isDemo,
          ),
          icon: const Icon(Icons.print_outlined),
          label: const Text('View, print or share invoice'),
        ),
        const SizedBox(height: 20),
        const Notice(
          'Warranty is covered by the brand’s authorised service partner. The customer should visit the service centre for warranty claims.',
        ),
      ],
    ),
  );
}
