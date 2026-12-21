import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../domain/gateway.dart' show RetailFailure;
import '../presentation/design.dart';
import '../presentation/retail_components.dart';
import '../scanning/scan_input.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../presentation/item_labels.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'sales.dart';
import 'add_item.dart';
import 'business_workspace.dart';

class StockSelection {
  final Record product, stock;
  final String? unitId;
  const StockSelection(this.product, this.stock, this.unitId);
}

class InventoryPage extends StatefulWidget {
  final Workspace w;
  final bool choosing, productsOnly;
  final String? initialProductId;
  final String initialStatus;
  final bool grouped;

  /// Only the retained main Stock tab supplies its own page scaffold.
  final bool embedded;
  final String initialStockKind;
  const InventoryPage({
    super.key,
    required this.w,
    this.choosing = false,
    this.productsOnly = false,
    this.initialProductId,
    this.initialStatus = "",
    this.grouped = true,
    this.embedded = false,
    this.initialStockKind = "",
  });
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  late String mode = widget.productsOnly
      ? 'Products'
      : !widget.choosing && widget.grouped && widget.initialProductId == null
      ? 'Grouped'
      : widget.initialStockKind == 'unit'
      ? 'Devices'
      : widget.initialStockKind == 'quantity'
      ? 'Quantity'
      : 'All';
  late String status = widget.choosing ? 'InStock' : widget.initialStatus;
  String category = '', brand = '', search = '';
  int refresh = 0;
  String? focusedProduct;
  String focusedName = '';
  bool selecting = false;
  Json get filters => {
    'productVariantId': focusedProduct ?? widget.initialProductId,
    'status': mode == 'Products' ? null : status,
    'category': category,
    'brand': brand,
    'availableOnly': widget.choosing,
    'stockKind': mode == 'Devices'
        ? 'unit'
        : mode == 'Quantity'
        ? 'quantity'
        : null,
  };
  Future<void> addItem() async {
    final item = await navigate<StockSelection>(
      context,
      AddItemPage(w: widget.w),
    );
    if (!mounted) return;
    if (widget.choosing && item != null) {
      Navigator.pop(context, item);
      return;
    }
    setState(() => refresh++);
  }

  Future<void> receiveModel(Record row) async {
    if (selecting) return;
    setState(() => selecting = true);
    try {
      final product = Record(
        jsonOf(await widget.w.api.get('/products/${row.id}')),
      );
      if (!mounted) return;
      await navigate(
        context,
        AddItemPage(w: widget.w, initialProduct: product),
      );
      if (mounted) setState(() => refresh++);
    } catch (e) {
      if (mounted) toast(context, failureMessage(e));
    } finally {
      if (mounted) setState(() => selecting = false);
    }
  }

  Future<void> sellModel(Record row) async {
    final pick = await navigate<StockSelection>(
      context,
      InventoryPage(w: widget.w, choosing: true, initialProductId: row.id),
    );
    if (pick == null || !mounted) return;
    await navigate(context, CheckoutPage(w: widget.w, initial: pick));
    if (mounted) setState(() => refresh++);
  }

  Future<void> select(Record row, {Record? scannedProduct}) async {
    if (selecting) return;
    setState(() => selecting = true);
    try {
      final unit = row.text('kind') == 'unit';
      final model = !unit && scannedProduct == null && mode == 'Products';
      if (unit && !widget.choosing) {
        await navigate(context, DeviceDetail(w: widget.w, id: row.id));
        if (mounted) setState(() => refresh++);
        return;
      }
      final product = model
          ? row
          : scannedProduct ??
                Record(
                  jsonOf(
                    await widget.w.api.get(
                      '/products/${row.text('productVariantId')}',
                    ),
                  ),
                );
      if (!mounted) return;
      if (widget.choosing) {
        if (!model && row.text('status') != 'InStock') {
          toast(context, 'This item is not available to sell.');
          return;
        }
        Navigator.pop(
          context,
          StockSelection(product, row, unit ? row.id : null),
        );
      } else if (model) {
        await navigate(context, ProductEditor(w: widget.w, original: product));
      } else {
        await navigate(
          context,
          ProductStockDetail(w: widget.w, product: product, stock: row),
        );
      }
      if (mounted) setState(() => refresh++);
    } catch (e) {
      if (mounted) toast(context, failureMessage(e));
    } finally {
      if (mounted) setState(() => selecting = false);
    }
  }

  Future<void> scanItem() async {
    final input = await readItem(
      context,
      (c) => scan(c, allowBoxPayload: true),
    );
    if (input == null || !mounted) return;
    final code = input.code;
    if (code.isEmpty && input.label != null) {
      final added = await navigate<StockSelection>(
        context,
        AddItemPage(w: widget.w, initialLabel: input.label),
      );
      if (!mounted) return;
      if (widget.choosing && added != null) {
        Navigator.pop(context, added);
      } else {
        setState(() => refresh++);
      }
      return;
    }
    try {
      final result = Record(
        jsonOf(
          await widget.w.api.get(
            '/inventory/scan',
            query: widget.w.query({'value': code}),
          ),
        ),
      );
      if (!mounted) return;
      final scannedProduct = result.child('product');
      if (result.text('kind') == 'unit') {
        await select(
          Record({...result.child('unit').json, 'kind': 'unit'}),
          scannedProduct: scannedProduct.id.isEmpty ? null : scannedProduct,
        );
        return;
      }
      final p = scannedProduct.id.isNotEmpty
          ? scannedProduct
          : Record(
              jsonOf(
                await widget.w.api.get(
                  '/products/${result.text('productVariantId')}',
                ),
              ),
            );
      if (!mounted) return;
      if (p.flag('serialized')) {
        toast(context, 'Scan the individual device IMEI or serial label.');
        return;
      }
      final raw = await widget.w.api.get(
        '/inventory/stock',
        query: widget.w.query({
          'productVariantId': p.id,
          'availableOnly': true,
        }),
      );
      final row = recordsOf(jsonOf(raw)['items'])
          .where((r) => r.text('productVariantId') == p.id)
          .firstOrNull;
      if (!mounted) return;
      if (row == null) {
        toast(context, 'No available quantity for this item. Add stock first.');
        return;
      }
      await select(row, scannedProduct: p);
    } catch (e) {
      if (!mounted) return;
      if (e is RetailFailure &&
          e.status == 404 &&
          !code.startsWith('INVORA:') &&
          widget.w.can('inventory.adjust') &&
          await confirm(
            context,
            'Item not found',
            'Add this item to your shop? The scanned identity will be filled; enter the model and prices.',
            'Add item',
          )) {
        if (!mounted) return;
        final added = await navigate<StockSelection>(
          context,
          AddItemPage(
            w: widget.w,
            initialCode: code,
            initialLabel: input.label,
          ),
        );
        if (!mounted) return;
        if (widget.choosing && added != null) {
          Navigator.pop(context, added);
        } else {
          setState(() => refresh++);
        }
      } else if (mounted) {
        toast(context, failureMessage(e));
      }
    }
  }

  Future<void> filterStock() async {
    try {
      await widget.w.catalog();
    } catch (e) {
      if (mounted) toast(context, failureMessage(e));
      return;
    }
    if (!mounted) return;
    var c = category, b = brand, t = status, m = mode;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filter inventory',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                if (!widget.productsOnly) ...[
                  DropdownButtonFormField<String>(
                    initialValue: m,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Show'),
                    items:
                        [
                              ('All', 'All items'),
                              ('Devices', 'Individual devices'),
                              ('Quantity', 'Quantity stock'),
                              if (!widget.choosing)
                                ('Grouped', 'Grouped by model'),
                              if (!widget.choosing)
                                ('Products', 'Product models'),
                            ]
                            .map(
                              (v) => DropdownMenuItem(
                                value: v.$1,
                                child: Text(v.$2),
                              ),
                            )
                            .toList(),
                    onChanged: (v) => update(() => m = v!),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!widget.choosing && m != 'Products') ...[
                  DropdownButtonFormField<String>(
                    initialValue: t,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items:
                        [
                              '',
                              'InStock',
                              'Sold',
                              'OutOfStock',
                              'Damaged',
                              'InRepair',
                              'InTransit',
                            ]
                            .map(
                              (v) => DropdownMenuItem(
                                value: v,
                                child: Text(
                                  v.isEmpty ? 'All statuses' : statusLabel(v),
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: (v) => update(() => t = v!),
                  ),
                  const SizedBox(height: 12),
                ],
                DropdownButtonFormField<String>(
                  initialValue: c,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('All categories'),
                    ),
                    for (final x in widget.w.categories)
                      DropdownMenuItem(value: x.name, child: Text(x.name)),
                  ],
                  onChanged: (v) => update(() => c = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: b,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Brand'),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('All brands'),
                    ),
                    for (final x in widget.w.brands)
                      DropdownMenuItem(value: x.name, child: Text(x.name)),
                  ],
                  onChanged: (v) => update(() => b = v!),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      category = c;
                      refresh++;
                      brand = b;
                      status = t;
                      mode = m;
                      search = '';
                    });
                    Navigator.pop(ctx);
                  },
                  child: const Text('Apply filters'),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      category = '';
                      refresh++;
                      brand = '';
                      status = widget.choosing ? 'InStock' : '';
                      mode = widget.productsOnly ? 'Products' : 'All';
                      search = '';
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    final body = PagedRecords(
      key: ValueKey(w.branchId),
      refreshToken: refresh,
      searchValue: search,
      workspace: w,
      path: mode == 'Products'
          ? '/products'
          : mode == 'Grouped'
          ? '/inventory/groups'
          : '/inventory/stock',
      filters: filters,
      desktopColumns: mode == 'Grouped'
          ? null
          : const [
              'Item',
              'IMEI / serial / SKU',
              'Stock / tracking',
              'Purchase',
              'Selling price',
            ],
      desktopCells: (r) => [
        r.text('description', r.name),
        r.strings('identifiers').isEmpty
            ? r.text('sku')
            : r.strings('identifiers').join(' / '),
        mode == 'Products'
            ? (r.flag('serialized')
                  ? 'Individually tracked'
                  : 'Quantity tracked')
            : r.text('kind') == 'quantity'
            ? '${r.integer('quantity')} in stock'
            : statusLabel(r.text('status')),
        (r.optionalMoney('purchaseValue') ?? r.optionalMoney('cost')) == null
            ? '—'
            : inr(
                (r.optionalMoney('purchaseValue') ?? r.optionalMoney('cost'))!,
              ),
        r.optionalMoney('sellingPrice') == null
            ? '—'
            : inr(r.money('sellingPrice')),
      ],
      onDesktopOpen: (c, r, reload) => select(r),
      onSearchChanged: (v) => search = v,
      searchLabel: 'Name, IMEI, serial or barcode',
      header: [
        if (focusedProduct != null) ...[
          Text(focusedName, style: Theme.of(context).textTheme.titleLarge),
          TextButton.icon(
            onPressed: () => setState(() {
              focusedProduct = null;
              mode = 'Grouped';
              refresh++;
            }),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('All stock models'),
          ),
        ],
        Row(
          children: [
            if (!widget.productsOnly && w.can('inventory.adjust'))
              Expanded(
                child: FilledButton.icon(
                  onPressed: addItem,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add item'),
                ),
              ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Scan item',
              onPressed: scanItem,
              icon: const Icon(Icons.qr_code_scanner_rounded),
            ),
            IconButton(
              tooltip: 'Filters',
              onPressed: filterStock,
              icon: const Icon(Icons.tune_rounded),
            ),
            if (w.can('reports.export') && !widget.choosing)
              PopupMenuButton<String>(
                tooltip: 'Stock reports',
                onSelected: (v) => document(
                  context,
                  w,
                  v == 'csv' ? '/inventory/export' : '/inventory/export/pdf',
                  'Stock register',
                  query: {...filters, 'search': search},
                  csv: v == 'csv',
                ),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'pdf', child: Text('A4 stock PDF')),
                  PopupMenuItem(value: 'csv', child: Text('Stock CSV')),
                ],
              ),
          ],
        ),
        if (!widget.productsOnly && !widget.choosing)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final option in [
                  ('', 'All stock'),
                  ('InStock', 'In stock'),
                  ('Sold', 'Sold'),
                ])
                  ChoiceChip(
                    label: Text(option.$2),
                    selected: status == option.$1,
                    onSelected: (_) => setState(() {
                      status = option.$1;
                      refresh++;
                    }),
                  ),
              ],
            ),
          ),
        if (category.isNotEmpty ||
            brand.isNotEmpty ||
            status.isNotEmpty ||
            mode != 'All')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (category.isNotEmpty) Tag(category),
                if (brand.isNotEmpty) Tag(brand),
                if (status.isNotEmpty) Tag(statusLabel(status)),
                if (mode != 'All') Tag(mode == 'Products' ? 'Models' : mode),
              ],
            ),
          ),
        if (selecting) const LinearProgressIndicator(),
        const SizedBox(height: 8),
      ],
      row: (ctx, r, reload) => mode == 'Grouped'
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Pro.tint(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          r.flag('serialized')
                              ? Icons.smartphone_rounded
                              : Icons.inventory_2_outlined,
                          color: Pro.active(context),
                        ),
                      ),
                      title: Text(
                        r.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Pro.text(context),
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              r.text('brand'),
                              r.text('sku'),
                            ].where((v) => v.isNotEmpty).join(' · '),
                            style: TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Tag(
                                "${r.integer('availableQuantity')} available",
                                color: r.integer('availableQuantity') > 0
                                    ? Pro.positive(context)
                                    : Pro.negative(context),
                              ),
                              Tag(
                                "${r.integer('soldQuantity')} sold",
                                color: Pro.secondary(context),
                              ),
                            ],
                          ),
                        ],
                      ),
                      children: [
                        ResourceView(
                          load: () => w.api.get(
                            '/inventory/stock',
                            query: w.query({
                              ...filters,
                              'productVariantId': r.id,
                            }),
                          ),
                          builder: (c, raw, retry) => Column(
                            children: [
                              for (final item in PageResult.from(
                                raw,
                              ).items.take(3))
                                InventoryTile(
                                  row: item,
                                  quantity: item.text('kind') == 'quantity',
                                  onTap: () => select(item),
                                ),
                              OutlinedButton.icon(
                                onPressed: () => setState(() {
                                  focusedProduct = r.id;
                                  focusedName = r.name;
                                  mode = 'All';
                                  refresh++;
                                }),
                                icon: const Icon(Icons.list_alt_outlined),
                                label: Text(
                                  'Show all ${r.integer('totalQuantity')} items here',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (w.can('sales.create') || w.can('inventory.adjust')) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if (w.can('sales.create'))
                            FilledButton.icon(
                              onPressed:
                                  selecting ||
                                      r.integer('availableQuantity') == 0
                                  ? null
                                  : () => sellModel(r),
                              icon: const Icon(
                                Icons.point_of_sale_outlined,
                                size: 18,
                              ),
                              label: const Text('Sell'),
                            ),
                          if (w.can('inventory.adjust'))
                            OutlinedButton.icon(
                              onPressed: selecting
                                  ? null
                                  : () => receiveModel(r),
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 18,
                              ),
                              label: const Text('Add stock'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            )
          : InventoryTile(
              row: r,
              quantity: r.text('kind') == 'quantity',
              product: mode == 'Products',
              onTap: selecting ? null : () => select(r),
            ),
    );
    return !widget.embedded
        ? Screen(
            title: widget.productsOnly
                ? 'Find a model'
                : widget.choosing
                ? 'Choose stock'
                : 'Stock',
            body: body,
          )
        : body;
  }
}

class InventoryTile extends StatelessWidget {
  final Record row;
  final bool quantity, product;
  final VoidCallback? onTap;
  const InventoryTile({
    super.key,
    required this.row,
    required this.onTap,
    this.quantity = false,
    this.product = false,
  });
  @override
  Widget build(BuildContext context) {
    final value =
        row.optionalMoney('purchaseValue') ?? row.optionalMoney('cost');
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: Pro.surface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Pro.border(context)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Pro.tint(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        quantity
                            ? Icons.cable_rounded
                            : product
                            ? Icons.widgets_outlined
                            : Icons.smartphone_rounded,
                        color: Pro.blue,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.text('description', row.name),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: Pro.text(context),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            row.strings('identifiers').isEmpty
                                ? row.text('sku')
                                : row.strings('identifiers').join(' · '),
                            style: TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: Pro.secondary(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tag(
                      product
                          ? row.flag('serialized')
                                ? 'Individually tracked'
                                : 'Quantity tracked'
                          : quantity
                          ? '${row.integer('quantity')} in stock'
                          : statusLabel(row.text('status')),
                    ),
                    if (value != null)
                      Text(
                        'Purchase ${inr(value)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Pro.text(context),
                        ),
                      ),
                    if (product)
                      Text(
                        inr(row.money('sellingPrice')),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Pro.text(context),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String statusLabel(String value) =>
    const {
      '1': 'In stock',
      '2': 'Sold',
      '3': 'Damaged',
      '4': 'In repair',
      '5': 'In transit',
      '6': 'Written off',
      'InStock': 'In stock',
      'InRepair': 'In repair',
      'InTransit': 'In transit',
      'WrittenOff': 'Written off',
      'OutOfStock': 'Out of stock',
    }[value] ??
    value;

class DeviceDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const DeviceDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Device details',
    body: ResourceView(
      load: () => w.api.get('/inventory/$id/details', query: w.query()),
      builder: (ctx, raw, reload) {
        final data = Record(jsonOf(raw)),
            unit = data.child('unit'),
            state = data.child('current');
        return BodyList(
          children: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tag(statusLabel(unit.text('status'))),
                  const SizedBox(height: 14),
                  Text(
                    unit.text('description'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  for (final code in unit.strings('identifiers'))
                    Text(code, style: TextStyle(fontSize: 13)),
                  const Divider(),
                  KeyValue(
                    'RAM / storage',
                    '${state.text('ram')} / ${state.text('storage')}',
                  ),
                  KeyValue('Brand', state.text('brand')),
                  KeyValue(
                    'Category / type',
                    [
                      state.text('category'),
                      state.text('itemType'),
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
                  KeyValue(
                    'HSN / GST',
                    '${state.text('hsn')} · ${state.text('rate')}%',
                  ),
                  KeyValue('Colour', state.text('color')),
                  if (unit.text('printedDescription').isNotEmpty)
                    KeyValue(
                      'Printed description',
                      unit.text('printedDescription'),
                    ),
                  KeyValue('Condition', state.text('condition')),
                  if (state.json['batteryHealth'] != null)
                    KeyValue(
                      'Battery health',
                      '${state.integer('batteryHealth')}%',
                    ),
                  if (state.text('notes').isNotEmpty)
                    KeyValue('Inspection', state.text('notes')),
                  if (unit.optionalMoney('purchaseValue') != null)
                    KeyValue(
                      'Purchase value',
                      inr(unit.money('purchaseValue')),
                      strong: true,
                    ),
                  KeyValue('Selling price', inr(unit.money('sellingPrice'))),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (unit.text('status') == 'InStock' && w.can('sales.create'))
                  FilledButton.icon(
                    onPressed: () async {
                      final p = Record(
                        jsonOf(
                          await w.api.get(
                            '/products/${unit.text('productVariantId')}',
                          ),
                        ),
                      );
                      if (ctx.mounted) {
                        await navigate(
                          ctx,
                          CheckoutPage(
                            w: w,
                            initial: StockSelection(p, unit, unit.id),
                          ),
                        );
                      }
                      reload();
                    },
                    icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                    label: const Text('Sell device'),
                  ),
                if (w.can('inventory.create') &&
                    data.child('model').id.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await navigate(
                        ctx,
                        ProductEditor(w: w, original: data.child('model')),
                      );
                      reload();
                    },
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Edit model / brand / type'),
                  ),
                if (data.flag('canEdit'))
                  OutlinedButton.icon(
                    onPressed: () async {
                      await navigate(
                        ctx,
                        DeviceCorrectionPage(w: w, id: id, details: data),
                      );
                      reload();
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Correct details'),
                  ),
                if (w.can('reports.export'))
                  OutlinedButton.icon(
                    onPressed: () => printItemLabels(ctx, w, unit, unit: true),
                    icon: const Icon(Icons.qr_code_rounded, size: 18),
                    label: const Text('Print label'),
                  ),
              ],
            ),
            MenuTile(
              title: 'Complete device history',
              subtitle:
                  'Receipt, purchase, sales, returns, transfers and repairs',
              icon: Icons.history_rounded,
              onTap: () => navigate(
                ctx,
                RecordHistoryPage(
                  w: w,
                  path: '/inventory/$id/history',
                  title: 'Device history',
                ),
              ),
            ),
            const Section('Correction history'),
            if (data.records('history').isEmpty)
              const Text('No corrections recorded.'),
            for (final h in data.records('history'))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.text('reason'),
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${h.text('actor')} · ${displayDate(h.text('createdAtUtc'))}',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class DeviceCorrectionPage extends StatefulWidget {
  final Workspace w;
  final String id;
  final Record details;
  const DeviceCorrectionPage({
    super.key,
    required this.w,
    required this.id,
    required this.details,
  });
  @override
  State<DeviceCorrectionPage> createState() => _DeviceCorrectionPageState();
}

class _DeviceCorrectionPageState extends State<DeviceCorrectionPage> {
  final form = GlobalKey<FormState>(), keyId = newCommandId();
  final fields = <String, TextEditingController>{};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final k in [
      'ram',
      'storage',
      'color',
      'condition',
      'batteryHealth',
      'sellingPrice',
      'notes',
      'reason',
    ]) {
      fields[k] = TextEditingController(
        text: k == 'reason' ? '' : widget.details.child('current').text(k),
      );
    }
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final response = Record(
        jsonOf(
          await widget.w.command('/inventory/${widget.id}/corrections', {
            'branchId': widget.w.branchId,
            'revision': widget.details.text('revision'),
            ...{
              for (final f in fields.entries)
                if (f.key != 'batteryHealth') f.key: f.value.text.trim(),
            },
            'batteryHealth': int.tryParse(fields['batteryHealth']!.text),
          }, key: keyId),
        ),
      );
      if (response.flag('pendingApproval') && mounted) {
        toast(
          context,
          'Sent to Owner review; the stock details are not changed yet.',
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
    title: 'Correct device details',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Saving…' : 'Save audited correction'),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'Only available devices can be corrected. Sold-device financial history and invoice snapshots stay unchanged.',
        ),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                for (final pair in [
                  ('ram', 'RAM'),
                  ('storage', 'Storage'),
                  ('color', 'Colour'),
                  ('condition', 'Condition'),
                  ('batteryHealth', 'Battery health % (optional)'),
                  ('sellingPrice', 'This device’s selling price (₹)'),
                  ('notes', 'Inspection notes'),
                  ('reason', 'Reason for correction *'),
                ]) ...[
                  TextFormField(
                    controller: fields[pair.$1],
                    keyboardType: pair.$1 == 'batteryHealth'
                        ? TextInputType.number
                        : TextInputType.text,
                    validator: (v) {
                      if (pair.$1 == 'reason') return requiredValue(v);
                      if (pair.$1 == 'sellingPrice') return moneyError(v);
                      if (pair.$1 == 'batteryHealth' &&
                          v!.isNotEmpty &&
                          (int.tryParse(v) == null ||
                              int.parse(v) < 0 ||
                              int.parse(v) > 100)) {
                        return 'Enter 0–100';
                      }
                      return null;
                    },
                    decoration: InputDecoration(labelText: pair.$2),
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class ProductStockDetail extends StatelessWidget {
  final Workspace w;
  final Record product, stock;
  const ProductStockDetail({
    super.key,
    required this.w,
    required this.product,
    required this.stock,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Item details',
    body: ResourceView(
      load: () async {
        final [model, inventory] = await Future.wait([
          w.api.get('/products/${product.id}'),
          w.api.get(
            '/inventory/stock',
            query: w.query({
              'productVariantId': product.id,
              'stockKind': 'quantity',
            }),
          ),
        ]);
        final rows = PageResult.from(inventory);
        return {
          'model': model,
          'stock': rows.items.firstOrNull?.json ?? stock.json,
        };
      },
      builder: (context, raw, reload) {
        final data = Record(jsonOf(raw)),
            model = data.child('model'),
            current = data.child('stock');
        return BodyList(
          children: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KeyValue(
                    'Available quantity',
                    '${current.integer('quantity')}',
                  ),
                  KeyValue('Category', model.text('category')),
                  KeyValue('Brand', model.text('brand')),
                  if (model.text('printedDescription').isNotEmpty)
                    KeyValue(
                      'Printed description',
                      model.text('printedDescription'),
                    ),
                  KeyValue('HSN', model.text('hsn')),
                  KeyValue('GST rate', '${model.text('rate')}%'),
                  KeyValue('Selling price', inr(model.money('sellingPrice'))),
                  if (current.optionalMoney('purchaseValue') != null)
                    KeyValue(
                      'Purchase value held',
                      inr(current.money('purchaseValue')),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (w.can('inventory.create'))
              OutlinedButton.icon(
                onPressed: () async {
                  await navigate(context, ProductEditor(w: w, original: model));
                  reload();
                },
                icon: const Icon(Icons.edit_note),
                label: const Text('Edit model / brand / type'),
              ),
            if (w.can('sales.create') && current.integer('quantity') > 0)
              FilledButton.icon(
                onPressed: () => navigate(
                  context,
                  CheckoutPage(
                    w: w,
                    initial: StockSelection(model, current, null),
                  ),
                ),
                icon: const Icon(Icons.shopping_bag_outlined),
                label: const Text('Sell item'),
              ),
            const SizedBox(height: 12),
            if (w.can('reports.export'))
              OutlinedButton.icon(
                onPressed: () =>
                    printItemLabels(context, w, model, unit: false),
                icon: const Icon(Icons.qr_code_rounded),
                label: const Text('Print product label'),
              ),
          ],
        );
      },
    ),
  );
}

class ProductEditor extends StatefulWidget {
  final Workspace w;
  final Record? original;
  final bool draftOnly;
  const ProductEditor({
    super.key,
    required this.w,
    this.original,
    this.draftOnly = false,
  });
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final fields = <String, TextEditingController>{};
  String category = '', brand = '', taxId = '';
  bool busy = false, serialized = true, ready = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final key in [
      'name',
      'hsn',
      'sellingPrice',
      'mrp',
      'warrantyMonths',
      'barcode',
      'itemType',
      'modelCode',
      'sku',
      'ram',
      'storage',
      'color',
      'notes',
    ]) {
      fields[key] = TextEditingController(
        text:
            widget.original?.text(key) ?? (key == 'warrantyMonths' ? '12' : ''),
      );
    }
    load();
  }

  Future<void> load() async {
    try {
      await widget.w.catalog();
      if (!mounted || !context.mounted) return;
      setState(() {
        category =
            widget.original?.text('category') ??
            widget.w.categories.firstOrNull?.name ??
            '';
        brand =
            widget.original?.text('brand') ??
            widget.w.brands.firstOrNull?.name ??
            '';
        taxId =
            widget.original?.text('taxRateId') ??
            widget.w.taxes
                .where((t) => t.money('rate') == Money.parse('18'))
                .firstOrNull
                ?.id ??
            widget.w.taxes.firstOrNull?.id ??
            '';
        serialized =
            widget.original?.flag('serialized') ??
            (widget.w.categories
                    .where((c) => c.name == category)
                    .firstOrNull
                    ?.flag('requiresImei') ??
                false);
        ready = true;
        if (fields['hsn']!.text.isEmpty && serialized) {
          fields['hsn']!.text = '85171300';
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    }
  }

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() ||
        category.isEmpty ||
        brand.isEmpty ||
        taxId.isEmpty) {
      setState(() => error = 'Choose category, brand and GST rate.');
      return;
    }
    final data = <String, dynamic>{
      for (final f in fields.entries)
        if (!['warrantyMonths'].contains(f.key)) f.key: f.value.text.trim(),
      'category': category,
      'brand': brand,
      'taxRateId': taxId,
      'serialized': serialized,
      'sku': fields['sku']!.text.trim().isEmpty
          ? widget.original?.text('sku') ?? 'SKU-${newCommandId()}'
          : fields['sku']!.text.trim(),
      if (widget.original != null)
        'expectedRevision': widget.original!.integer('revision'),
      'changeReason': 'Reviewed model details in inventory',
      'branchId': widget.w.branchId,
      'warrantyMonths': int.tryParse(fields['warrantyMonths']!.text) ?? 0,
      'sellingPrice': fieldMoney(fields['sellingPrice']!).decimal,
      'mrp': fieldMoney(fields['mrp']!).decimal,
    };
    if (widget.draftOnly) {
      Navigator.pop(context, Record(data));
      return;
    }
    setState(() => busy = true);
    try {
      final id = await widget.w.command(
        widget.original == null
            ? '/products'
            : '/products/${widget.original!.id}',
        data,
        key: keyId,
        method: widget.original == null ? 'POST' : 'PUT',
      );
      if (id is Map && jsonOf(id)['pendingApproval'] == true && mounted) {
        toast(
          context,
          'Sent to Owner review. Current price and GST remain active.',
        );
        Navigator.pop(context, widget.original);
        return;
      }
      if (mounted) {
        Navigator.pop(
          context,
          Record({...data, 'id': id is Map ? jsonOf(id)['id'] : id}),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.original == null ? 'New product model' : 'Edit product model',
    bottom: FilledButton(
      onPressed: busy || !ready ? null : save,
      child: Text(
        busy
            ? 'Saving…'
            : widget.draftOnly
            ? 'Use this product'
            : 'Save model',
      ),
    ),
    body: !ready && error == null
        ? const Center(child: CircularProgressIndicator())
        : BodyList(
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
                        decoration: const InputDecoration(
                          labelText: 'Display / model name *',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        key: ValueKey('category-$category'),
                        initialValue: category.isEmpty ? null : category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category *',
                        ),
                        items: widget.w.categories
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.name,
                                child: Text(c.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() {
                          category = v!;
                          serialized =
                              serialized ||
                              widget.w.categories
                                  .firstWhere((c) => c.name == v)
                                  .flag('requiresImei') ||
                              widget.w.categories
                                      .firstWhere((c) => c.name == v)
                                      .text('group') ==
                                  'Mobile';
                        }),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () async {
                            final r = await navigate<Record>(
                              context,
                              CatalogAddPage(w: widget.w, category: true),
                            );
                            if (r != null) {
                              await widget.w.catalog(force: true);
                              if (mounted) {
                                setState(() {
                                  category = r.name;
                                  serialized = r.flag('requiresImei');
                                });
                              }
                            }
                          },
                          child: const Text('+ New category'),
                        ),
                      ),
                      DropdownButtonFormField<String>(
                        key: ValueKey('brand-$brand'),
                        initialValue: brand.isEmpty ? null : brand,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Brand *'),
                        items: widget.w.brands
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
                            final r = await navigate<Record>(
                              context,
                              CatalogAddPage(w: widget.w),
                            );
                            if (r != null) {
                              await widget.w.catalog(force: true);
                              if (mounted) setState(() => brand = r.name);
                            }
                          },
                          child: const Text('+ New brand'),
                        ),
                      ),
                      TextFormField(
                        controller: fields['itemType'],
                        decoration: const InputDecoration(
                          labelText: 'Item type · smartphone, charger, etc.',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: fields['modelCode'],
                        decoration: const InputDecoration(
                          labelText: 'Manufacturer model code',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: fields['hsn'],
                        validator: requiredValue,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'HSN / SAC *',
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: taxId.isEmpty ? null : taxId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'GST rate *',
                        ),
                        items: widget.w.taxes
                            .map(
                              (t) => DropdownMenuItem(
                                value: t.id,
                                child: Text(
                                  '${t.name} · ${t.text('rate')}%',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => taxId = v!),
                      ),
                      const SizedBox(height: 16),
                      Pair(
                        first: TextFormField(
                          controller: fields['sellingPrice'],
                          keyboardType: decimalKeyboard,
                          validator: moneyError,
                          decoration: const InputDecoration(
                            labelText: 'Selling price',
                            prefixText: '₹ ',
                          ),
                        ),
                        second: TextFormField(
                          controller: fields['mrp'],
                          keyboardType: decimalKeyboard,
                          validator: moneyError,
                          decoration: const InputDecoration(
                            labelText: 'MRP',
                            prefixText: '₹ ',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: fields['barcode'],
                        decoration: const InputDecoration(
                          labelText: 'Barcode (optional)',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: fields['warrantyMonths'],
                        keyboardType: TextInputType.number,
                        validator: (v) =>
                            int.tryParse(v ?? '') == null ||
                                int.parse(v!) < 0 ||
                                int.parse(v) > 120
                            ? 'Enter 0–120 months'
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Manufacturer warranty months',
                        ),
                      ),
                      ExpansionTile(
                        title: const Text(
                          'SKU, default specifications & notes',
                        ),
                        children: [
                          TextFormField(
                            controller: fields['sku'],
                            decoration: const InputDecoration(labelText: 'SKU'),
                          ),
                          Pair(
                            first: TextFormField(
                              controller: fields['ram'],
                              decoration: const InputDecoration(
                                labelText: 'Default RAM',
                              ),
                            ),
                            second: TextFormField(
                              controller: fields['storage'],
                              decoration: const InputDecoration(
                                labelText: 'Default ROM / storage',
                              ),
                            ),
                          ),
                          TextFormField(
                            controller: fields['color'],
                            decoration: const InputDecoration(
                              labelText: 'Default colour',
                            ),
                          ),
                          TextFormField(
                            controller: fields['notes'],
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Product notes',
                            ),
                          ),
                        ],
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Track each physical item'),
                        subtitle: const Text(
                          'Required for mobiles. Optional for other categories.',
                        ),
                        value: serialized,
                        onChanged:
                            widget.w.categories
                                    .where((c) => c.name == category)
                                    .firstOrNull
                                    ?.flag('requiresImei') ==
                                true
                            ? null
                            : (v) => setState(() => serialized = v),
                      ),
                      const Text(
                        'Colour, RAM, storage and IMEI are captured for each device when receiving stock.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
  );
}

class CatalogAddPage extends StatefulWidget {
  final Workspace w;
  final bool category, tax;
  const CatalogAddPage({
    super.key,
    required this.w,
    this.category = false,
    this.tax = false,
  });
  @override
  State<CatalogAddPage> createState() => _CatalogAddPageState();
}

class _CatalogAddPageState extends State<CatalogAddPage> {
  final form = GlobalKey<FormState>(), keyId = newCommandId();
  final name = TextEditingController(),
      rate = TextEditingController(text: '18'),
      cess = TextEditingController(text: '0');
  String group = 'Accessories';
  String? error;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    rate.dispose();
    cess.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final data = {
        'name': name.text.trim(),
        if (widget.category) ...{
          'group': group,
          'requiresImei': group == 'Mobile',
        },
        if (widget.tax) ...{
          'rate': fieldMoney(rate).decimal,
          'cessRate': fieldMoney(cess).decimal,
        },
      };
      final value = await widget.w.command(
        widget.tax
            ? '/tax-rates'
            : widget.category
            ? '/categories'
            : '/brands',
        data,
        key: keyId,
      );
      if (mounted) {
        Navigator.pop(
          context,
          Record({...data, ...jsonOf(value), if (value is String) 'id': value}),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.tax
        ? 'Add tax rate'
        : widget.category
        ? 'New category'
        : 'New brand',
    bottom: FilledButton(
      onPressed: busy ? null : save,
      child: Text(busy ? 'Saving…' : 'Save'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: name,
                  validator: requiredValue,
                  decoration: const InputDecoration(labelText: 'Name *'),
                ),
                if (widget.category) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: group,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Stock group'),
                    items: ['Mobile', 'Electronics', 'Accessories']
                        .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                        .toList(),
                    onChanged: (v) => setState(() => group = v!),
                  ),
                ],
                if (widget.tax) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: rate,
                    keyboardType: decimalKeyboard,
                    validator: moneyError,
                    decoration: const InputDecoration(labelText: 'GST rate %'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: cess,
                    keyboardType: decimalKeyboard,
                    validator: moneyError,
                    decoration: const InputDecoration(labelText: 'Cess %'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

Future<String?> scan(BuildContext context, {bool allowBoxPayload = false}) =>
    navigate<String>(context, ScanPage(allowBoxPayload: allowBoxPayload));

class ScanPage extends StatefulWidget {
  final bool allowBoxPayload;
  const ScanPage({super.key, this.allowBoxPayload = false});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final controller = MobileScannerController();
  final manual = TextEditingController();
  bool found = false;
  void accept(String value) {
    final code = value.trim();
    final limit = widget.allowBoxPayload ? 10000 : 250;
    if (!found && code.isNotEmpty && code.length <= limit) {
      found = true;
      Navigator.pop(context, code);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Scan item label / IMEI',
    actions: [
      IconButton(
        tooltip: 'Flashlight',
        icon: const Icon(Icons.flash_on_outlined),
        onPressed: controller.toggleTorch,
      ),
    ],
    body: Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(18),
          child: Text(
            'Align the IMEI, serial barcode or Invora QR label with the camera.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: TextField(
            controller: manual,
            onSubmitted: accept,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              labelText: 'Or type / paste IMEI, serial or shop code',
              suffixIcon: IconButton(
                tooltip: 'Use entered code',
                onPressed: () => accept(manual.text),
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: controller,
                onDetect: (capture) {
                  final codes = capture.barcodes
                      .map((b) => b.rawValue)
                      .whereType<String>()
                      .where((s) => s.trim().isNotEmpty)
                      .toList();
                  final code =
                      codes.where((s) => s.startsWith('INVORA:')).firstOrNull ??
                      (widget.allowBoxPayload
                          ? codes
                                .where((s) => s.trimLeft().startsWith('{'))
                                .firstOrNull
                          : null) ??
                      codes
                          .where((s) => RegExp(r'^\d{15}$').hasMatch(s))
                          .firstOrNull ??
                      codes
                          .where(
                            (s) => !RegExp(
                              r'^https?://',
                              caseSensitive: false,
                            ).hasMatch(s),
                          )
                          .firstOrNull;
                  if (code != null) accept(code);
                },
                errorBuilder: (ctx, error) => const Empty(
                  title: 'Camera unavailable',
                  message: 'Allow camera permission in Android settings, or go back and enter the code manually.',
                  icon: Icons.no_photography_outlined,
                ),
              ),
              const ScannerFrame(),
            ],
          ),
        ),
      ],
    ),
  );
}
