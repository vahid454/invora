import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../application/form_draft.dart';
import '../domain/records.dart';
import '../domain/hsn_suggestion.dart';
import '../scanning/label_capture.dart';
import '../scanning/label_parser.dart';
import '../scanning/device_batch.dart';
import '../scanning/batch_receive.dart';
import '../presentation/design.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';

/// One category-driven item form, reused by inventory, supplier purchases and POS.
class AddItemPage extends StatefulWidget {
  final Workspace w;
  final bool purchaseLine;
  final String? initialCode;
  final DeviceLabel? initialLabel;
  final Record? initialProduct;
  const AddItemPage({
    super.key,
    required this.w,
    this.purchaseLine = false,
    this.initialCode,
    this.initialLabel,
    this.initialProduct,
  });
  @override
  State<AddItemPage> createState() => _AddItemPageState();
}

class _PhoneFields {
  DeviceLabel? evidence;
  final imei = TextEditingController(),
      imei2 = TextEditingController(),
      sellingPrice = TextEditingController(),
      serial = TextEditingController(),
      color = TextEditingController(),
      ram = TextEditingController(),
      storage = TextEditingController();
  void dispose() {
    for (final c in [imei, imei2, sellingPrice, serial, color, ram, storage]) {
      c.dispose();
    }
  }

  Json json() => {
    if (evidence != null) 'labelSource': evidence!.source,
    if (evidence != null) 'manufacturerSku': evidence!.get('sku'),
    if (evidence != null) 'manufacturerPartNumber': evidence!.get('partNumber'),
    if (evidence != null) 'manufactured': evidence!.get('manufactured'),
    if (evidence != null) 'modelCode': evidence!.get('modelCode'),
    if (evidence != null) 'printedDescription': evidence!.get('description'),
    'device': {
      if (imei.text.trim().isNotEmpty) 'imei1': imei.text.trim(),
      if (imei2.text.trim().isNotEmpty) 'imei2': imei2.text.trim(),
      if (serial.text.trim().isNotEmpty) 'serial': serial.text.trim(),
    },
    'color': color.text.trim(),
    'ram': ram.text.trim(),
    'storage': storage.text.trim(),
    if (sellingPrice.text.trim().isNotEmpty)
      'sellingPrice': Money.parse(sellingPrice.text.trim()).decimal,
  };
}

class _AddItemPageState extends State<AddItemPage> {
  final form = GlobalKey<FormState>();
  String keyId = newCommandId();
  FormDraft? recovery;
  final name = TextEditingController(),
      price = TextEditingController(),
      cost = TextEditingController(),
      qty = TextEditingController(text: '1'),
      hsn = TextEditingController(),
      barcode = TextEditingController(),
      modelCode = TextEditingController(),
      supplierReference = TextEditingController();
  final devices = <_PhoneFields>[_PhoneFields()];
  final retiredDevices = <_PhoneFields>[];
  Record? existing;
  String category = '', brand = 'Generic', taxId = '';
  bool ready = false, busy = false, individual = false;
  String? error;
  DeviceLabel? evidence;
  String autoHsn = '', itemType = '';
  HsnSuggestion? hsnHint;
  void updateHsn() {
    if (existing != null) return;
    final hint = suggestHsn(
      name: name.text,
      category: category,
      group: categoryRule.text('group'),
      type: itemType,
    );
    if (hsn.text.isEmpty || hsn.text == autoHsn) {
      hsn.text = hint?.code ?? '';
      autoHsn = hsn.text;
    }
    hsnHint = hint;
  }

  Record get categoryRule =>
      widget.w.categories.where((c) => c.name == category).firstOrNull ??
      const Record({});
  bool get needsImei =>
      existing?.flag('requiresImei') == true ||
      categoryRule.flag('requiresImei') ||
      categoryRule.text('group') == 'Mobile' ||
      category == 'Mobile';
  bool get serialized =>
      needsImei || existing?.flag('serialized') == true || individual;
  @override
  void initState() {
    super.initState();
    name.addListener(onItemChanged);
    load();
  }

  Map<String, TextEditingController> get draftFields => {
    'name': name,
    'price': price,
    'cost': cost,
    'quantity': qty,
    'hsn': hsn,
    'barcode': barcode,
    'modelCode': modelCode,
    'supplierReference': supplierReference,
  };
  Json? snapshotDraft() {
    if (name.text.isEmpty &&
        devices.every((d) => d.imei.text.isEmpty && d.serial.text.isEmpty)) {
      return null;
    }
    return {
      'keyId': keyId,
      'fields': {for (final e in draftFields.entries) e.key: e.value.text},
      'existingId': existing?.id,
      'category': category,
      'brand': brand,
      'taxId': taxId,
      'individual': individual,
      'itemType': itemType,
      'devices': [
        for (final d in devices)
          {
            'imei': d.imei.text,
            'imei2': d.imei2.text,
            'serial': d.serial.text,
            'sellingPrice': d.sellingPrice.text,
            'ram': d.ram.text,
            'storage': d.storage.text,
            'color': d.color.text,
          },
      ],
    };
  }

  Future<void> restoreDraft(Json data) async {
    final model = data['existingId'] == null
        ? null
        : await widget.w.detail('/products/${data['existingId']}');
    if (!mounted ||
        (recovery != null &&
            (widget.w.api as DraftGateway).draftOwner != recovery!.owner)) {
      return;
    }
    setState(() {
      keyId = data['keyId'] as String;
      existing = model;
      category = data['category']?.toString() ?? category;
      brand = data['brand']?.toString() ?? brand;
      taxId = data['taxId']?.toString() ?? taxId;
      individual = data['individual'] == true;
      itemType = data['itemType']?.toString() ?? '';
      final fields = jsonOf(data['fields']);
      for (final entry in draftFields.entries) {
        entry.value.text = fields[entry.key]?.toString() ?? '';
      }
      retiredDevices.addAll(devices);
      devices.clear();
      for (final row in recordsOf(data['devices'])) {
        final d = _PhoneFields();
        for (final e in {
          'imei': d.imei,
          'imei2': d.imei2,
          'serial': d.serial,
          'sellingPrice': d.sellingPrice,
          'ram': d.ram,
          'storage': d.storage,
          'color': d.color,
        }.entries) {
          e.value.text = row.text(e.key);
        }
        devices.add(d);
      }
      if (devices.isEmpty) devices.add(_PhoneFields());
    });
  }

  void onItemChanged() {
    if (mounted) setState(updateHsn);
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      await widget.w.catalog();
      if (!mounted) return;
      setState(() {
        category = widget.w.categories.firstOrNull?.name ?? '';
        taxId =
            widget.w.taxes
                .where((t) => t.money('rate') == Money.parse('18'))
                .firstOrNull
                ?.id ??
            widget.w.taxes.firstOrNull?.id ??
            '';
        if (needsImei) {
          hsn.text = '85171300';
          autoHsn = hsn.text;
        }
        if (widget.initialProduct != null) applyProduct(widget.initialProduct!);
        final code = widget.initialCode;
        if (code != null) {
          if (RegExp(r'^\d{15}$').hasMatch(code)) {
            devices.first.imei.text = code;
          } else {
            barcode.text = code;
            category =
                widget.w.categories
                    .where((c) => c.name == 'Accessories')
                    .firstOrNull
                    ?.name ??
                category;
            hsn.clear();
          }
        }
        if (widget.initialLabel != null) {
          applyLabel(widget.initialLabel!, devices.first);
        }
        updateHsn();
        ready = true;
      });
      if (widget.w.api is DraftGateway) {
        recovery = FormDraft(
          store: widget.w.api as DraftGateway,
          key:
              '${widget.w.branchId}.${widget.purchaseLine ? 'purchase-item' : 'stock-item'}',
          snapshot: snapshotDraft,
          restore: restoreDraft,
        );
        if (mounted) {
          setState(() {});
          await recovery!.start(context);
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    }
  }

  @override
  void dispose() {
    recovery?.dispose();
    name.removeListener(onItemChanged);
    for (final c in [
      name,
      price,
      cost,
      qty,
      hsn,
      barcode,
      modelCode,
      supplierReference,
    ]) {
      c.dispose();
    }
    for (final d in [...devices, ...retiredDevices]) {
      d.dispose();
    }
    super.dispose();
  }

  void applyLabel(
    DeviceLabel label,
    _PhoneFields target, {
    bool updateModel = true,
  }) {
    target.evidence = label;
    if (updateModel || evidence == null) evidence = label;
    if (existing == null && updateModel) {
      if (label.get('name').isNotEmpty) name.text = label.get('name');
      if (label.get('brand').isNotEmpty) brand = label.get('brand');
      if (label.get('barcode').isNotEmpty) barcode.text = label.get('barcode');
      if (label.get('modelCode').isNotEmpty) {
        modelCode.text = label.get('modelCode');
      }
      if (label.get('imei1').isNotEmpty) {
        category =
            widget.w.categories
                .where((c) => c.text('group') == 'Mobile' || c.name == 'Mobile')
                .firstOrNull
                ?.name ??
            category;
      }
    }
    for (final e in {
      'imei1': target.imei,
      'imei2': target.imei2,
      'serial': target.serial,
      'color': target.color,
      'ram': target.ram,
      'storage': target.storage,
    }.entries) {
      if (label.get(e.key).isNotEmpty) e.value.text = label.get(e.key);
    }
    updateHsn();
  }

  Future<void> readLabel([_PhoneFields? target]) async {
    final label = await captureBoxLabel(context);
    if (label == null || !mounted) return;
    if (existing != null &&
        label.get('brand').isNotEmpty &&
        label.get('brand').toLowerCase() !=
            existing!.text('brand').toLowerCase()) {
      if (!await confirm(
        context,
        'Check the selected model',
        'The label brand differs from the selected model. Keep this model and use only the reviewed identity, colour and memory?',
        'Use device details',
      )) {
        return;
      }
    }
    if (!mounted) return;
    setState(
      () => applyLabel(
        label,
        target ?? devices.first,
        updateModel: target == null,
      ),
    );
  }

  Future<void> receiveBatch() async {
    final count = int.tryParse(qty.text) ?? 0;
    if (count < 1 || count > 40) {
      setState(
        () => error =
            'Enter a quantity from 1 to 40 devices per receiving batch.',
      );
      return;
    }
    final previousPrices = {
      for (final d in devices)
        (d.imei.text.isNotEmpty ? d.imei.text : d.serial.text).toUpperCase():
            d.sellingPrice.text,
    };
    final first = devices.first;
    final batch = DeviceBatch(
      expected: count,
      imeiRequired: needsImei,
      defaults: {
        'name': name.text.trim(),
        'brand': brand,
        'ram': first.ram.text.trim(),
        'storage': first.storage.text.trim(),
        'color': first.color.text.trim(),
      },
      initial: devices
          .where(
            (d) => needsImei
                ? d.imei.text.trim().isNotEmpty
                : d.serial.text.trim().isNotEmpty,
          )
          .map(
            (d) => DeviceLabel({
              ...?d.evidence?.fields,
              'imei1': d.imei.text.trim(),
              'imei2': d.imei2.text.trim(),
              'serial': d.serial.text.trim(),
              'ram': d.ram.text.trim(),
              'storage': d.storage.text.trim(),
              'color': d.color.text.trim(),
            }, source: d.evidence?.source ?? 'Reviewed receiving details'),
          )
          .toList(),
    );
    if (batch.items.length > count) {
      setState(
        () => error =
            'Remove extra captured devices or increase the target quantity.',
      );
      return;
    }
    final values = await navigate<List<DeviceLabel>>(
      context,
      BatchReceivePage(
        model: name.text.trim().isEmpty
            ? 'One product model per batch'
            : name.text.trim(),
        batch: batch,
      ),
    );
    if (values == null || !mounted) return;
    setState(() {
      if (existing == null && brand == 'Generic') {
        final readBrand = values
            .map((l) => l.get('brand'))
            .where((b) => b.isNotEmpty && b != 'Generic')
            .firstOrNull;
        if (readBrand != null) brand = readBrand;
      }
      retiredDevices.addAll(devices);
      devices.clear();
      for (final label in values) {
        final d = _PhoneFields();
        applyLabel(
          label,
          d,
          updateModel: name.text.isEmpty && existing == null,
        );
        d.sellingPrice.text =
            previousPrices[(label.get('imei1').isNotEmpty
                    ? label.get('imei1')
                    : label.get('serial'))
                .toUpperCase()] ??
            '';
        devices.add(d);
      }
      error = null;
    });
  }

  Future<void> chooseExisting() async {
    final pick = await navigate<StockSelection>(
      context,
      InventoryPage(w: widget.w, choosing: true, productsOnly: true),
    );
    if (pick == null || !mounted) return;
    setState(() => applyProduct(pick.product));
  }

  void applyProduct(Record product) {
    existing = product;
    category = product.text('category');
    brand = product.text('brand');
    name.text = product.name;
    price.text = product.money('sellingPrice').decimal;
    hsn.text = product.text('hsn');
    taxId = product.text('taxRateId');
    individual = product.flag('serialized');
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    if (serialized) {
      final count = int.tryParse(qty.text) ?? 0;
      if (count != devices.length || count < 1 || count > 40) {
        setState(
          () => error =
              'Capture $count devices before saving. ${devices.length} device rows are present.',
        );
        return;
      }
      final batch = DeviceBatch(expected: count, imeiRequired: needsImei);
      try {
        for (final d in devices) {
          batch.add(
            DeviceLabel({
              'imei1': d.imei.text.trim(),
              'imei2': d.imei2.text.trim(),
              'serial': d.serial.text.trim(),
            }),
          );
        }
      } on FormatException catch (e) {
        setState(() => error = e.message);
        return;
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await recovery?.flush();
      final count = serialized ? devices.length : int.parse(qty.text);
      if (existing == null &&
          !widget.w.brands.any(
            (b) => b.name.toLowerCase() == brand.toLowerCase(),
          )) {
        await widget.w.command('/brands', {'name': brand});
        await widget.w.catalog(force: true);
      }
      final product = {
        'name': name.text.trim(),
        'itemType': itemType,
        'modelCode': modelCode.text.trim(),
        'supplierBillReference': supplierReference.text.trim(),
        if (evidence != null) 'labelSource': evidence!.source,
        if (evidence != null) 'manufacturerSku': evidence!.get('sku'),
        if (evidence != null) 'printedDescription': evidence!.get('description'),
        'category': category,
        'brand': brand,
        'taxRateId': taxId,
        'hsn': hsn.text.trim(),
        'sellingPrice': fieldMoney(price).decimal,
        'barcode': barcode.text.trim(),
        'serialized': serialized,
        'requiresImei': needsImei,
      };
      final body = {
        'branchId': widget.w.branchId,
        'product': product,
        'existingProductVariantId': existing?.id,
        'quantity': count,
        'unitCost': fieldMoney(cost).decimal,
        'deviceStock': serialized
            ? devices.map((d) => d.json()).toList()
            : <Json>[],
        'reason': 'Stock added at counter',
      };
      if (widget.purchaseLine) {
        final value = await widget.w.command(
          '/products/for-purchase',
          body,
          key: keyId,
        );
        await recovery?.complete();
        if (mounted) Navigator.pop(context, recordsOf(value));
      } else {
        final value = Record(
          jsonOf(
            await widget.w.command('/inventory/receive', body, key: keyId),
          ),
        );
        await recovery?.complete();
        if (mounted) {
          final unit = value.records('units').firstOrNull;
          Navigator.pop(
            context,
            StockSelection(
              value.child('product'),
              unit ??
                  Record({
                    'quantity': value.integer('onHand'),
                    'sellingPrice': value.child('product').text('sellingPrice'),
                  }),
              unit?.id,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(
    TextEditingController c,
    String label, {
    bool required = false,
    bool money = false,
    bool numeric = false,
    String? Function(String?)? validator,
  }) => TextFormField(
    controller: c,
    validator:
        validator ??
        (v) {
          if (required && (v?.trim().isEmpty ?? true)) return 'Required';
          return money ? moneyError(v) : null;
        },
    keyboardType: money
        ? decimalKeyboard
        : numeric
        ? TextInputType.number
        : null,
    decoration: InputDecoration(labelText: label),
  );
  @override
  Widget build(BuildContext context) => Screen(
    title: widget.purchaseLine ? 'Add purchase item' : 'Add item',
    busy: busy,
    bottom: FilledButton.icon(
      onPressed: !ready || busy ? null : save,
      icon: const Icon(Icons.check_rounded),
      label: Text(
        busy
            ? 'Saving…'
            : widget.purchaseLine
            ? 'Add to purchase'
            : 'Add item to stock',
      ),
    ),
    body: BodyList(
      children: [
        FormDraftStatus(draft: recovery),
        if (error != null) InfoBox(error!, error: true),
        if (!ready && error != null)
          OutlinedButton.icon(
            onPressed: load,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry loading item form'),
          ),
        if (!ready && error == null) const LinearProgressIndicator(),
        if (ready)
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.tonalIcon(
                  onPressed: busy ? null : () => readLabel(),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: const Text('Scan full box label · fill details'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.purchaseLine
                            ? 'Choose the item. Capture each device.'
                            : 'Model, quantity and identity — together.',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Find existing model',
                      onPressed: chooseExisting,
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (existing != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(existing!.name),
                    subtitle: const Text(
                      'Existing model · stock will be added to this model',
                    ),
                    trailing: TextButton(
                      onPressed: () => setState(() => existing = null),
                      child: const Text('Change'),
                    ),
                  ),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey('category-$category'),
                        initialValue: category.isEmpty ? null : category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category *',
                        ),
                        validator: requiredValue,
                        items: widget.w.categories
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.name,
                                child: Text(c.name),
                              ),
                            )
                            .toList(),
                        onChanged: existing != null
                            ? null
                            : (v) => setState(() {
                                category = v!;
                                individual = false;
                                itemType = '';
                                updateHsn();
                              }),
                      ),
                      if (existing == null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () async {
                              final c = await navigate<Record>(
                                context,
                                CatalogAddPage(w: widget.w, category: true),
                              );
                              if (c == null) return;
                              await widget.w.catalog(force: true);
                              if (mounted) {
                                setState(() {
                                  category = c.name;
                                  individual = false;
                                  itemType = '';
                                  updateHsn();
                                });
                              }
                            },
                            child: const Text('+ Category'),
                          ),
                        ),
                      if (existing == null) ...[
                        input(name, 'Item / model name *', required: true),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey('type-$category'),
                          initialValue: itemType,
                          decoration: const InputDecoration(
                            labelText: 'Item type · HSN assistance',
                          ),
                          isExpanded: true,
                          items:
                              [
                                    '',
                                    'Smartphone',
                                    'Feature phone',
                                    'Charger',
                                    'TWS earbuds',
                                    'Wired earphones',
                                    'Cable',
                                    'Power bank',
                                    'Memory card',
                                    'Tempered glass',
                                    'Plastic case',
                                  ]
                                  .map(
                                    (v) => DropdownMenuItem(
                                      value: v,
                                      child: Text(
                                        v.isEmpty ? 'Detect from item name' : v,
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => setState(() {
                            itemType = v!;
                            updateHsn();
                          }),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey('brand-$brand'),
                          initialValue: brand,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Brand'),
                          items:
                              [
                                    if (!widget.w.brands.any(
                                      (b) => b.name == brand,
                                    ))
                                      Record({'name': brand}),
                                    if (brand != 'Generic' &&
                                        !widget.w.brands.any(
                                          (b) => b.name == 'Generic',
                                        ))
                                      const Record({'name': 'Generic'}),
                                    ...widget.w.brands,
                                  ]
                                  .map(
                                    (b) => DropdownMenuItem(
                                      value: b.name,
                                      child: Text(b.name),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => setState(() => brand = v!),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () async {
                              final b = await navigate<Record>(
                                context,
                                CatalogAddPage(w: widget.w),
                              );
                              if (b == null) return;
                              await widget.w.catalog(force: true);
                              if (mounted) setState(() => brand = b.name);
                            },
                            child: const Text('+ Brand'),
                          ),
                        ),
                      ],
                      Pair(
                        first: input(
                          cost,
                          'Purchase cost / item (₹) *',
                          required: true,
                          money: true,
                        ),
                        second: input(
                          price,
                          'Selling price incl. GST (₹) *',
                          required: true,
                          money: true,
                        ),
                      ),
                      if (!needsImei && existing == null)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Track each item by serial'),
                          subtitle: const Text(
                            'Use for individually identifiable electronics',
                          ),
                          value: individual,
                          onChanged: (v) => setState(() => individual = v),
                        ),
                      if (!serialized) ...[
                        const SizedBox(height: 12),
                        input(
                          qty,
                          'Quantity *',
                          numeric: true,
                          validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0
                              ? null
                              : 'Enter a whole quantity greater than zero',
                        ),
                      ],
                    ],
                  ),
                ),
                if (serialized) ...[
                  const SizedBox(height: 12),
                  input(
                    qty,
                    'Devices to receive *',
                    numeric: true,
                    validator: (v) {
                      final n = int.tryParse(v ?? '') ?? 0;
                      return n >= 1 && n <= 40
                          ? null
                          : 'Use 1–40 devices per batch';
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: busy ? null : receiveBatch,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: const Text('Scan / collect devices in bulk'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Set the model and prices once. Scan each box, then review its IMEI, colour, RAM and storage. Shared specifications can be entered on Device 1.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    needsImei
                        ? 'IMEI required for every phone'
                        : 'Serial required for every device',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final d in devices)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Panel(
                        child: ExpansionTile(
                          initiallyExpanded: devices.length == 1,
                          tilePadding: EdgeInsets.zero,
                          title: Text(
                            'Device ${devices.indexOf(d) + 1} · ${d.imei.text.isNotEmpty
                                ? d.imei.text
                                : d.serial.text.isNotEmpty
                                ? d.serial.text
                                : "Capture identity"}',
                          ),
                          subtitle: Text(
                            [
                              d.ram.text,
                              d.storage.text,
                              d.color.text,
                            ].where((s) => s.isNotEmpty).join(' · '),
                          ),
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Device ${devices.indexOf(d) + 1}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Scan device identity',
                                  icon: const Icon(
                                    Icons.qr_code_scanner_rounded,
                                  ),
                                  onPressed: () async {
                                    final code = await scan(context);
                                    if (code == null || !mounted) return;
                                    if (code.startsWith('INVORA:')) {
                                      if (context.mounted) {
                                        toast(
                                          context,
                                          'That is an existing shop label. Find the existing model.',
                                        );
                                      }
                                      return;
                                    }
                                    (needsImei ? d.imei : d.serial).text = code;
                                  },
                                ),
                                if (devices.length > 1)
                                  IconButton(
                                    tooltip: 'Remove device',
                                    onPressed: () => setState(() {
                                      devices.remove(d);
                                      qty.text = devices.length.toString();
                                      retiredDevices.add(d);
                                    }),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                    ),
                                  ),
                              ],
                            ),
                            TextButton.icon(
                              onPressed: () => readLabel(d),
                              icon: const Icon(
                                Icons.document_scanner_outlined,
                                size: 18,
                              ),
                              label: const Text('Read this device label'),
                            ),
                            if (needsImei)
                              input(
                                d.imei,
                                'IMEI · 15 digits *',
                                numeric: true,
                                validator: (v) =>
                                    RegExp(r'^\d{15}$')
                                        .hasMatch(v?.trim() ?? '')
                                    ? null
                                    : 'Enter this phone’s 15-digit IMEI',
                              ),
                            if (!needsImei)
                              input(
                                d.serial,
                                'Serial number *',
                                required: true,
                              ),
                            const SizedBox(height: 12),
                            Pair(
                              first: input(d.ram, 'RAM'),
                              second: input(d.storage, 'ROM / Storage'),
                            ),
                            const SizedBox(height: 12),
                            Pair(
                              first: input(d.color, 'Colour'),
                              second: needsImei
                                  ? input(d.serial, 'Serial (optional)')
                                  : const SizedBox(),
                            ),
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: const Text('More device details'),
                              children: [
                                if (needsImei)
                                  input(
                                    d.imei2,
                                    'Second IMEI (optional)',
                                    numeric: true,
                                    validator: (v) =>
                                        (v?.trim().isEmpty ?? true) ||
                                            RegExp(r'^\d{15}$')
                                                .hasMatch(v!.trim())
                                        ? null
                                        : 'Use 15 digits for the second IMEI',
                                  ),
                                const SizedBox(height: 12),
                                input(
                                  d.sellingPrice,
                                  'This device’s selling price (optional)',
                                  money: true,
                                ),
                                const SizedBox(height: 12),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: devices.length >= 40
                        ? null
                        : () => setState(() {
                            devices.add(_PhoneFields());
                            qty.text = devices.length.toString();
                          }),
                    icon: const Icon(Icons.add_rounded),
                    label: Text('Add another device · ${devices.length} total'),
                  ),
                ],
                const SizedBox(height: 12),
                if (existing == null)
                  ExpansionTile(
                    initiallyExpanded: true,
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Billing details'),
                    subtitle: Text(
                      hsnHint == null
                          ? 'Use the HSN on your supplier bill'
                          : 'Suggested: ${hsnHint!.reason}. Check against supplier bill.',
                    ),
                    children: [
                      Pair(
                        first: input(
                          hsn,
                          'HSN *',
                          numeric: true,
                          validator: (v) =>
                              RegExp(r'^\d{4,8}$').hasMatch(v?.trim() ?? '')
                              ? null
                              : 'Enter a 4–8 digit HSN',
                        ),
                        second: DropdownButtonFormField<String>(
                          initialValue: taxId.isEmpty ? null : taxId,
                          isExpanded: true,
                          validator: requiredValue,
                          decoration: const InputDecoration(
                            labelText: 'GST rate *',
                          ),
                          items: widget.w.taxes
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t.id,
                                  child: Text(t.name),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => taxId = v!),
                        ),
                      ),
                      const SizedBox(height: 12),
                      input(modelCode, 'Model code (from box)'),
                      const SizedBox(height: 12),
                      input(
                        supplierReference,
                        'Supplier bill reference (optional)',
                      ),
                      const SizedBox(height: 12),
                      input(barcode, 'Product barcode (optional)'),
                      const SizedBox(height: 12),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  widget.purchaseLine
                      ? 'Stock is received when the supplier purchase is posted.'
                      : 'This records stock already in your shop. Use Purchases to record a supplier bill and its payable.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
