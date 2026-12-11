import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../domain/contact_import.dart';
import '../presentation/design.dart';

class BillingRecipientEditor extends StatefulWidget {
  final Workspace w;
  final Json initial;
  const BillingRecipientEditor({
    super.key,
    required this.w,
    required this.initial,
  });
  @override
  State<BillingRecipientEditor> createState() => _BillingRecipientEditorState();
}

class _BillingRecipientEditorState extends State<BillingRecipientEditor> {
  final form = GlobalKey<FormState>();
  final fields = <String, TextEditingController>{};
  late String state;
  @override
  void initState() {
    super.initState();
    for (final k in [
      'name',
      'businessName',
      'phone',
      'alternatePhone',
      'address',
      'gstin',
      'email',
    ]) {
      fields[k] = TextEditingController(text: '${widget.initial[k] ?? ''}');
    }
    if (fields['gstin']!.text.trim().isNotEmpty &&
        fields['businessName']!.text.trim().isEmpty) {
      fields['businessName']!.text = fields['name']!.text;
    }
    final candidate =
        '${widget.initial['stateCode'] ?? widget.w.billing.text('stateCode')}';
    state = widget.w.states.any((s) => s.text('code') == candidate)
        ? candidate
        : widget.w.billing.text('stateCode');
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  String? phone(String? value) {
    if ((value ?? '').trim().isEmpty) return null;
    try {
      normalizeContactPhone(value!);
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }

  void save() {
    if (!form.currentState!.validate()) return;
    final data = {
      for (final f in fields.entries) f.key: f.value.text.trim(),
      'stateCode': state,
    };
    data['gstin'] = data['gstin']!.toUpperCase();
    for (final k in ['phone', 'alternatePhone']) {
      if (data[k]!.isNotEmpty) data[k] = normalizeContactPhone(data[k]!);
    }
    Navigator.pop(context, data);
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Invoice billing recipient',
    bottom: FilledButton.icon(
      onPressed: save,
      icon: const Icon(Icons.check_rounded),
      label: const Text('Use billing details'),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'These details appear on this invoice / quotation. The selected customer account keeps its payments and LenDen balance.',
        ),
        Form(
          key: form,
          child: Column(
            children: [
              TextFormField(
                controller: fields['name'],
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Recipient name'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty &&
                        fields['businessName']!.text.trim().isEmpty
                    ? 'Enter a name or business name.'
                    : null,
              ),
              TextFormField(
                controller: fields['businessName'],
                maxLength: 180,
                decoration: const InputDecoration(
                  labelText: 'Business / GST legal name',
                ),
                validator: (v) =>
                    fields['gstin']!.text.trim().isNotEmpty &&
                        (v ?? '').trim().isEmpty
                    ? 'Enter the GST business name.'
                    : null,
              ),
              Pair(
                first: TextFormField(
                  controller: fields['phone'],
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  validator: phone,
                  decoration: const InputDecoration(labelText: 'Invoice phone'),
                ),
                second: TextFormField(
                  controller: fields['alternatePhone'],
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  validator: phone,
                  decoration: const InputDecoration(
                    labelText: 'Alternate phone',
                  ),
                ),
              ),
              TextFormField(
                controller: fields['address'],
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Billing address'),
                validator: (v) =>
                    fields['gstin']!.text.trim().isNotEmpty &&
                        (v ?? '').trim().isEmpty
                    ? 'Enter the GST billing address.'
                    : null,
              ),
              TextFormField(
                controller: fields['gstin'],
                maxLength: 15,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Recipient GSTIN (optional)',
                ),
                validator: (v) {
                  final gst = (v ?? '').trim().toUpperCase();
                  if (gst.isEmpty) return null;
                  if (!RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$')
                          .hasMatch(gst) ||
                      !gst.startsWith(state)) {
                    return 'GSTIN format / recipient state does not match.';
                  }
                  return null;
                },
              ),
              DropdownButtonFormField<String>(
                initialValue: state,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Billing recipient state',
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
              const SizedBox(height: 12),
              TextFormField(
                controller: fields['email'],
                maxLength: 200,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Billing email (optional)',
                ),
                validator: (v) =>
                    (v ?? '').isNotEmpty &&
                        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v!)
                    ? 'Enter a valid email.'
                    : null,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
