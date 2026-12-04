import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import 'design.dart';
import 'documents.dart';

/// Unknown/custom categories stay conservative until their group is configured.
bool accessoryPriceDefault(Record item, List<Record> categories) {
  final category = item.text('category');
  final group = categories
      .where((c) => c.name == category)
      .firstOrNull
      ?.text('group');
  return (group ?? category).toLowerCase() == 'accessories';
}

Future<void> printItemLabels(
  BuildContext context,
  Workspace w,
  Record item, {
  required bool unit,
}) async {
  try {
    await w.catalog();
    if (!context.mounted) return;
    final options = await showDialog<Json>(
      context: context,
      builder: (_) => ItemLabelOptions(
        item: item,
        shopName: w.business.text(
          'tradeName',
          w.business.text('legalName', 'Invora'),
        ),
        showPriceInitially: accessoryPriceDefault(item, w.categories),
      ),
    );
    if (options == null || !context.mounted) return;
    await document(
      context,
      w,
      '/inventory/labels/pdf',
      'Item labels',
      query: {'kind': unit ? 'unit' : 'product', 'ids': item.id, ...options},
    );
  } catch (e) {
    if (context.mounted) toast(context, failureMessage(e));
  }
}

class ItemLabelOptions extends StatefulWidget {
  final Record item;
  final String shopName;
  final bool showPriceInitially;
  const ItemLabelOptions({
    super.key,
    required this.item,
    required this.shopName,
    required this.showPriceInitially,
  });
  @override
  State<ItemLabelOptions> createState() => _ItemLabelOptionsState();
}

class _ItemLabelOptionsState extends State<ItemLabelOptions> {
  final form = GlobalKey<FormState>();
  final copies = TextEditingController(text: '1');
  String size = '50x30';
  late bool showPrice = widget.showPriceInitially;
  @override
  void dispose() {
    copies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Print item labels'),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.shopName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(widget.item.name),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: size,
                decoration: const InputDecoration(labelText: 'Label paper'),
                items: const [
                  DropdownMenuItem(
                    value: '50x30',
                    child: Text('50 × 30 mm · recommended'),
                  ),
                  DropdownMenuItem(value: '40x20', child: Text('40 × 20 mm')),
                  DropdownMenuItem(value: '30x20', child: Text('30 × 20 mm')),
                ],
                isExpanded: true,
                onChanged: (v) => setState(() => size = v!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: copies,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Copies',
                  helperText: '1–50 identical stickers for this item',
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  return n == null || n < 1 || n > 50
                      ? 'Enter a whole number from 1 to 50.'
                      : null;
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show price on label'),
                subtitle: const Text('Print the current selling price'),
                value: showPrice,
                onChanged: (v) => setState(() => showPrice = v),
              ),
              if (showPrice) ...[
                Text(
                  inr(widget.item.money('sellingPrice')),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Replace price stickers when the selling price changes. The QR always looks up the current item.',
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Shop name and QR are included. Preview before printing at actual size / 100%.',
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton.icon(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(context, {
            'size': size,
            'copies': int.parse(copies.text.trim()),
            'showPrice': showPrice.toString(),
          });
        },
        icon: const Icon(Icons.preview_outlined),
        label: const Text('Preview labels'),
      ),
    ],
  );
}
