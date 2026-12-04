import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';
import 'parties.dart';

class OldPhonesPage extends StatelessWidget {
  final Workspace w;
  const OldPhonesPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Old phones',
    body: PagedRecords(
      workspace: w,
      path: '/used-devices/page',
      searchLabel: 'Old phone, seller or IMEI',
      header: [
        FilledButton.icon(
          onPressed: () => navigate(context, OldPhoneEditor(w: w)),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Buy old phone'),
        ),
        const SizedBox(height: 12),
      ],
      row: (c, r, reload) => MenuTile(
        title: r.text('description'),
        subtitle:
            '${r.text('customer')} · ${statusLabel(r.text('status'))}\n${r.strings('identifiers').join(' · ')}',
        icon: Icons.phonelink_setup_outlined,
        onTap: () async {
          await navigate(c, DeviceDetail(w: w, id: r.text('stockUnitId')));
          reload();
        },
      ),
    ),
  );
}

class OldPhoneEditor extends StatefulWidget {
  final Workspace w;
  final Record? customer;
  final bool exchange;
  const OldPhoneEditor({
    super.key,
    required this.w,
    this.customer,
    this.exchange = false,
  });
  @override
  State<OldPhoneEditor> createState() => _OldPhoneEditorState();
}

class _OldPhoneEditorState extends State<OldPhoneEditor> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final name = TextEditingController(),
      brand = TextEditingController(),
      ram = TextEditingController(),
      storage = TextEditingController(),
      color = TextEditingController(),
      imei = TextEditingController(),
      serial = TextEditingController(),
      battery = TextEditingController(),
      amount = TextEditingController(),
      notes = TextEditingController(),
      seller = TextEditingController(),
      aadhaar = TextEditingController();
  Record? customer;
  String condition = 'Used';
  int method = 1;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    customer = widget.customer;
    seller.text = customer?.name ?? '';
  }

  @override
  void dispose() {
    for (final c in [
      name,
      brand,
      ram,
      storage,
      color,
      imei,
      serial,
      battery,
      amount,
      notes,
      seller,
      aadhaar,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || customer == null) {
      setState(
        () => error = 'Choose the customer and complete the required details.',
      );
      return;
    }
    final body = {
      'branchId': widget.w.branchId,
      'customerId': customer!.id,
      'productVariantId': null,
      'amount': fieldMoney(amount).decimal,
      'method': method,
      'condition': condition,
      'notes': notes.text.trim(),
      'batteryHealth': int.tryParse(battery.text),
      'warrantyDays': 0,
      'oldDevice': {
        'name': name.text.trim(),
        'brand': brand.text.trim(),
        'ram': ram.text.trim(),
        'storage': storage.text.trim(),
        'color': color.text.trim(),
      },
      'device': {
        'imei1': imei.text.trim().isEmpty ? null : imei.text.trim(),
        'serial': serial.text.trim().isEmpty ? null : serial.text.trim(),
      },
      'sellerName': seller.text.trim(),
      'aadhaarLastFour': aadhaar.text.trim(),
    };
    if (widget.exchange) {
      Navigator.pop(context, body);
      return;
    }
    if (!await confirm(
      context,
      'Buy this old phone?',
      'This will receive the phone and record an actual ${methods[method]} payout to the customer.',
      'Buy & pay',
    )) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.w.command('/device-acquisitions', body, key: keyId);
      if (mounted) {
        toast(context, 'Old phone received and payout recorded.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget f(
    TextEditingController c,
    String label, {
    bool required = false,
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: c,
      keyboardType: number ? decimalKeyboard : null,
      validator: required ? requiredValue : null,
      decoration: InputDecoration(labelText: label),
    ),
  );
  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.exchange ? 'Old phone exchange' : 'Buy old phone',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(
        busy
            ? 'Saving…'
            : widget.exchange
            ? 'Add exchange'
            : 'Receive phone & pay',
      ),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.exchange
                          ? null
                          : () async {
                              final c = await chooseParty(context, widget.w);
                              if (c != null && mounted) {
                                setState(() {
                                  customer = c;
                                  seller.text = c.name;
                                });
                              }
                            },
                      icon: const Icon(Icons.person_outline_rounded),
                      label: Text(customer?.name ?? 'Choose customer / seller'),
                    ),
                    const SizedBox(height: 16),
                    f(name, 'Old device name *', required: true),
                    f(brand, 'Brand'),
                    Pair(first: f(ram, 'RAM'), second: f(storage, 'Storage')),
                    f(color, 'Colour'),
                    DropdownButtonFormField<String>(
                      initialValue: condition,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Condition'),
                      items: ['Used', 'Refurbished', 'OpenBox']
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => condition = v!),
                    ),
                  ],
                ),
              ),
              const Section('Inspection & identity'),
              Panel(
                child: Column(
                  children: [
                    f(imei, 'IMEI (optional)', number: true),
                    f(serial, 'Serial (optional)'),
                    TextFormField(
                      controller: battery,
                      keyboardType: TextInputType.number,
                      validator: (v) =>
                          v == null ||
                              v.isEmpty ||
                              ((int.tryParse(v) ?? -1) >= 0 &&
                                  (int.tryParse(v) ?? 101) <= 100)
                          ? null
                          : 'Enter 0–100',
                      decoration: const InputDecoration(
                        labelText: 'Battery health % (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    f(notes, 'Condition / inspection notes'),
                    f(seller, 'Seller name'),
                    TextFormField(
                      controller: aadhaar,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      validator: (v) =>
                          v == null ||
                              v.isEmpty ||
                              RegExp(r'^\d{4}$').hasMatch(v)
                          ? null
                          : 'Only the last four digits',
                      decoration: const InputDecoration(
                        labelText: 'Aadhaar last 4 digits (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              const Section('Valuation'),
              Panel(
                child: Column(
                  children: [
                    TextFormField(
                      controller: amount,
                      keyboardType: decimalKeyboard,
                      validator: (v) => moneyError(v, positive: true),
                      decoration: InputDecoration(
                        labelText: widget.exchange
                            ? 'Exchange credit (₹) *'
                            : 'Actual buy price paid (₹) *',
                      ),
                    ),
                    if (!widget.exchange) ...[
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        initialValue: method,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Paid by'),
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
                    ],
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
