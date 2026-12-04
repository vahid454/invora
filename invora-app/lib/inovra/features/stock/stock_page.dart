import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../data/report_service.dart';
import '../../presentation/components.dart';
import '../../presentation/export_actions.dart';
import '../sales/sale_form.dart';

class StockPage extends StatefulWidget {
  final ShopController controller;
  const StockPage({super.key, required this.controller});
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  String query = '', status = 'In stock', category = 'All categories';
  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final items = c.data.stock
        .where(
          (s) =>
              s.matches(query) &&
              (category == 'All categories' || s.category == category) &&
              (status == 'All' || (status == 'Sold' ? s.sold : !s.sold)),
        )
        .toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: CustomScrollView(
          key: const PageStorageKey('stock-scroll'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeading(
                      eyebrow: 'Know every item',
                      title: 'Your inventory',
                      subtitle:
                          '${items.length} items shown · mobiles, electronics & accessories',
                      action: c.identity?.isOwner == true
                          ? FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ReceiveStockPage(controller: c),
                                ),
                              ),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Receive stock'),
                            )
                          : null,
                    ),
                    SearchBox(
                      label: 'Find name, IMEI or serial',
                      onChanged: (v) => setState(() => query = v),
                      trailing: IconButton(
                        tooltip: 'Scan an item',
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final result = await scanIdentity(context);
                          if (result != null && mounted) {
                            setState(() => query = result);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in ['In stock', 'Sold', 'All'])
                          ChoiceChip(
                            label: Text(s),
                            selected: status == s,
                            onSelected: (_) => setState(() => status = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: ['All categories', ...productCategories]
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => category = v!),
                    ),
                    SectionHeading(
                      'Stock register',
                      action: TextButton.icon(
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Export'),
                        onPressed: () => exportReport(
                          context,
                          ShopReportService().inventory(items),
                          c.identity!,
                          pdf: false,
                          demo: c.repository.isDemo,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (items.isEmpty)
              const SliverToBoxAdapter(
                child: EmptyState(
                  title: 'No items here yet',
                  detail: 'Try another filter or receive stock to start.',
                  icon: Icons.inventory_2_outlined,
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              sliver: SliverList.builder(
                itemCount: items.length,
                itemBuilder: (context, i) => StockCard(
                  item: items[i],
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          StockDetailPage(controller: c, item: items[i]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StockCard extends StatelessWidget {
  final StockItem item;
  final VoidCallback onTap;
  const StockCard({super.key, required this.item, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: InovraTheme.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 54,
                    decoration: BoxDecoration(
                      color: InovraTheme.sage,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      item.category == 'Mobiles'
                          ? Icons.smartphone_rounded
                          : item.category == 'Accessories'
                          ? Icons.cable_rounded
                          : Icons.headphones_rounded,
                      color: InovraTheme.pine,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: InovraTheme.ink,
                          ),
                        ),
                        if (item.details.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.details,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                        if (item.identity.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            item.identity,
                            style: const TextStyle(
                              fontSize: 12,
                              letterSpacing: .4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: InovraTheme.muted,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusPill(
                    item.sold ? 'Sold' : 'In stock',
                    warning: item.sold,
                  ),
                  Text(
                    'Cost ${rupees(item.cost)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: InovraTheme.ink,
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

class StockDetailPage extends StatelessWidget {
  final ShopController controller;
  final StockItem item;
  const StockDetailPage({
    super.key,
    required this.controller,
    required this.item,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Item details')),
    body: PageList(
      children: [
        PageHeading(
          eyebrow: item.category,
          title: item.name,
          subtitle: item.details,
        ),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(item.sold ? 'Sold' : 'In stock', warning: item.sold),
              const SizedBox(height: 16),
              DetailLine(
                'IMEI / serial',
                item.identity.isEmpty
                    ? 'Not tracked individually'
                    : item.identity,
              ),
              DetailLine('Purchase date', dayLabel(item.purchaseDate)),
              DetailLine('Purchase cost', rupees(item.cost)),
              DetailLine(
                'Selling price',
                item.price.isPositive ? rupees(item.price) : 'Set at sale',
              ),
              DetailLine(
                'Supplier',
                item.supplier.isEmpty ? 'Not recorded' : item.supplier,
              ),
              if (item.note.isNotEmpty) DetailLine('Notes', item.note),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (!item.sold)
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    SaleFormPage(controller: controller, item: item),
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Sell this item'),
          ),
      ],
    ),
  );
}

class ReceiveStockPage extends StatefulWidget {
  final ShopController controller;
  const ReceiveStockPage({super.key, required this.controller});
  @override
  State<ReceiveStockPage> createState() => _ReceiveStockPageState();
}

class _ReceiveStockPageState extends State<ReceiveStockPage> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _brand = TextEditingController(),
      _identity = TextEditingController();
  final _color = TextEditingController(),
      _storage = TextEditingController(),
      _supplier = TextEditingController();
  final _cost = TextEditingController(),
      _price = TextEditingController(),
      _note = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  String category = 'Mobiles', command = _commandId();
  DateTime date = DateTime.now();
  bool expanded = false, busy = false;
  String? error;
  @override
  void dispose() {
    for (final t in [
      _name,
      _brand,
      _identity,
      _color,
      _storage,
      _supplier,
      _cost,
      _price,
      _note,
      _quantity,
    ]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> save({bool another = false}) async {
    if (!_key.currentState!.validate() || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final draft = StockDraft(
        commandId: command,
        name: _name.text.trim(),
        category: category,
        brand: _brand.text.trim(),
        identity: _identity.text.trim(),
        color: _color.text.trim(),
        storage: _storage.text.trim(),
        supplier: _supplier.text.trim(),
        note: _note.text.trim(),
        quantity: int.parse(_quantity.text),
        cost: Money.parse(_cost.text),
        price: Money.parse(_price.text.isEmpty ? '0' : _price.text),
        date: date,
      );
      draft.validate();
      await widget.controller.repository.addStock(draft);
      if (!mounted) return;
      showMessage(
        context,
        widget.controller.repository.isDemo
            ? 'Added to demo stock only.'
            : 'Stock received.',
      );
      if (another) {
        setState(() {
          command = _commandId();
          _identity.clear();
          _color.clear();
          error = null;
        });
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Receive stock')),
    body: PageList(
      children: [
        const PageHeading(
          eyebrow: 'Add it once. Find it anytime.',
          title: 'A new arrival.',
          subtitle: 'Purchase and inventory start here, together.',
        ),
        if (error != null) Notice(error!, error: true),
        Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Item essentials',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: productCategories
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() {
                        category = v!;
                        if (v == 'Mobiles') _quantity.text = '1';
                      }),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _name,
                      validator: requiredText,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Item / model name *',
                        hintText: 'e.g. Galaxy S24 FE',
                      ),
                    ),
                    const SizedBox(height: 16),
                    AdaptivePair(
                      first: TextFormField(
                        controller: _cost,
                        keyboardType: moneyKeyboard,
                        validator: (v) => amountError(v, positive: true),
                        decoration: const InputDecoration(
                          labelText: 'Purchase cost *',
                          prefixText: '₹ ',
                          helperText: 'Including tax, per item',
                        ),
                      ),
                      second: TextFormField(
                        controller: _price,
                        keyboardType: moneyKeyboard,
                        validator: amountError,
                        decoration: const InputDecoration(
                          labelText: 'Selling price',
                          prefixText: '₹ ',
                          helperText: 'Optional, per item',
                        ),
                      ),
                    ),
                    if (category != 'Mobiles') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _quantity,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quantity *',
                          helperText: 'Each item becomes a stock record',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null || n < 1 || n > 100
                              ? 'Enter a quantity from 1 to 100'
                              : null;
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (category == 'Mobiles' || expanded)
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Identity & variant',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        category == 'Mobiles'
                            ? 'Every phone has its own IMEI, colour and storage.'
                            : 'Optional details for this item.',
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _identity,
                        keyboardType: category == 'Mobiles'
                            ? TextInputType.number
                            : TextInputType.text,
                        decoration: InputDecoration(
                          labelText: category == 'Mobiles'
                              ? 'IMEI *'
                              : 'Serial number',
                          suffixIcon: IconButton(
                            tooltip: 'Scan identity',
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            onPressed: () async {
                              final v = await scanIdentity(context);
                              if (v != null && mounted) _identity.text = v;
                            },
                          ),
                        ),
                        validator: (v) =>
                            category == 'Mobiles' &&
                                !RegExp(r'^\d{15}$').hasMatch(v ?? '')
                            ? 'Enter the 15-digit IMEI'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _brand,
                        decoration: const InputDecoration(
                          labelText: 'Brand',
                          hintText: 'Apple, Samsung, OPPO…',
                        ),
                      ),
                      const SizedBox(height: 16),
                      AdaptivePair(
                        first: TextFormField(
                          controller: _color,
                          decoration: const InputDecoration(
                            labelText: 'Colour',
                          ),
                        ),
                        second: TextFormField(
                          controller: _storage,
                          decoration: const InputDecoration(
                            labelText: 'RAM / storage',
                            hintText: '8 / 256 GB',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (category != 'Mobiles' && !expanded)
                OutlinedButton.icon(
                  onPressed: () => setState(() => expanded = true),
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Add brand, serial or variant'),
                ),
              const SizedBox(height: 16),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Purchase record',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final d = await pickBusinessDate(context, date);
                        if (d != null && mounted) setState(() => date = d);
                      },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(dayLabel(date)),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _supplier,
                      decoration: const InputDecoration(
                        labelText: 'Supplier / purchased from (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _note,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: busy ? null : () => save(),
                child: Text(busy ? 'Saving…' : 'Add to inventory'),
              ),
              if (category == 'Mobiles') ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: busy ? null : () => save(another: true),
                  child: const Text('Save & add another phone'),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

String _commandId() => newCommandId();

Future<String?> scanIdentity(BuildContext context) => Navigator.of(
  context,
).push<String>(MaterialPageRoute(builder: (_) => const IdentityScannerPage()));

class IdentityScannerPage extends StatefulWidget {
  const IdentityScannerPage({super.key});
  @override
  State<IdentityScannerPage> createState() => _IdentityScannerPageState();
}

class _IdentityScannerPageState extends State<IdentityScannerPage> {
  final controller = MobileScannerController();
  bool detected = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Scan IMEI / serial'),
      actions: [
        IconButton(
          tooltip: 'Toggle flashlight',
          icon: const Icon(Icons.flash_on_outlined),
          onPressed: controller.toggleTorch,
        ),
      ],
    ),
    body: Column(
      children: [
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Point your camera at the barcode or QR label.'),
        ),
        Expanded(
          child: MobileScanner(
            controller: controller,
            onDetect: (capture) {
              final code = capture.barcodes.firstOrNull?.rawValue;
              if (code != null && code.isNotEmpty && !detected) {
                detected = true;
                Navigator.pop(context, code);
              }
            },
            errorBuilder: (context, error) => const EmptyState(
              title: 'Camera unavailable',
              detail: 'Enable camera permission in Android settings, or go back and type the identity.',
              icon: Icons.no_photography_outlined,
            ),
          ),
        ),
      ],
    ),
  );
}
