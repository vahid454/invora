import 'package:material_ui/material_ui.dart';

import 'application/shop_controller.dart';
import 'domain/shop_repository.dart';
import 'presentation/components.dart';
import 'features/home/today_page.dart';
import 'features/stock/stock_page.dart';
import 'features/sales/sales_page.dart';
import 'features/ledger/ledger_page.dart';
import 'features/more/more_page.dart';

class ShopShell extends StatefulWidget {
  final ShopRepository repository;
  final VoidCallback? onExit;
  const ShopShell({super.key, required this.repository, this.onExit});
  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell> {
  late final ShopController controller;
  int tab = 0;
  @override
  void initState() {
    super.initState();
    controller = ShopController(widget.repository)..start();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> leave() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.repository.isDemo ? 'Leave the demo?' : 'Sign out?'),
        content: Text(
          widget.repository.isDemo
              ? 'Sample changes will be reset. Your shop data is untouched.'
              : 'Saved cloud records stay in your shop account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay here'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.repository.isDemo ? 'Leave demo' : 'Sign out'),
          ),
        ],
      ),
    );
    if (result != true) return;
    try {
      await widget.repository.signOut();
      if (mounted) widget.onExit?.call();
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandMark(size: 32),
            SizedBox(width: 10),
            Text(
              'Inovra',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
          ],
        ),
        actions: [
          if (widget.repository.isDemo)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(child: StatusPill('DEMO')),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (widget.repository.isDemo)
              Container(
                width: double.infinity,
                color: InovraTheme.sage,
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 20,
                ),
                child: const Text(
                  'Sample data · changes reset when you leave',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: InovraTheme.pine),
                ),
              ),
            Expanded(
              child: controller.loading
                  ? const Center(child: CircularProgressIndicator())
                  : controller.error != null
                  ? Center(
                      child: SingleChildScrollView(
                        child: EmptyState(
                          title: 'Let’s reconnect.',
                          detail: controller.error!,
                          icon: Icons.cloud_off_outlined,
                          action: Wrap(
                            spacing: 8,
                            children: [
                              FilledButton(
                                onPressed: controller.start,
                                child: const Text('Try again'),
                              ),
                              OutlinedButton(
                                onPressed: leave,
                                child: const Text('Sign out'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : IndexedStack(
                      index: tab,
                      children: [
                        TodayPage(
                          controller: controller,
                          changeTab: (i) => setState(() => tab = i),
                        ),
                        StockPage(controller: controller),
                        SellPage(controller: controller),
                        LedgerPage(controller: controller),
                        MorePage(controller: controller, onSignOut: leave),
                      ],
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'Stock',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline_rounded),
            selectedIcon: Icon(Icons.add_circle_rounded),
            label: 'Sell',
          ),
          NavigationDestination(
            icon: Icon(Icons.swap_horiz_rounded),
            label: 'LenDen',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'More',
          ),
        ],
      ),
    ),
  );
}
