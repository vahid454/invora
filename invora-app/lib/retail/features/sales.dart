import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/retail_components.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';
import '../application/form_draft.dart';
import 'parties.dart';
import 'billing_recipient.dart';
import 'used_phones.dart';
import 'quotations.dart';
import 'settings_staff.dart';

class CheckoutPage extends StatefulWidget {
  final Workspace w;
  final StockSelection? initial;
  final bool quotation;
  final Json? quotationRequest;
  final String? quotationId;
  final String? repairJobId;
  final Record? initialCustomer;
  const CheckoutPage({
    super.key,
    required this.w,
    this.initial,
    this.quotation = false,
    this.quotationRequest,
    this.quotationId,
    this.repairJobId,
    this.initialCustomer,
  });
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  String keyId = newCommandId();
  final cash = TextEditingController(text: '0'),
      upi = TextEditingController(text: '0'),
      card = TextEditingController(text: '0'),
      discount = TextEditingController(text: '0'),
      down = TextEditingController(text: '0'),
      reference = TextEditingController();
  final note = TextEditingController();
  final List<SaleCartLine> cart = [];
  int selectionRevision = 0;
  Record? customer, quote;
  Json? reviewed, exchange, billingDetails;
  String date = today(), provider = '', draft = '';
  String? due, error, supplyState;
  String validUntil = day(DateTime.now().add(const Duration(days: 7)));
  String approvalId = "", approvalKey = newCommandId();
  bool busy = false;
  FormDraft? recovery;
  @override
  void initState() {
    super.initState();
    customer = widget.initialCustomer;
    if (widget.initial != null) addSelection(widget.initial!);
    if (widget.quotationRequest != null) loadQuotation();
    for (final c in [cash, upi, card, discount, down, reference, note]) {
      c.addListener(invalidate);
    }
    if (widget.w.api is DraftGateway &&
        widget.quotationRequest == null &&
        widget.repairJobId == null) {
      recovery = FormDraft(
        store: widget.w.api as DraftGateway,
        key: '${widget.w.branchId}.${widget.quotation ? 'quotation' : 'sale'}',
        snapshot: snapshotDraft,
        restore: restoreDraft,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) recovery!.start(context);
      });
    }
  }

  Json? snapshotDraft() {
    if (cart.isEmpty && customer == null && note.text.isEmpty) return null;
    return {
      'keyId': keyId,
      'draftId': draft,
      'customerId': customer?.id,
      'billingDetails': billingDetails,
      'date': date,
      'due': due,
      'provider': provider,
      'supplyState': supplyState,
      'validUntil': validUntil,
      'exchange': exchange,
      'fields': {
        'cash': cash.text,
        'upi': upi.text,
        'card': card.text,
        'discount': discount.text,
        'down': down.text,
        'reference': reference.text,
        'note': note.text,
      },
      'items': [
        for (final l in cart)
          {
            'productVariantId': l.product.id,
            'stockUnitId': l.unitId,
            'quantity': l.quantity,
            'unitPrice': l.price.decimal,
            'discount': l.discount.decimal,
            'taxInclusive': l.inclusive,
          },
      ],
    };
  }

  Future<void> restoreDraft(Json value) async {
    final recovered = <SaleCartLine>[];
    for (final row in recordsOf(value['items'])) {
      final product = await widget.w.detail(
        '/products/${row.text('productVariantId')}',
      );
      final unit = row.text('stockUnitId').isEmpty
          ? null
          : (await widget.w.detail(
              '/inventory/${row.text('stockUnitId')}/details',
            )).child('unit');
      recovered.add(
        SaleCartLine(
          product: product,
          unitId: unit?.id,
          identities: unit?.strings('identifiers') ?? [],
          quantity: row.integer('quantity', 1),
          price: row.money('unitPrice'),
          discount: row.money('discount'),
          inclusive: row.json['taxInclusive'] != false,
        ),
      );
    }
    final rawContact = value['customerId'] == null
        ? null
        : await widget.w.detail('/customers/${value['customerId']}');
    final contact = rawContact == null
        ? null
        : rawContact.child('party').id.isNotEmpty
        ? rawContact.child('party')
        : rawContact;
    if (!mounted ||
        (recovery != null &&
            (widget.w.api as DraftGateway).draftOwner != recovery!.owner)) {
      return;
    }
    final fields = jsonOf(value['fields']);
    setState(() {
      keyId = value['keyId'] as String;
      draft = value['draftId']?.toString() ?? '';
      customer = contact;
      billingDetails = value['billingDetails'] == null
          ? null
          : jsonOf(value['billingDetails']);
      cart.clear();
      cart.addAll(recovered);
      date = value['date']?.toString() ?? today();
      due = value['due'] as String?;
      provider = value['provider']?.toString() ?? '';
      supplyState = value['supplyState'] as String?;
      validUntil = value['validUntil']?.toString() ?? validUntil;
      exchange = value['exchange'] == null ? null : jsonOf(value['exchange']);
      for (final entry in {
        'cash': cash,
        'upi': upi,
        'card': card,
        'discount': discount,
        'down': down,
        'reference': reference,
        'note': note,
      }.entries) {
        entry.value.text = fields[entry.key]?.toString() ?? '';
      }
      quote = null;
      reviewed = null;
    });
  }

  Future<void> loadQuotation() async {
    setState(() => busy = true);
    try {
      final body = Record(widget.quotationRequest!);
      final rawCustomer = await widget.w.detail(
        '/customers/${body.text('customerId')}',
      );
      customer = rawCustomer.child('party').id.isNotEmpty
          ? rawCustomer.child('party')
          : rawCustomer;
      billingDetails = body.json['billingDetails'] == null
          ? null
          : jsonOf(body.json['billingDetails']);
      provider = body.child('finance').text('provider');
      down.text = body.child('finance').money('customerDownPayment').decimal;
      reference.text = body.child('finance').text('reference');
      note.text = body.text('note');
      supplyState = body.text('supplyStateCode');
      exchange = body.json['exchange'] == null
          ? null
          : jsonOf(body.json['exchange']);
      discount.text = body.money('checkoutDiscount').decimal;
      for (final l in body.records('items')) {
        final p = await widget.w.detail(
          '/products/${l.text('productVariantId')}',
        );
        final unit = l.text('stockUnitId').isEmpty
            ? null
            : (await widget.w.detail(
                '/inventory/${l.text('stockUnitId')}/details',
              )).child('unit');
        cart.add(
          SaleCartLine(
            product: p,
            unitId: unit?.id,
            identities: unit?.strings('identifiers') ?? [],
            quantity: l.integer('quantity'),
            price: l.money('unitPrice'),
            discount: l.money('discount'),
            inclusive: l.json['taxInclusive'] != false,
          ),
        );
      }
    } catch (e) {
      if (mounted) error = failureMessage(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveQuotation() async {
    if (reviewed == null || busy) return;
    setState(() => busy = true);
    try {
      final r = Record(
        jsonOf(
          await widget.w.command(
            '/quotations',
            reviewed!,
            key: '$keyId-quotation',
          ),
        ),
      );
      await recovery?.complete();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => QuotationDetail(w: widget.w, id: r.id),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void invalidate() {
    if (mounted) {
      setState(() {
        quote = null;
        reviewed = null;
      });
    }
  }

  @override
  void dispose() {
    recovery?.dispose();
    for (final c in [cash, upi, card, discount, down, reference, note]) {
      c.removeListener(invalidate);
      c.dispose();
    }
    super.dispose();
  }

  void addSelection(StockSelection s) {
    selectionRevision++;
    if (s.unitId != null && cart.any((l) => l.unitId == s.unitId)) {
      toast(context, 'This phone is already in the bill.');
      return;
    }
    if (s.unitId == null) {
      final same = cart
          .where((l) => l.unitId == null && l.product.id == s.product.id)
          .firstOrNull;
      if (same != null) {
        same.quantity++;
        return;
      }
    }
    cart.add(
      SaleCartLine(
        product: s.product,
        unitId: s.unitId,
        identities: s.stock.strings('identifiers'),
        price:
            s.stock.optionalMoney('sellingPrice') ??
            s.product.money('sellingPrice'),
      ),
    );
  }

  Future<void> add() async {
    final s = await navigate<StockSelection>(
      context,
      InventoryPage(w: widget.w, choosing: true),
    );
    if (s != null && mounted) {
      setState(() {
        addSelection(s);
        quote = null;
      });
    }
  }

  String get selectedSupplyState {
    if (supplyState != null) return supplyState!;
    final recipient = billingDetails == null
        ? customer
        : Record(billingDetails!);
    final gst = recipient?.text('gstin') ?? '';
    final state = gst.length >= 2
        ? gst.substring(0, 2)
        : recipient?.text('stateCode') ?? '';
    return state.isEmpty ? widget.w.billing.text('stateCode') : state;
  }

  Future<void> editBilling() async {
    if (customer == null) return;
    final value = await navigate<Json>(
      context,
      BillingRecipientEditor(
        w: widget.w,
        initial:
            billingDetails ??
            {
              ...customer!.json,
              'stateCode': customer!.text(
                'stateCode',
                widget.w.billing.text('stateCode'),
              ),
            },
      ),
    );
    if (value != null && mounted) {
      setState(() {
        billingDetails = value;
        supplyState = null;
        quote = null;
        reviewed = null;
      });
    }
  }

  Future<void> saveBillingProfile() async {
    if (customer == null || billingDetails == null || busy) return;
    setState(() => busy = true);
    try {
      final result = Record(
        jsonOf(
          await widget.w.command(
            '/customers/${customer!.id}/billing-profiles',
            {'billingDetails': billingDetails},
          ),
        ),
      );
      if (mounted) {
        setState(() {
          customer = Record({
            ...customer!.json,
            'billingProfiles': result.json['profiles'],
          });
          quote = null;
          reviewed = null;
        });
      }
      if (mounted) toast(context, 'Billing recipient saved for this customer.');
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final c = customer;
      if (c == null) {
        throw const FormatException('Choose a customer or add one here.');
      }
      final order = SaleOrder(
        branchId: widget.w.branchId,
        customerId: c.id,
        date: date,
        supplyState: selectedSupplyState,
        dueDate: due,
        lines: cart,
        cash: fieldMoney(cash),
        upi: fieldMoney(upi),
        card: fieldMoney(card),
        discount: fieldMoney(discount),
        provider: provider,
        financeReference: reference.text.trim(),
        downPayment: provider.isEmpty ? null : fieldMoney(down),
        exchange: exchange,
      );
      final body = {
        ...order.toJson(widget.w.billing.text('stateCode')),
        'note': note.text.trim(),
        if (billingDetails != null) 'billingDetails': billingDetails,
        if (widget.quotation) 'validUntil': validUntil,
        if (widget.quotation && widget.quotationId != null)
          'revisionOf': widget.quotationId,
        if (widget.repairJobId != null) 'repairJobId': widget.repairJobId,
        if (approvalId.isNotEmpty) 'approvalId': approvalId,
        if (widget.quotationId != null && !widget.quotation)
          'quotationId': widget.quotationId,
      };
      final r = await widget.w.api.preview('/sales/quote', body);
      if (mounted) {
        setState(() {
          reviewed = {
            ...body,
            if (jsonOf(r)['quoteToken'] != null)
              'quoteToken': jsonOf(r)['quoteToken'],
          };
          quote = Record(jsonOf(r));
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> requestApproval() async {
    if (reviewed == null) return;
    final reason = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Request owner approval'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Reason for discount *'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().isNotEmpty) {
                Navigator.pop(c, reason.text.trim());
              }
            },
            child: const Text('Send to owner'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (message == null || !mounted) return;
    setState(() => busy = true);
    try {
      final r = Record(
        jsonOf(
          await widget.w.command('/approvals', {
            'request': reviewed,
            'reason': message,
          }, key: approvalKey),
        ),
      );
      if (mounted) {
        setState(() {
          approvalId = r.id;
          quote = null;
          reviewed = null;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> post() async {
    if (reviewed == null || quote == null || busy) return;
    if (!await confirm(
      context,
      'Issue invoice?',
      'Total ${inr(quote!.money('total'))}. Customer remaining ${inr(quote!.money('outstanding'))}. This posts stock, payments and the customer ledger together.',
      'Issue invoice',
    )) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await recovery?.flush();
      if (draft.isEmpty) {
        final r = Record(
          jsonOf(
            await widget.w.command('/sales', reviewed!, key: '$keyId-draft'),
          ),
        );
        draft = r.id;
        await recovery?.flush();
      }
      await widget.w.command('/sales/$draft/complete', {
        if (reviewed?['quoteToken'] != null)
          'quoteToken': reviewed!['quoteToken'],
      }, key: '$keyId-complete');
      await recovery?.complete();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => InvoiceDetail(w: widget.w, id: draft),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget amount(TextEditingController c, String label) => TextFormField(
    controller: c,
    enabled: draft.isEmpty,
    keyboardType: decimalKeyboard,
    validator: moneyError,
    decoration: InputDecoration(labelText: label, prefixText: '₹ '),
  );
  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.quotation ? 'New quotation' : 'New sale',
    bottom: FilledButton.icon(
      onPressed: busy
          ? null
          : quote == null
          ? review
          : quote!.flag('requiresApproval')
          ? (approvalId.isEmpty ? requestApproval : review)
          : widget.quotation
          ? saveQuotation
          : post,
      icon: Icon(
        quote == null ? Icons.calculate_outlined : Icons.receipt_long_outlined,
      ),
      label: Text(
        busy
            ? 'Checking…'
            : quote == null
            ? 'Review total & GST'
            : quote!.flag('requiresApproval')
            ? (approvalId.isEmpty
                  ? 'Request owner discount approval'
                  : 'Check approval & totals')
            : widget.quotation
            ? 'Save quotation'
            : 'Issue invoice',
      ),
    ),
    body: BodyList(
      maxWidth: Ui.maxContent,
      children: [
        FormDraftStatus(draft: recovery),
        if (error != null) InfoBox(error!, error: true),
        if (approvalId.isNotEmpty)
          InfoBox(
            'Owner review requested. Review totals again after approval. Changing the sale invalidates its approval.',
          ),
        if (approvalId.isNotEmpty)
          TextButton(
            onPressed: () => setState(() {
              approvalId = '';
              approvalKey = newCommandId();
              quote = null;
              reviewed = null;
            }),
            child: const Text('Start a new approval request'),
          ),
        if (widget.quotation)
          OutlinedButton.icon(
            onPressed: () async {
              final d = await chooseDate(context, validUntil);
              if (d != null && mounted) {
                setState(() {
                  validUntil = d;
                  quote = null;
                  reviewed = null;
                });
              }
            },
            icon: const Icon(Icons.event_available_outlined),
            label: Text('Quotation valid until ${displayDate(validUntil)}'),
          ),

        InfoBox(
          widget.w.billing.flag('gstRegistered') &&
                  !widget.w.billing.flag('compositionDealer')
              ? 'GST invoice · product rates and place of supply decide CGST/SGST or IGST. Supplier flat pricing does not disable sales GST.'
              : widget.w.billing.flag('compositionDealer')
              ? 'Bill of supply · this shop is configured as a composition dealer; GST is not collected separately.'
              : 'GST is disabled in this shop configuration. The owner can enter a valid GSTIN and registration details in Shop settings to enable GST invoices.',
        ),
        if (!widget.w.billing.flag('gstRegistered') &&
            widget.w.can('business.settings'))
          OutlinedButton.icon(
            onPressed: () async {
              await navigate(context, ShopSettingsPage(w: widget.w));
              await widget.w.load();
              if (mounted) {
                setState(() {
                  quote = null;
                  reviewed = null;
                });
              }
            },
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Set up GST registration'),
          ),
        Form(
          key: form,
          child: PosSections(
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'CUSTOMER',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: Pro.secondary(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: draft.isNotEmpty
                          ? null
                          : () async {
                              final c = await chooseParty(context, widget.w);
                              if (c != null && mounted) {
                                setState(() {
                                  customer = c;
                                  billingDetails = null;
                                  supplyState = null;
                                  reviewed = null;
                                  quote = null;
                                });
                              }
                            },
                      icon: const Icon(Icons.person_search_outlined),
                      label: Text(
                        customer?.name ?? 'Find by name / phone · Add new',
                      ),
                    ),
                    if (customer != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '${customer!.text('phone')} · ${customer!.text('address')}',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    if (customer != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Bill to',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        billingDetails == null
                            ? 'Same as customer account'
                            : '${billingDetails!['businessName']?.toString().isNotEmpty == true ? billingDetails!['businessName'] : billingDetails!['name']} · ${billingDetails!['phone'] ?? ''}',
                      ),
                      if (customer!.records('billingProfiles').isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'billing-profiles-${customer!.id}-${billingDetails.toString()}',
                          ),
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Saved billing recipients',
                          ),
                          items: customer!
                              .records('billingProfiles')
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    '${p.text('businessName').isEmpty ? p.name : p.text('businessName')} · ${p.text('phone')}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: draft.isNotEmpty
                              ? null
                              : (id) => setState(() {
                                  billingDetails = Map.of(
                                    customer!
                                        .records('billingProfiles')
                                        .firstWhere((p) => p.id == id)
                                        .json,
                                  )..remove('id');
                                  supplyState = null;
                                  quote = null;
                                  reviewed = null;
                                }),
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: draft.isNotEmpty ? null : editBilling,
                            icon: const Icon(Icons.badge_outlined, size: 18),
                            label: const Text('Different name / GST details'),
                          ),
                          if (billingDetails != null)
                            TextButton(
                              onPressed: draft.isNotEmpty
                                  ? null
                                  : () => setState(() {
                                      billingDetails = null;
                                      supplyState = null;
                                      quote = null;
                                      reviewed = null;
                                    }),
                              child: const Text('Use account details'),
                            ),
                          if (billingDetails != null &&
                              widget.w.can('customers.manage'))
                            TextButton.icon(
                              onPressed: draft.isNotEmpty || busy
                                  ? null
                                  : saveBillingProfile,
                              icon: const Icon(
                                Icons.bookmark_add_outlined,
                                size: 18,
                              ),
                              label: const Text('Save recipient'),
                            ),
                        ],
                      ),
                      if (billingDetails != null)
                        Text(
                          'Customer account: ${customer!.name}. Any unpaid amount stays in this customer’s LenDen.',
                          style: TextStyle(fontSize: 12),
                        ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('supply-${customer?.id}-$supplyState'),
                      initialValue: selectedSupplyState.isEmpty
                          ? null
                          : selectedSupplyState,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Place of supply / delivery state',
                        helperText: 'Check the state for GST.',
                      ),
                      items: widget.w.states
                          .map(
                            (state) => DropdownMenuItem(
                              value: state.text('code'),
                              child: Text(
                                '${state.text('code')} · ${state.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: draft.isNotEmpty
                          ? null
                          : (v) => setState(() {
                              supplyState = v;
                              quote = null;
                              reviewed = null;
                            }),
                    ),
                    const SizedBox(height: 16),
                    Pair(
                      first: OutlinedButton.icon(
                        onPressed: draft.isNotEmpty
                            ? null
                            : () async {
                                final d = await chooseDate(context, date);
                                if (d != null && mounted) {
                                  setState(() {
                                    date = d;
                                    quote = null;
                                  });
                                }
                              },
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                        ),
                        label: Text(displayDate(date)),
                      ),
                      second: TextButton(
                        onPressed: () async {
                          final d = await chooseDate(
                            context,
                            due ?? today(),
                            future: true,
                          );
                          if (d != null && mounted) {
                            setState(() {
                              due = d;
                              quote = null;
                            });
                          }
                        },
                        child: Text(
                          due == null
                              ? 'Due date (optional)'
                              : displayDate(due!),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Section('Items (${cart.length})'),
              for (final l in cart)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.product.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          [
                            l.product.text('ram'),
                            l.product.text('storage'),
                            l.product.text('color'),
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                        for (final id in l.identities)
                          Text(id, style: TextStyle(fontSize: 12)),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<bool>(
                          initialValue: l.inclusive,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Selling price basis',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: true,
                              child: Text('GST included in entered price'),
                            ),
                            DropdownMenuItem(
                              value: false,
                              child: Text('Add GST to entered price'),
                            ),
                          ],
                          onChanged: draft.isEmpty
                              ? (v) => setState(() {
                                  l.inclusive = v!;
                                  invalidate();
                                })
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Pair(
                          first: TextFormField(
                            key: ValueKey(
                              '${l.product.id}-${l.unitId}-${l.inclusive}',
                            ),
                            initialValue: l.price.decimal,
                            enabled: draft.isEmpty,
                            keyboardType: decimalKeyboard,
                            validator: moneyError,
                            onChanged: (v) {
                              try {
                                l.price = Money.parse(v);
                              } catch (_) {}
                              invalidate();
                            },
                            decoration: InputDecoration(
                              labelText: l.inclusive
                                  ? 'Unit price incl. GST'
                                  : 'Unit price before GST',
                            ),
                          ),
                          second: TextFormField(
                            initialValue: '${l.quantity}',
                            enabled: l.unitId == null && draft.isEmpty,
                            keyboardType: TextInputType.number,
                            key: ValueKey(
                              '${l.product.id}-${l.unitId}-$selectionRevision',
                            ),
                            validator: (v) =>
                                (int.tryParse(v ?? '') ?? 0) > 0 &&
                                    (int.tryParse(v ?? '') ?? 0) <= 10000
                                ? null
                                : 'Use a whole quantity from 1–10,000',
                            onChanged: (v) {
                              l.quantity = int.tryParse(v) ?? 0;
                              invalidate();
                            },
                            decoration: const InputDecoration(
                              labelText: 'Quantity',
                            ),
                          ),
                        ),
                        if (draft.isEmpty)
                          TextButton.icon(
                            onPressed: () => setState(() {
                              cart.remove(l);
                              quote = null;
                            }),
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: const Text('Remove item'),
                          ),
                      ],
                    ),
                  ),
                ),
              if (draft.isEmpty)
                FilledButton.tonalIcon(
                  onPressed: add,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Add item · Search / scan'),
                ),
              const SizedBox(height: 14),
              TextFormField(
                controller: note,
                maxLength: 1000,
                minLines: 1,
                maxLines: 3,
                enabled: draft.isEmpty,
                decoration: const InputDecoration(
                  labelText: 'Invoice / LenDen note (optional)',
                  helperMaxLines: 3,
                  helperText: 'Prints on invoice and collection report.',
                ),
              ),
              if (widget.quotation)
                const InfoBox(
                  'Quotation only. Stock is not reserved and no payment or customer debt is recorded.',
                ),
              const Section('Payment & finance'),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: provider,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Finance provider',
                      ),
                      items: ['', ...providers]
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.isEmpty ? 'No finance' : p),
                            ),
                          )
                          .toList(),
                      onChanged: draft.isNotEmpty
                          ? null
                          : (v) => setState(() {
                              provider = v!;
                              quote = null;
                            }),
                    ),
                    if (provider.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      amount(down, 'Agreed cash down payment before discount'),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: reference,
                        decoration: const InputDecoration(
                          labelText: 'Finance application / reference',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const InfoBox(
                        'Exchange credit is separate from this cash down payment. Only the unpaid cash contribution after discount goes into LenDen. Finance is not cash received.',
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (!widget.quotation) amount(cash, 'Cash received now'),
                    const SizedBox(height: 12),
                    if (!widget.quotation)
                      Pair(
                        first: amount(upi, 'UPI received now'),
                        second: amount(card, 'Card received now'),
                      ),
                    if (widget.w.can('sales.create')) ...[
                      const SizedBox(height: 16),
                      amount(discount, 'Discount on this bill'),
                    ],
                  ],
                ),
              ),
              if (widget.w.can('used-devices.manage')) ...[
                const Section('Exchange (optional)'),
                OutlinedButton.icon(
                  onPressed: draft.isNotEmpty || customer == null
                      ? null
                      : () async {
                          final e = await navigate<Json>(
                            context,
                            OldPhoneEditor(
                              w: widget.w,
                              customer: customer,
                              exchange: true,
                            ),
                          );
                          if (e != null && mounted) {
                            setState(() {
                              exchange = e;
                              quote = null;
                            });
                          }
                        },
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: Text(
                    exchange == null
                        ? 'Take customer’s old phone'
                        : 'Exchange · ${inr(parseMoney(exchange!['amount']))}',
                  ),
                ),
                if (exchange != null)
                  TextButton(
                    onPressed: () => setState(() {
                      exchange = null;
                      quote = null;
                    }),
                    child: const Text('Remove exchange'),
                  ),
              ],
              if (quote != null) ...[
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Invoice recipient review',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      KeyValue('Customer account', customer?.name ?? ''),
                      KeyValue(
                        'Bill to',
                        quote!
                                .child('billToSnapshot')
                                .text('businessName')
                                .isNotEmpty
                            ? quote!
                                  .child('billToSnapshot')
                                  .text('businessName')
                            : quote!
                                  .child('billToSnapshot')
                                  .text('name', customer?.name ?? ''),
                      ),
                      if (quote!
                          .child('billToSnapshot')
                          .text('phone')
                          .isNotEmpty)
                        KeyValue(
                          'Invoice phone',
                          quote!.child('billToSnapshot').text('phone'),
                        ),
                      if (quote!
                          .child('billToSnapshot')
                          .text('gstin')
                          .isNotEmpty)
                        KeyValue(
                          'Recipient GSTIN',
                          quote!.child('billToSnapshot').text('gstin'),
                        ),
                    ],
                  ),
                ),

                const Section('Invoice review'),
                Panel(
                  child: Column(
                    children: [
                      KeyValue(
                        'Place of supply',
                        quote!.text('supplyStateName'),
                      ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Item-wise GST breakdown'),
                        children: [
                          for (final item in quote!.records('items'))
                            Panel(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(item.text('description')),
                                  KeyValue(
                                    'HSN / GST',
                                    '${item.text('hsn')} · ${item.text('rate')}%',
                                  ),
                                  KeyValue(
                                    'Taxable',
                                    inr(item.money('taxable')),
                                  ),
                                  KeyValue('GST', inr(item.money('tax'))),
                                  KeyValue('Total', inr(item.money('total'))),
                                ],
                              ),
                            ),
                        ],
                      ),
                      KeyValue(
                        widget.w.billing.flag('gstRegistered') &&
                                !widget.w.billing.flag('compositionDealer')
                            ? 'Taxable value'
                            : 'Goods value · GST not charged',
                        inr(quote!.money('taxable')),
                      ),
                      if (quote!.flag('interstate'))
                        KeyValue('IGST', inr(quote!.money('igst')))
                      else ...[
                        KeyValue('CGST', inr(quote!.money('cgst'))),
                        KeyValue('SGST / UTGST', inr(quote!.money('sgst'))),
                      ],
                      if (quote!.money('cess').isPositive)
                        KeyValue('Cess', inr(quote!.money('cess'))),
                      KeyValue(
                        'Discount',
                        inr(quote!.money('checkoutDiscount')),
                      ),
                      const Divider(),
                      KeyValue(
                        'Invoice total',
                        inr(quote!.money('total')),
                        strong: true,
                      ),
                      KeyValue('Received now', inr(quote!.money('received'))),
                      if (exchange != null)
                        KeyValue(
                          'Exchange credit',
                          inr(quote!.money('exchange')),
                        ),
                      if (provider.isNotEmpty)
                        KeyValue(
                          'Finance company · $provider',
                          inr(quote!.money('financePending')),
                        ),
                      const Divider(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: quote!.money('outstanding').isPositive
                              ? Pro.caution(context).withValues(alpha: .1)
                              : Pro.positive(context).withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            KeyValue(
                              'Customer remaining → LenDen',
                              inr(quote!.money('outstanding')),
                              strong: true,
                            ),
                            Text(
                              widget.quotation
                                  ? 'Estimate only. This quotation does not post a customer debt.'
                                  : quote!.money('outstanding').isPositive
                                  ? 'Only this unpaid customer amount will be added to LenDen. Payments, exchange, discount and provider finance are already accounted for.'
                                  : 'Customer contribution is settled. No new customer debt will be added to LenDen.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class InvoicesPage extends StatefulWidget {
  final Workspace w;
  final String? initialFrom,
      initialTo,
      initialProductId,
      initialBrand,
      initialCategory,
      initialStaff;
  const InvoicesPage({
    super.key,
    required this.w,
    this.initialFrom,
    this.initialTo,
    this.initialProductId,
    this.initialBrand,
    this.initialCategory,
    this.initialStaff,
  });
  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  String finance = '';
  late String? from = widget.initialFrom, to = widget.initialTo;
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Sales & invoices',
    body: PagedRecords(
      workspace: widget.w,
      path: '/sales',
      filters: {
        'from': from,
        'to': to,
        'finance': finance,
        'productVariantId': widget.initialProductId,
        'brand': widget.initialBrand,
        'category': widget.initialCategory,
        'actorId': widget.initialStaff,
      },
      searchLabel: 'Invoice number, customer or phone',
      header: [
        FilledButton.icon(
          onPressed: () => navigate(context, CheckoutPage(w: widget.w)),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New sale'),
        ),
        const SizedBox(height: 16),
        Pair(
          first: DropdownButtonFormField<String>(
            initialValue: finance,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Finance provider'),
            items: ['', ...providers]
                .map(
                  (v) => DropdownMenuItem(
                    value: v,
                    child: Text(v.isEmpty ? 'All providers' : v),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => finance = v!),
          ),
          second: OutlinedButton.icon(
            onPressed: () async {
              final d = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2000),
                lastDate: DateTime.now(),
              );
              if (d != null && mounted) {
                setState(() {
                  from = day(d.start);
                  to = day(d.end);
                });
              }
            },
            icon: const Icon(Icons.date_range_outlined),
            label: Text(from == null ? 'Date range' : 'Date filter on'),
          ),
        ),
        if (from != null)
          TextButton(
            onPressed: () => setState(() {
              from = null;
              to = null;
            }),
            child: const Text('Clear dates'),
          ),
        const SizedBox(height: 12),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: InkWell(
            onTap: () async {
              await navigate(c, InvoiceDetail(w: widget.w, id: r.id));
              reload();
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Tag(r.text('status')),
                    if (r.text('financeProvider').isNotEmpty)
                      Tag(r.text('financeProvider')),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  r.text('number').isEmpty ? 'Invoice draft' : r.text('number'),
                  style: Theme.of(c).textTheme.titleMedium,
                ),
                Text(
                  r.text(
                    'partyName',
                    r.text('customerName', r.text('customer')),
                  ),
                ),
                KeyValue(
                  displayDate(r.text('businessDate')),
                  inr(r.money('total')),
                  strong: true,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class InvoiceDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const InvoiceDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Invoice',
    actions: [
      IconButton(
        tooltip: 'Print / download invoice',
        onPressed: () => document(context, w, '/invoices/$id/pdf', 'Invoice'),
        icon: const Icon(Icons.print_outlined),
      ),
    ],
    body: ResourceView(
      load: () => w.api.get('/sales/$id'),
      builder: (c, raw, reload) {
        final r = Record(jsonOf(raw));
        return BodyList(
          children: [
            Panel(
              color: Pro.navy,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tag(r.text('status')),
                  const SizedBox(height: 16),
                  Text(
                    r.text('number').isEmpty
                        ? 'Draft invoice'
                        : r.text('number'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    inr(r.money('total')),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    displayDate(r.text('businessDate')),
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (r.child('billToSnapshot').json.isNotEmpty)
              Panel(
                child: Column(
                  children: [
                    KeyValue(
                      'Bill to',
                      r.child('billToSnapshot').text('businessName').isEmpty
                          ? r.child('billToSnapshot').name
                          : r.child('billToSnapshot').text('businessName'),
                    ),
                    KeyValue(
                      'Invoice phone',
                      r.child('billToSnapshot').text('phone'),
                    ),
                    KeyValue(
                      'Customer account',
                      r.child('customerSnapshot').name,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (r.text('status') == 'Draft')
              DraftPost(w: w, path: '/sales/$id/complete', onDone: reload),
            if (r.text('status') != 'Draft')
              FilledButton.icon(
                onPressed: () => document(
                  c,
                  w,
                  '/invoices/$id/pdf',
                  'Invoice ${r.text('number')}',
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Open / print / share invoice'),
              ),
            if (r.text('status') == 'Completed' && !w.api.isDemo)
              OutlinedButton.icon(
                onPressed: () => document(
                  c,
                  w,
                  '/invoices/$id/pdf',
                  'Thermal invoice ${r.text('number')}',
                  query: const {'paper': '80mm'},
                ),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Print thermal invoice · 80 mm'),
              ),
            const Section('Notes'),
            if (r.text('note').isNotEmpty) InfoBox(r.text('note')),
            for (final n in r.records('invoiceNotes'))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InfoBox(n.text('note')),
              ),
            if (r.text('status') == 'Completed' &&
                w.user.owner &&
                w.can('customers.manage'))
              OutlinedButton.icon(
                onPressed: () async {
                  await navigate(c, InvoiceNotePage(w: w, id: id));
                  reload();
                },
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('Add invoice / ledger note'),
              ),
            const Section('Payment summary'),
            Panel(
              child: Column(
                children: [
                  KeyValue('Taxable', inr(r.money('taxable'))),
                  KeyValue('CGST', inr(r.money('cgst'))),
                  KeyValue('SGST / UTGST', inr(r.money('sgst'))),
                  KeyValue('IGST', inr(r.money('igst'))),
                  KeyValue('Received', inr(r.money('paid'))),
                  if (r.text('financeProvider').isNotEmpty) ...[
                    KeyValue('Finance provider', r.text('financeProvider')),
                    KeyValue(
                      'Assigned to finance',
                      inr(r.money('financeAssigned')),
                    ),
                    if (r.text('financeReference').isNotEmpty)
                      KeyValue('Finance reference', r.text('financeReference')),
                  ],
                  KeyValue(
                    'Customer outstanding',
                    inr(r.money('outstanding')),
                    strong: true,
                  ),
                ],
              ),
            ),
            const Section('Description of goods / items'),
            for (final l in r.records('items'))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.text('description'),
                        style: Theme.of(c).textTheme.titleMedium,
                      ),
                      Text(
                        'HSN ${l.text('hsn')} · Qty ${l.text('quantity')} · Returned ${l.text('returnedQuantity')}',
                      ),
                      for (final identity
                          in l.strings('identifiers').isNotEmpty
                              ? l.strings('identifiers')
                              : invoiceIdentities(l.text('identifiersJson')))
                        Text(identity, style: TextStyle(fontSize: 12)),
                      KeyValue('Line total', inr(l.money('total'))),
                    ],
                  ),
                ),
              ),
            if (w.user.owner &&
                w.can('sales.return') &&
                r.text('status') != 'Draft')
              OutlinedButton.icon(
                onPressed: () async {
                  await navigate(c, ReturnEditor(w: w, sale: r));
                  reload();
                },
                icon: const Icon(Icons.assignment_return_outlined),
                label: const Text('Return item / refund'),
              ),
          ],
        );
      },
    ),
  );
}

class DraftPost extends StatefulWidget {
  final Workspace w;
  final String path;
  final VoidCallback onDone;
  const DraftPost({
    super.key,
    required this.w,
    required this.path,
    required this.onDone,
  });
  @override
  State<DraftPost> createState() => _DraftPostState();
}

class _DraftPostState extends State<DraftPost> {
  bool busy = false;
  String? error;
  final keyId = newCommandId();
  @override
  Widget build(BuildContext context) => ResourceView(
    load: () async {
      final base = widget.path.replaceFirst('/complete', '');
      final body = jsonOf(await widget.w.api.get('$base/draft'));
      final q = await widget.w.api.preview(
        base.startsWith('/sales') ? '/sales/quote' : '/purchases/quote',
        body,
      );
      return {'request': body, 'quote': q};
    },
    builder: (c, raw, reload) {
      final result = Record(jsonOf(raw)),
          quote = Record(jsonOf(jsonOf(raw)['quote']));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const InfoBox(
            'Draft — no stock or money posted. Review the saved request and current server total before posting.',
          ),
          KeyValue('Current total', inr(quote.money('total')), strong: true),
          if (widget.path.startsWith('/sales'))
            KeyValue('Customer remaining', inr(quote.money('outstanding'))),
          ExpansionTile(
            title: const Text('Saved item and payment details'),
            children: [
              SelectableText(
                const JsonEncoder.withIndent('  ')
                    .convert(result.child('request').json),
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          if (error != null) InfoBox(error!, error: true),
          OutlinedButton(
            onPressed: busy
                ? null
                : () async {
                    if (!await confirm(
                      context,
                      'Post saved draft?',
                      'Post the saved values at the reviewed total of ${inr(quote.money('total'))}.',
                      'Post draft',
                    )) {
                      return;
                    }
                    setState(() => busy = true);
                    try {
                      await widget.w.command(widget.path, {
                        if (quote.text('quoteToken').isNotEmpty)
                          'quoteToken': quote.text('quoteToken'),
                      }, key: keyId);
                      widget.onDone();
                    } catch (e) {
                      if (mounted) setState(() => error = failureMessage(e));
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            child: Text(busy ? 'Posting…' : 'Post reviewed draft'),
          ),
        ],
      );
    },
  );
}

class ReturnEditor extends StatefulWidget {
  final Workspace w;
  final Record sale;
  const ReturnEditor({super.key, required this.w, required this.sale});
  @override
  State<ReturnEditor> createState() => _ReturnEditorState();
}

class _ReturnEditorState extends State<ReturnEditor> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final reason = TextEditingController(),
      refund = TextEditingController(text: '0'),
      reference = TextEditingController();
  final Map<String, int> selected = {};
  int method = 1;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    reason.dispose();
    refund.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() ||
        selected.values.every((q) => q == 0)) {
      return;
    }
    if (!await confirm(
      context,
      'Return these items?',
      'The server calculates the credit after the original discounts. Enter only the money actually refunded now. Stock, credit and refund are posted together.',
      'Confirm return',
    )) {
      return;
    }
    setState(() => busy = true);
    try {
      final amount = fieldMoney(refund);
      final raw = await widget.w.command('/sales/${widget.sale.id}/returns', {
        'reason': reason.text.trim(),
        'businessDate': today(),
        'cancel': false,
        'items': [
          for (final e in selected.entries)
            if (e.value > 0)
              {
                'saleItemId': e.key,
                'quantity': e.value,
                'disposition': 'Restock',
              },
        ],
        'refund': amount.isPositive
            ? {
                'amount': amount.decimal,
                'method': method,
                'reference': reference.text.trim(),
                'note': reason.text.trim(),
              }
            : null,
      }, key: keyId);
      if (!mounted) return;
      toast(context, 'Return and actual refund settled.');
      final id = Record(jsonOf(raw)).id;
      if (id.isNotEmpty) {
        await document(
          context,
          widget.w,
          '/credit-notes/$id/pdf',
          'Credit note',
        );
      }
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
    title: 'Return & refund',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Posting…' : 'Confirm return'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        const InfoBox(
          'Refund cannot exceed the credit available after the original discount and existing customer payments. Unpaid dues are reduced first.',
        ),
        Form(
          key: form,
          child: Column(
            children: [
              for (final l in widget.sale.records('items'))
                if (l.integer('quantity') > l.integer('returnedQuantity'))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.text('description')),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: selected[l.id] ?? 0,
                            decoration: const InputDecoration(
                              labelText: 'Return quantity',
                            ),
                            items: List.generate(
                              l.integer('quantity') -
                                  l.integer('returnedQuantity') +
                                  1,
                              (i) =>
                                  DropdownMenuItem(value: i, child: Text('$i')),
                            ),
                            onChanged: (v) =>
                                setState(() => selected[l.id] = v!),
                          ),
                        ],
                      ),
                    ),
                  ),
              Panel(
                child: Column(
                  children: [
                    TextFormField(
                      controller: reason,
                      validator: requiredValue,
                      decoration: const InputDecoration(labelText: 'Reason *'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: refund,
                      keyboardType: decimalKeyboard,
                      validator: moneyError,
                      decoration: const InputDecoration(
                        labelText: 'Actual refund paid now (₹)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: method,
                      decoration: const InputDecoration(
                        labelText: 'Refund method',
                      ),
                      items: methods.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => method = v!),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: reference,
                      decoration: const InputDecoration(
                        labelText: 'Refund reference (optional)',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

List<String> invoiceIdentities(String json) {
  try {
    final decoded = jsonDecode(json);
    return decoded is List ? decoded.map((v) => v.toString()).toList() : [];
  } catch (_) {
    return [];
  }
}

class InvoiceNotePage extends StatefulWidget {
  final Workspace w;
  final String id;
  const InvoiceNotePage({super.key, required this.w, required this.id});
  @override
  State<InvoiceNotePage> createState() => _InvoiceNotePageState();
}

class _InvoiceNotePageState extends State<InvoiceNotePage> {
  final note = TextEditingController(), keyId = newCommandId();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Invoice / ledger note',
    busy: busy,
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        const Text(
          'This note is appended to the invoice and customer collection report. It does not change the bill or balance.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: note,
          autofocus: true,
          maxLength: 1000,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'Note'),
        ),
      ],
    ),
    bottom: FilledButton(
      onPressed: busy
          ? null
          : () async {
              if (note.text.trim().isEmpty) return;
              setState(() => busy = true);
              try {
                await widget.w.command('/sales/${widget.id}/notes', {
                  'note': note.text.trim(),
                }, key: keyId);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: const Text('Save note'),
    ),
  );
}
