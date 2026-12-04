import 'package:material_ui/material_ui.dart';

import '../../application/shop_controller.dart';
import '../../domain/shop_models.dart';
import '../../presentation/components.dart';
import '../sales/sales_page.dart';
import '../reports/reports_page.dart';
import '../ledger/ledger_page.dart';

class MorePage extends StatelessWidget {
  final ShopController controller;
  final VoidCallback onSignOut;
  const MorePage({
    super.key,
    required this.controller,
    required this.onSignOut,
  });
  void open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  @override
  Widget build(BuildContext context) {
    final identity = controller.identity!;
    return PageList(
      children: [
        const PageHeading(
          eyebrow: 'The rest of your workspace',
          title: 'Made for your shop.',
        ),
        SurfaceCard(
          child: Row(
            children: [
              const BrandMark(size: 52),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      identity.shopName,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${identity.name} · ${identity.isOwner ? 'Owner' : 'Staff'}',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SectionHeading('Your workspace'),
        ActionTile(
          icon: Icons.receipt_long_outlined,
          title: 'Sales & invoices',
          subtitle: 'Find, view, print and share bills',
          onTap: () => open(context, InvoiceListPage(controller: controller)),
        ),
        ActionTile(
          icon: Icons.bar_chart_rounded,
          title: 'Reports',
          subtitle: 'Stock, sales and collection reports',
          onTap: () => open(context, ReportsPage(controller: controller)),
        ),
        ActionTile(
          icon: Icons.people_outline_rounded,
          title: 'Customers',
          subtitle: 'Contact details & their continuous ledger',
          onTap: () => open(context, CustomersPage(controller: controller)),
        ),
        ActionTile(
          icon: Icons.cloud_outlined,
          title: 'Data & connection',
          subtitle: 'Understand where your records are stored',
          onTap: () => open(context, ConnectionPage(controller: controller)),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout_rounded),
          label: Text(controller.repository.isDemo ? 'Leave demo' : 'Sign out'),
        ),
        const SizedBox(height: 24),
        const Center(
          child: Text(
            'Inovra · 1.2.0',
            style: TextStyle(fontSize: 12, color: InovraTheme.muted),
          ),
        ),
      ],
    );
  }
}

class CustomersPage extends StatefulWidget {
  final ShopController controller;
  const CustomersPage({super.key, required this.controller});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final customers = widget.controller.data.customers
        .where((c) => c.matches(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Customers')),
      body: PageList(
        children: [
          const PageHeading(
            title: 'People, not numbers.',
            subtitle: 'Find a contact and see their ledger.',
          ),
          SearchBox(
            label: 'Name or either mobile number',
            onChanged: (s) => setState(() => query = s),
          ),
          const SizedBox(height: 20),
          if (customers.isEmpty)
            const EmptyState(
              title: 'No matching customers',
              detail: 'Customers added during a sale appear here.',
            ),
          for (final c in customers)
            ActionTile(
              icon: c.safety == CustomerSafety.clear
                  ? Icons.person_outline_rounded
                  : Icons.person_off_outlined,
              title: c.name,
              subtitle: [
                c.phone,
                c.otherPhone,
              ].where((s) => s.isNotEmpty).join(' / '),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CustomerStatementPage(
                    controller: widget.controller,
                    customerId: c.id,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ConnectionPage extends StatelessWidget {
  final ShopController controller;
  const ConnectionPage({super.key, required this.controller});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Data & connection')),
    body: PageList(
      children: [
        const PageHeading(
          eyebrow: 'Your records matter',
          title: 'A clear picture.',
        ),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusPill(
                controller.repository.isDemo
                    ? 'Demo session'
                    : 'Existing Firebase connection',
              ),
              const SizedBox(height: 16),
              Text(
                controller.repository.isDemo
                    ? 'Sample data, kept apart.'
                    : 'Your shop data lives in the cloud.',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                controller.repository.isDemo
                    ? 'This design demo uses temporary sample records in memory. Leaving the demo resets them. Nothing is uploaded to your shop.'
                    : 'This Android build connects to the existing Smart Plaza Firebase project for login, inventory and sales. It does not use your Mac’s Docker database or Tailscale.',
              ),
              const SizedBox(height: 16),
              const Text(
                'Changing phones',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: InovraTheme.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Sign in to the same account and cloud project to access the same records. A different account or project is a different set of data.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Notice(
          'The new hosted ledger, production access-rule review and automated backup / restore verification are still pending. The older desktop PostgreSQL data and backups have not been migrated into this Android app.',
        ),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'For a reliable shop setup',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: InovraTheme.ink,
                ),
              ),
              SizedBox(height: 12),
              Text(
                'Keep independent backups and test restoring them. An APK or CSV report is not a full database backup. Never uninstall the only copy of an offline app before confirming that its data is backed up.',
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
