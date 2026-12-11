import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/records.dart';
import 'design.dart';

Future<void> copyCustomerPhone(BuildContext context, Record person) async {
  final phones = [
    person.text('phone').trim(),
    person.text('alternatePhone').trim(),
  ].where((p) => p.isNotEmpty).toSet().toList();
  if (phones.isEmpty) {
    toast(context, 'No phone number saved for this customer.');
    return;
  }
  String? phone = phones.first;
  if (phones.length > 1) {
    phone = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Copy phone · ${person.name}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final p in phones)
              ListTile(
                title: Text(p),
                trailing: const Icon(Icons.copy_outlined),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
  }
  if (phone == null || !context.mounted) return;
  try {
    await Clipboard.setData(ClipboardData(text: phone));
    if (context.mounted) toast(context, 'Phone number copied');
  } catch (_) {
    if (context.mounted) toast(context, 'Could not copy. Please try again.');
  }
}

class CustomerPhoneCopy extends StatelessWidget {
  final Record person;
  final Widget child;
  const CustomerPhoneCopy({
    super.key,
    required this.person,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Long press to copy customer phone',
    onLongPress: () => copyCustomerPhone(context, person),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => copyCustomerPhone(context, person),
      child: child,
    ),
  );
}
