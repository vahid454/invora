import '../domain/staff_access.dart';

import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';

class ShopSettingsPage extends StatelessWidget {
  final Workspace w;
  const ShopSettingsPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Shop details',
    body: ResourceView(
      load: () => w.api.get('/settings'),
      builder: (c, r, reload) =>
          ShopSettingsForm(w: w, original: Record(jsonOf(r))),
    ),
  );
}

class ShopSettingsForm extends StatefulWidget {
  final Workspace w;
  final Record original;
  const ShopSettingsForm({super.key, required this.w, required this.original});
  @override
  State<ShopSettingsForm> createState() => _ShopSettingsFormState();
}

class _ShopSettingsFormState extends State<ShopSettingsForm> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final Map<String, TextEditingController> fields = {};
  late String state;
  late bool gst, composition;
  String invoiceLayout = "standard";
  bool printPaymentInfo = false;
  bool busy = false;
  String? error;
  static const labels = {
    'tradeName': 'Shop display name *',
    'legalName': 'Legal / invoice name *',
    'address': 'Shop address *',
    'phone': 'Shop phone *',
    'email': 'Email',
    'gstin': 'GSTIN',
    'pan': 'PAN',
    'bankName': 'Bank name',
    'accountHolder': 'Account holder',
    'accountNumber': 'Account number',
    'ifsc': 'IFSC',
    'bankBranch': 'Bank branch',
    'upiId': 'UPI ID',
    'jurisdiction': 'Jurisdiction',
    'returnPolicy': 'Return policy',
    'declaration': 'Invoice declaration',
    'repairSac': 'Repair service SAC · confirm with accountant',
  };
  @override
  void initState() {
    super.initState();
    for (final k in labels.keys) {
      fields[k] = TextEditingController(
        text: k == 'tradeName'
            ? widget.w.business.text('tradeName')
            : widget.original.text(k),
      );
    }
    state = widget.original.text('stateCode');
    invoiceLayout = widget.original.text('invoiceLayout', 'standard');
    printPaymentInfo = widget.original.flag('printPaymentInfo');
    gst = widget.original.flag('gstRegistered');
    composition = widget.original.flag('compositionDealer');
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await widget.w.command(
        '/settings',
        {
          ...widget.original.json,
          for (final e in fields.entries)
            if (e.key != 'tradeName') e.key: e.value.text.trim(),
          'invoiceLayout': invoiceLayout,
          'printPaymentInfo': printPaymentInfo,
          'stateCode': state,
          'gstRegistered': gst,
          'compositionDealer': gst && composition,
        },
        method: 'PUT',
        key: keyId,
      );
      await widget.w.command(
        '/business/',
        {
          'tradeName': fields['tradeName']!.text.trim(),
          'timeZone': widget.w.business.text('timeZone', 'Asia/Kolkata'),
          'financialYearStartMonth': widget.w.business.integer(
            'financialYearStartMonth',
            4,
          ),
        },
        method: 'PUT',
        key: '$keyId-name',
      );
      await widget.w.load();
      if (mounted) {
        toast(
          context,
          'Shop settings saved. Previously issued invoice snapshots stay unchanged.',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(String k) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: fields[k],
      minLines: k == 'address' || k == 'returnPolicy' ? 2 : 1,
      maxLines: k == 'address' || k == 'returnPolicy' ? 4 : 1,
      validator: ['tradeName', 'legalName', 'address', 'phone'].contains(k)
          ? requiredValue
          : null,
      decoration: InputDecoration(labelText: labels[k]),
    ),
  );
  @override
  Widget build(BuildContext context) => FocusScope(
    canRequestFocus: !busy,
    child: AbsorbPointer(
      absorbing: busy,
      child: Column(
        children: [
          Expanded(
            child: BodyList(
              children: [
                if (error != null) InfoBox(error!, error: true),
                Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Section('Invoice appearance'),
                      Panel(
                        child: Column(
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: invoiceLayout,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'A4 layout',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'standard',
                                  child: Text('Standard · detailed'),
                                ),
                                DropdownMenuItem(
                                  value: 'compact',
                                  child: Text('Compact · more items per page'),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => invoiceLayout = v!),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Print payment received at issue',
                              ),
                              subtitle: const Text(
                                'Uses the posted snapshot; later payments have their own receipts.',
                              ),
                              value: printPaymentInfo,
                              onChanged: (v) =>
                                  setState(() => printPaymentInfo = v),
                            ),
                          ],
                        ),
                      ),
                      const Section('Business identity'),
                      Panel(
                        child: Column(
                          children: [
                            for (final k in [
                              'tradeName',
                              'legalName',
                              'address',
                              'phone',
                              'email',
                            ])
                              input(k),
                          ],
                        ),
                      ),
                      const Section('GST & place of supply'),
                      Panel(
                        child: Column(
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: state,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Shop state *',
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
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('GST registered'),
                              value: gst,
                              onChanged: (v) => setState(() => gst = v),
                            ),
                            if (gst) ...[
                              input('gstin'),
                              input('repairSac'),
                              input('pan'),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Composition dealer'),
                                value: composition,
                                onChanged: (v) =>
                                    setState(() => composition = v),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Section('Payment details'),
                      Panel(
                        child: Column(
                          children: [
                            for (final k in [
                              'bankName',
                              'accountHolder',
                              'accountNumber',
                              'ifsc',
                              'bankBranch',
                              'upiId',
                            ])
                              input(k),
                          ],
                        ),
                      ),
                      const Section('Invoice policies'),
                      Panel(
                        child: Column(
                          children: [
                            for (final k in [
                              'jurisdiction',
                              'returnPolicy',
                              'declaration',
                            ])
                              input(k),
                            const InfoBox(
                              'Manufacturer / service partner warranty applies. Customers visit the authorised service centre for warranty service.',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? 'Saving…' : 'Save shop settings'),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class CatalogSettingsPage extends StatelessWidget {
  final Workspace w;
  const CatalogSettingsPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Categories, brands & GST',
    body: ResourceView(
      load: () async {
        await w.catalog(force: true);
        return null;
      },
      builder: (c, r, reload) => BodyList(
        children: [
          const InfoBox(
            'Group items into Mobile, Electronics or Accessories. Each category may have its own name. Mobile phones always require individual IMEI tracking.',
          ),
          Section(
            'Categories',
            trailing: TextButton.icon(
              onPressed: () async {
                await navigate(c, CatalogAddPage(w: w, category: true));
                reload();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
          ),
          for (final item in w.categories)
            Panel(
              child: KeyValue(
                item.name,
                '${item.text('group')} · ${item.flag('requiresImei') ? 'IMEI' : 'Quantity / serial'}',
              ),
            ),
          Section(
            'Brands',
            trailing: TextButton.icon(
              onPressed: () async {
                await navigate(c, CatalogAddPage(w: w));
                reload();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
          ),
          Panel(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final b in w.brands) Tag(b.name)],
            ),
          ),
          Section(
            'Tax rates',
            trailing: TextButton.icon(
              onPressed: () async {
                await navigate(c, CatalogAddPage(w: w, tax: true));
                reload();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            ),
          ),
          for (final t in w.taxes)
            Panel(
              child: KeyValue(
                t.name,
                'GST ${t.text('rate')}% · Cess ${t.text('cessRate')}%',
              ),
            ),
        ],
      ),
    ),
  );
}

class StaffPage extends StatelessWidget {
  final Workspace w;
  const StaffPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Staff & access',
    body: PagedRecords(
      workspace: w,
      path: '/users/',
      searchable: false,
      header: [
        FilledButton.icon(
          onPressed: () => navigate(context, StaffEditor(w: w)),
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: const Text('Add staff member'),
        ),
        const SizedBox(height: 12),
        const InfoBox(
          'Every money and stock action is recorded under the signed-in user. Give employees separate accounts and only the permissions they need.',
        ),
      ],
      row: (c, r, reload) => MenuTile(
        title: r.text('displayName'),
        subtitle:
            '${r.text('login')}${r.text('phone').isEmpty ? '' : ' · ${r.text('phone')}'} · ${r.flag('isOwner')
                ? 'Owner'
                : r.flag('isActive')
                ? 'Active'
                : 'Disabled'}',
        icon: Icons.badge_outlined,
        onTap: () async {
          await navigate(c, StaffEditor(w: w, original: r));
          reload();
        },
      ),
    ),
  );
}

class StaffEditor extends StatefulWidget {
  final Workspace w;
  final Record? original;
  const StaffEditor({super.key, required this.w, this.original});
  @override
  State<StaffEditor> createState() => _StaffEditorState();
}

class _StaffEditorState extends State<StaffEditor> {
  final form = GlobalKey<FormState>();
  final keyId = newCommandId();
  final name = TextEditingController(),
      login = TextEditingController(),
      phone = TextEditingController(),
      password = TextEditingController();
  final Set<String> permissions = {}, branches = {};
  bool active = true, busy = false;
  String? error;
  final limit = TextEditingController(text: "0");
  bool inventoryApproval = false;
  bool lendenCollectionEnabled = false;
  bool get collectionReady =>
      lendenCollectionEnabled &&
      !supportReadOnly &&
      {
        'lenden.collect',
        'payments.create',
        'customers.view',
        'customers.credit.view',
      }.every(permissions.contains);
  bool supportReadOnly = false;
  String? supportUntil;
  static const supportPermissions = {
    'inventory.view',
    'sales.view',
    'customers.view',
    'repairs.view',
  };
  @override
  void initState() {
    super.initState();
    final p = widget.original;
    if (p != null) {
      name.text = p.text('displayName');
      login.text = p.text('login');
      phone.text = p.text('phone');
      permissions.addAll(
        p
            .strings('permissions')
            .where(
              (code) =>
                  code != 'ledger.adjust' &&
                  (code != 'lenden.collect' ||
                      p.flag('lendenCollectionEnabled')),
            ),
      );
      branches.addAll(p.strings('branchIds'));
      active = p.flag('isActive');
      limit.text = p.text(
        'discountLimitPercent',
        p.strings('permissions').contains('sales.discount') ? '100' : '0',
      );
      inventoryApproval = p.flag('requiresInventoryApproval');
      lendenCollectionEnabled = p.flag('lendenCollectionEnabled');
      supportReadOnly = p.flag('supportReadOnly');
      supportUntil = p.json['accessExpiresAtUtc'] as String?;
    } else {
      branches.add(widget.w.branchId);
    }
  }

  @override
  void dispose() {
    name.dispose();
    login.dispose();
    phone.dispose();
    password.dispose();
    limit.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (active && (permissions.isEmpty || branches.isEmpty)) {
      setState(
        () => error = 'Choose a role/access group and at least one branch.',
      );
      return;
    }
    setState(() => busy = true);
    try {
      if (widget.original == null) {
        await widget.w.command('/users/', {
          'login': login.text.trim(),
          'phone': phone.text.trim(),
          'displayName': name.text.trim(),
          'password': password.text,
          'discountLimitPercent': limit.text.trim(),
          'requiresInventoryApproval': inventoryApproval,
          'supportReadOnly': supportReadOnly,
          'accessExpiresAtUtc': supportReadOnly ? supportUntil : null,
          'permissions': permissions.toList(),
          'lendenCollectionEnabled': collectionReady,
          'branchIds': branches.toList(),
        }, key: keyId);
      } else {
        await widget.w.command(
          '/users/${widget.original!.id}/access',
          {
            'displayName': name.text.trim(),
            'phone': phone.text.trim(),
            if (widget.original!.json['revision'] != null)
              'expectedRevision': widget.original!.integer('revision'),
            'discountLimitPercent': limit.text.trim(),
            'requiresInventoryApproval': inventoryApproval,
            'supportReadOnly': supportReadOnly,
            'accessExpiresAtUtc': supportReadOnly ? supportUntil : null,
            'permissions': permissions.toList(),
            'lendenCollectionEnabled': collectionReady,
            'branchIds': branches.toList(),
            'isActive': active,
          },
          method: 'PUT',
          key: keyId,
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
    title: widget.original == null ? 'Add staff' : 'Staff permissions',
    bottom: FilledButton(
      onPressed: busy || widget.original?.flag('isOwner') == true ? null : save,
      child: Text(busy ? 'Saving…' : 'Save access'),
    ),
    body: ResourceView(
      load: () => widget.w.api.get('/permissions'),
      builder: (c, raw, reload) {
        final list = raw is List ? raw : <dynamic>[];
        return BodyList(
          children: [
            if (error != null) InfoBox(error!, error: true),
            if (widget.original?.flag('isOwner') == true)
              const InfoBox(
                'The owner account cannot be disabled or reduced through staff access.',
              ),
            Form(
              key: form,
              child: Panel(
                child: Column(
                  children: [
                    TextFormField(
                      controller: name,
                      enabled: widget.original?.flag('isOwner') != true,
                      validator: requiredValue,
                      decoration: const InputDecoration(
                        labelText: 'Full name *',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: login,
                      enabled: widget.original == null,
                      validator: requiredValue,
                      decoration: const InputDecoration(
                        labelText: 'Staff email address *',
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: phone,
                      enabled: widget.original?.flag('isOwner') != true,
                      keyboardType: TextInputType.phone,
                      validator: (v) {
                        if ((v ?? '').trim().isEmpty) {
                          return widget.original == null
                              ? 'Enter the staff mobile number'
                              : null;
                        }
                        return RegExp(r'^\+?[\d ()-]{10,19}$')
                                .hasMatch(v!.trim())
                            ? null
                            : 'Enter a valid mobile number';
                      },
                      decoration: const InputDecoration(
                        labelText: 'Staff mobile number',
                        helperText: 'Staff can use this number or their email to sign in.',
                      ),
                    ),
                    if (widget.original == null) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: password,
                        obscureText: true,
                        validator: (v) => (v?.length ?? 0) >= 12
                            ? null
                            : 'Use at least 12 characters',
                        decoration: const InputDecoration(
                          labelText: 'Temporary strong password *',
                        ),
                      ),
                    ],
                    if (widget.original != null)
                      SwitchListTile.adaptive(
                        title: const Text('Account active'),
                        value: active,
                        onChanged: (v) => setState(() => active = v),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.original != null && !widget.original!.flag('isOwner'))
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => navigate(
                        context,
                        StaffPasswordResetPage(
                          w: widget.w,
                          staff: widget.original!,
                        ),
                      ),
                icon: const Icon(Icons.lock_reset_outlined),
                label: const Text('Set new temporary password'),
              ),
            SwitchListTile.adaptive(
              title: const Text('Temporary read-only support'),
              subtitle: Text(
                supportReadOnly
                    ? 'Expires ${displayDateTime(supportUntil ?? '')}. Selected views only; no changes or exports.'
                    : 'Owner-approved access for up to 24 hours.',
              ),
              value: supportReadOnly,
              onChanged: (v) => setState(() {
                supportReadOnly = v;
                if (v) {
                  supportUntil = DateTime.now()
                      .toUtc()
                      .add(const Duration(hours: 24))
                      .toIso8601String();
                  permissions.removeWhere(
                    (p) => !supportPermissions.contains(p),
                  );
                  if (permissions.isEmpty) permissions.add('inventory.view');
                  limit.text = '0';
                }
              }),
            ),
            ExpansionTile(
              title: const Text('Discount & stock safeguards'),
              children: [
                Panel(
                  child: Column(
                    children: [
                      TextFormField(
                        controller: limit,
                        keyboardType: decimalKeyboard,
                        validator: (v) {
                          try {
                            return fieldMoney(limit)
                                        .compareTo(Money.parse('100')) <=
                                    0
                                ? null
                                : 'Maximum is 100%';
                          } catch (_) {
                            return 'Enter 0–100 with up to two decimals';
                          }
                        },
                        decoration: const InputDecoration(
                          labelText: 'Discount limit % without owner review',
                          helperText: 'Requires sales.discount permission. Larger discounts go to Owner review.',
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Owner reviews stock corrections'),
                        value: inventoryApproval,
                        onChanged: (v) => setState(() => inventoryApproval = v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Section('Branch access'),
            Panel(
              child: Column(
                children: [
                  for (final b in widget.w.branches)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(b.name),
                      value: branches.contains(b.id),
                      onChanged: (v) => setState(
                        () => v == true
                            ? branches.add(b.id)
                            : branches.remove(b.id),
                      ),
                    ),
                ],
              ),
            ),
            const Section('Role presets'),
            const Text(
              'Choose a role, then use the simple access groups below. Detailed rights remain under Advanced.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final role in <String, List<String>>{
                  'Cashier': [
                    'sales.view',
                    'sales.create',
                    'lenden.create',
                    'customers.view',
                    'customers.manage',
                    'customers.credit.view',
                    'payments.view',
                    'payments.create',
                    'inventory.view',
                  ],
                  'Stock manager': [
                    'inventory.view',
                    'inventory.create',
                    'inventory.adjust',
                    'inventory.cost.view',
                    'inventory.transfer',
                    'purchase.view',
                    'purchase.create',
                    'supplier.view',
                    'supplier.manage',
                  ],
                  'Accounts': [
                    'customers.view',
                    'customers.manage',
                    'customers.credit.view',
                    'payments.view',
                    'payments.create',
                    'lenden.create',
                    'reports.view',
                    'reports.export',
                    'expenses.view',
                    'expenses.create',
                  ],
                }.entries)
                  OutlinedButton(
                    onPressed: supportReadOnly
                        ? null
                        : () => setState(() {
                            permissions.clear();
                            permissions.addAll(role.value);
                          }),
                    child: Text(role.key),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const InfoBox(
              'Share the temporary password privately. Staff sign in with email or mobile number, verify their email, then choose their own password before opening shop records. You can set a new temporary password later.',
            ),
            const Section('What this staff member can do'),
            Panel(
              child: Column(
                children: [
                  for (final group in staffPermissionGroups.entries)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      tristate: true,
                      title: Text(group.key),
                      subtitle: Text(
                        '${permissionGroupValue(permissions, group.value) == null ? 'Custom selection · ' : ''}${staffGroupDescriptions[group.key]!}',
                      ),
                      value: permissionGroupValue(permissions, group.value),
                      onChanged: supportReadOnly
                          ? null
                          : (_) => setState(
                              () => changePermissionGroup(
                                permissions,
                                group.key,
                                permissionGroupValue(
                                      permissions,
                                      group.value,
                                    ) !=
                                    true,
                              ),
                            ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Receive existing LenDen payments'),
              subtitle: const Text(
                'Off: view, call, add notes/promises and new entries. On: also collect existing customer dues. Financial corrections and reversals stay owner-only.',
              ),
              value: collectionReady,
              onChanged: supportReadOnly
                  ? null
                  : (enabled) => setState(() {
                      lendenCollectionEnabled = enabled;
                      if (enabled) {
                        permissions.addAll({
                          'lenden.collect',
                          'payments.create',
                          'customers.view',
                          'customers.credit.view',
                        });
                      } else {
                        permissions.remove('lenden.collect');
                      }
                    }),
            ),
            ExpansionTile(
              title: const Text('Advanced · individual permissions'),
              subtitle: const Text(
                'Optional: fine-tune an existing custom role.',
              ),
              children: [
                Panel(
                  child: Column(
                    children: [
                      for (final item in list)
                        Builder(
                          builder: (c) {
                            final r = item is String
                                ? Record({'code': item, 'name': item})
                                : Record(jsonOf(item));
                            final code = r.text('code', r.text('key'));
                            if ({
                              'lenden.collect',
                              'ledger.adjust',
                            }.contains(code)) {
                              return const SizedBox.shrink();
                            }
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                permissionLabel(code),
                                style: const TextStyle(fontSize: 13),
                              ),
                              value: permissions.contains(code),
                              onChanged:
                                  supportReadOnly &&
                                      !supportPermissions.contains(code)
                                  ? null
                                  : (v) => setState(
                                      () => v == true
                                          ? permissions.add(code)
                                          : permissions.remove(code),
                                    ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

class ActivityPage extends StatelessWidget {
  final Workspace w;
  const ActivityPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Team activity',
    body: ResourceView(
      refreshToken: w.revision,
      load: () => w.api.get('/staff-activity', query: w.query()),
      builder: (c, raw, reload) {
        final people = Record(jsonOf(raw)).records('items');
        return BodyList(
          children: [
            const InfoBox(
              'Choose a person to review their actions. New changes show the previous and updated values; old records may not have snapshots.',
            ),
            const SizedBox(height: 12),
            for (final person in people)
              MenuTile(
                title: '${person.name} · ${person.text('role')}',
                subtitle:
                    '${person.integer('count')} recorded actions${person.flag('isActive') ? '' : ' · Inactive'}\n${person.text('lastActivity').isEmpty ? 'No recorded activity yet' : 'Last action · ${displayDateTime(person.text('lastActivity'))}'}',
                icon: person.text('role') == 'Owner'
                    ? Icons.admin_panel_settings_outlined
                    : Icons.person_outline,
                onTap: () =>
                    navigate(c, PersonActivityPage(w: w, person: person)),
              ),
          ],
        );
      },
    ),
  );
}

class PersonActivityPage extends StatefulWidget {
  final Workspace w;
  final Record person;
  const PersonActivityPage({super.key, required this.w, required this.person});
  @override
  State<PersonActivityPage> createState() => _PersonActivityPageState();
}

class _PersonActivityPageState extends State<PersonActivityPage> {
  String? from, to;
  @override
  Widget build(BuildContext context) => Screen(
    title: '${widget.person.name} · activity',
    body: PagedRecords(
      workspace: widget.w,
      path: '/audit-logs',
      searchLabel: 'Search action, customer, item or changed value',
      filters: {'actorId': widget.person.id, 'from': from, 'to': to},
      header: [
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                from == null
                    ? 'Filter dates'
                    : '${displayDate(from!)} – ${displayDate(to!)}',
              ),
              onPressed: () async {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (range != null && mounted) {
                  setState(() {
                    from = day(range.start);
                    to = day(range.end);
                  });
                }
              },
            ),
            if (from != null)
              TextButton(
                onPressed: () => setState(() {
                  from = null;
                  to = null;
                }),
                child: const Text('Clear dates'),
              ),
          ],
        ),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.text('title', 'Shop activity'),
                style: Theme.of(c).textTheme.titleMedium,
              ),
              Text(
                '${r.text('actorName')} · ${displayDateTime(r.text('createdAtUtc'))}',
              ),
              if (r.flag('detailsLimited'))
                const Text(
                  'This large operation has a limited change preview. Open its related records for the full details.',
                ),
              if (r.flag('legacyDetails'))
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'This older event has no saved before/after details.',
                  ),
                ),
              for (final change in r.records('changes'))
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    '${change.text('operation')} · ${change.text('subject')}',
                  ),
                  children: [
                    for (final field in change.records('changes'))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              field.text('label'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text('Before: ${field.text('before')}'),
                            Text('After: ${field.text('after')}'),
                          ],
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

class PasswordPage extends StatefulWidget {
  final Workspace w;
  final bool requiredChange;
  final Future<void> Function()? onChanged;
  final VoidCallback? onLogout;
  const PasswordPage({
    super.key,
    required this.w,
    this.requiredChange = false,
    this.onChanged,
    this.onLogout,
  });
  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final form = GlobalKey<FormState>();
  final old = TextEditingController(),
      next = TextEditingController(),
      repeat = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    old.dispose();
    next.dispose();
    repeat.dispose();
    if (widget.requiredChange) widget.w.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: widget.requiredChange
        ? 'Choose your staff password'
        : 'Change password',
    actions: [
      if (widget.onLogout != null)
        TextButton(
          onPressed: busy ? null : widget.onLogout,
          child: const Text('Sign out'),
        ),
    ],
    bottom: FilledButton(
      onPressed: busy
          ? null
          : () async {
              if (!form.currentState!.validate()) return;
              setState(() => busy = true);
              try {
                await widget.w.command('/auth/change-password', {
                  'currentPassword': old.text,
                  'newPassword': next.text,
                });
                if (mounted && context.mounted) {
                  toast(context, 'Password changed.');
                  if (widget.onChanged != null) {
                    await widget.onChanged!();
                  } else {
                    Navigator.pop(context);
                  }
                }
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: Text(busy ? 'Saving…' : 'Change password'),
    ),
    body: BodyList(
      children: [
        if (widget.requiredChange)
          const InfoBox(
            'Enter the temporary password given by your owner, then choose a new private password. Shop records open after this step.',
          ),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: old,
                  obscureText: true,
                  validator: requiredValue,
                  decoration: const InputDecoration(
                    labelText: 'Current password',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: next,
                  obscureText: true,
                  validator: (v) => (v?.length ?? 0) >= 12
                      ? null
                      : 'Use at least 12 characters',
                  decoration: const InputDecoration(labelText: 'New password'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: repeat,
                  obscureText: true,
                  validator: (v) =>
                      v == next.text ? null : 'Passwords must match',
                  decoration: const InputDecoration(
                    labelText: 'Repeat new password',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class BranchesPage extends StatefulWidget {
  final Workspace w;
  const BranchesPage({super.key, required this.w});
  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController(), name = TextEditingController();
  final keyId = newCommandId();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    code.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    busy: busy,
    title: 'Shop branches',
    body: BodyList(
      children: [
        for (final b in widget.w.branches)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(child: KeyValue(b.name, b.text('code'))),
          ),
        const Section('Add another branch'),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: name,
                  validator: requiredValue,
                  decoration: const InputDecoration(labelText: 'Branch name *'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  validator: requiredValue,
                  decoration: const InputDecoration(
                    labelText: 'Unique branch code *',
                    hintText: 'MAIN, MARKET, SHOP2…',
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (!form.currentState!.validate()) return;
                          setState(() => busy = true);
                          try {
                            await widget.w.command('/branches/', {
                              'code': code.text.trim().toUpperCase(),
                              'name': name.text.trim(),
                            }, key: keyId);
                            await widget.w.load();
                            if (mounted && context.mounted) {
                              toast(
                                context,
                                'Branch added. Assign staff branch access as needed.',
                              );
                              Navigator.pop(context);
                            }
                          } catch (e) {
                            if (mounted) {
                              setState(() => error = failureMessage(e));
                            }
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(busy ? 'Saving…' : 'Add branch'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

String permissionLabel(String code) =>
    const {
      'business.settings': 'Edit shop, GST and invoice settings',
      'branches.manage': 'Manage shop branches',
      'users.manage': 'Manage staff and access',
      'inventory.view': 'View stock',
      'inventory.cost.view': 'View purchase costs',
      'inventory.create': 'Add product models and phones',
      'inventory.adjust': 'Adjust or correct stock',
      'inventory.transfer': 'Transfer stock between branches',
      'sales.view': 'View invoices',
      'sales.create': 'Create bills and post unpaid amounts to LenDen',
      'sales.discount': 'Give discounts',
      'sales.return': 'Return items and refund',
      'sales.cancel': 'Cancel sales',
      'customers.view': 'View customers',
      'customers.manage': 'Add and edit customers',
      'customers.credit.view': 'View customer balances and statements',
      'payments.view': 'View payment history',
      'payments.create': 'Receive billing payments / pay suppliers',
      'lenden.collect': 'Receive existing LenDen payments',
      'lenden.create': 'Create new LenDen entries',
      'payments.reverse': 'Reverse incorrect payments',
      'ledger.adjust': 'Give money and enter old dues',
      'purchase.view': 'View purchases',
      'purchase.create': 'Receive supplier purchases',
      'supplier.view': 'View suppliers',
      'supplier.manage': 'Add and edit suppliers',
      'expenses.view': 'View expenses',
      'expenses.create': 'Record shop expenses',
      'expenses.reverse': 'Reverse incorrect expenses',
      'profit.view': 'View profit',
      'reports.view': 'View reports',
      'reports.export': 'Export and print reports',
      'subscription.manage': 'Manage subscription',
      'audit.view': 'View staff activity',
      'files.upload': 'Attach documents',
    }[code] ??
    code.replaceAll('.', ' ');

class StaffPasswordResetPage extends StatefulWidget {
  final Workspace w;
  final Record staff;
  const StaffPasswordResetPage({
    super.key,
    required this.w,
    required this.staff,
  });
  @override
  State<StaffPasswordResetPage> createState() => _StaffPasswordResetPageState();
}

class _StaffPasswordResetPageState extends State<StaffPasswordResetPage> {
  final password = TextEditingController(), repeat = TextEditingController();
  final form = GlobalKey<FormState>(), keyId = newCommandId();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Reset staff password',
    busy: busy,
    bottom: FilledButton(
      onPressed: busy
          ? null
          : () async {
              if (!form.currentState!.validate()) return;
              setState(() {
                busy = true;
                error = null;
              });
              try {
                await widget.w.command('/users/${widget.staff.id}/password', {
                  'password': password.text,
                }, key: keyId);
                if (context.mounted) {
                  toast(
                    context,
                    'Temporary password set. Staff must sign in and choose a new password.',
                  );
                  Navigator.pop(context);
                }
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: Text(busy ? 'Updating…' : 'Set temporary password'),
    ),
    body: BodyList(
      children: [
        Text(
          widget.staff.text('displayName'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const InfoBox(
          'This signs the staff member out of existing sessions. Share the new temporary password privately; they must change it after sign-in. Existing passwords cannot be viewed.',
        ),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: password,
                  obscureText: true,
                  maxLength: 128,
                  validator: (v) => (v?.length ?? 0) >= 12
                      ? null
                      : 'Use at least 12 characters',
                  decoration: const InputDecoration(
                    labelText: 'New temporary password *',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: repeat,
                  obscureText: true,
                  validator: (v) =>
                      v == password.text ? null : 'Passwords must match',
                  decoration: const InputDecoration(
                    labelText: 'Repeat temporary password *',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
