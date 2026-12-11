/// Simple bundles over the existing server permissions. Sensitive money rights
/// deliberately remain separate and old custom selections are never expanded.
const staffPermissionGroups = <String, Set<String>>{
  'Billing & customers': {
    'sales.view',
    'sales.create',
    'lenden.create',
    'inventory.view',
    'customers.view',
    'customers.manage',
    'customers.credit.view',
    'payments.view',
    'payments.create',
  },
  'Stock & purchases': {
    'inventory.view',
    'inventory.create',
    'inventory.adjust',
    'inventory.transfer',
    'purchase.view',
    'purchase.create',
    'supplier.view',
    'supplier.manage',
    'used-devices.manage',
  },
  'Repairs': {'repairs.view', 'repairs.create', 'repairs.manage'},
  'Reports': {'reports.view', 'reports.export', 'audit.view'},
  'Expenses': {'expenses.view', 'expenses.create'},
};
const staffGroupDescriptions = {
  'Billing & customers': 'Create bills, receive money with new bills, add customers and new LenDen entries; view existing dues.',
  'Stock & purchases':
      'Add models, receive stock, manage suppliers, purchases and used phones.',
  'Repairs': 'Receive devices, update jobs and manage repair delivery.',
  'Reports': 'View business reports, exports and staff activity.',
  'Expenses': 'Record and view shop expenses.',
};
bool? permissionGroupValue(Set<String> selected, Set<String> group) {
  final n = group.where(selected.contains).length;
  return n == 0
      ? false
      : n == group.length
      ? true
      : null;
}

/// A shared dependency stays selected when another enabled group still needs it.
void changePermissionGroup(Set<String> selected, String name, bool enable) {
  final group = staffPermissionGroups[name]!;
  if (enable) {
    selected.addAll(group);
    return;
  }
  final activeOthers = staffPermissionGroups.entries
      .where(
        (g) => g.key != name && permissionGroupValue(selected, g.value) == true,
      )
      .toList();
  selected.removeAll(group);
  for (final other in activeOthers) {
    selected.addAll(other.value);
  }
}
