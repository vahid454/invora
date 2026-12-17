import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';

import '../application/workspace.dart';
import '../data/device_contacts.dart';
import '../domain/contact_import.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;

class ContactImportPage extends StatefulWidget {
  final Workspace w;
  final Future<List<Json>> Function()? deviceReader;
  const ContactImportPage({super.key, required this.w, this.deviceReader});
  @override
  State<ContactImportPage> createState() => _ContactImportPageState();
}

class _ContactImportPageState extends State<ContactImportPage> {
  List<ImportContact> contacts = [];
  final selected = <int>{};
  final search = TextEditingController();
  bool busy = false;
  String source = '', progress = '';
  String? error;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void loaded(List<ImportContact> rows, String kind) {
    setState(() {
      contacts = rows;
      source = kind;
      selected.clear();
      error = null;
      progress =
          '${rows.length} contacts loaded locally. Review and select the people to add.';
    });
  }

  Future<void> fromDevice() async {
    final allowed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Read phone contacts?'),
        content: Text(
          'Invora will read names and phone numbers on this phone for review. Only selected contacts are checked and saved to ${widget.w.business.text('tradeName', 'this shop')}, including its reporting workbook and backups, after you choose Review and Import. Your phone contacts will not be changed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Read contacts'),
          ),
        ],
      ),
    );
    if (allowed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final rows = await (widget.deviceReader ?? DeviceContacts.read)();
      if (mounted) loaded(prepareContacts(rows), 'Device contacts');
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> fromFile() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Contacts CSV or vCard',
            extensions: ['csv', 'vcf', 'vcard'],
            mimeTypes: ['text/csv', 'text/vcard', 'text/x-vcard'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 2 * 1024 * 1024) {
        throw const FormatException(
          'Choose a contacts file smaller than 2 MB.',
        );
      }
      final content = await file.readAsString();
      if (mounted) {
        loaded(
          parseContactFile(content),
          content.trimLeft().toUpperCase().startsWith('BEGIN:VCARD')
              ? 'vCard'
              : 'CSV',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review() async {
    if (busy || selected.isEmpty) return;
    final owner = widget.w.user.id;
    bool active() => mounted && widget.w.api.user?.id == owner;
    final rows = selected.toList()..sort(), batches = <Json>[];
    var skipped = 0, invalid = 0, toCreate = 0, saved = 0;
    setState(() {
      busy = true;
      error = null;
      progress = 'Checking selected contacts…';
    });
    try {
      for (var offset = 0; offset < rows.length; offset += 50) {
        if (!active()) return;
        final payload = <String, dynamic>{
          'rows': rows
              .skip(offset)
              .take(50)
              .map((i) => contacts[i].data)
              .toList(),
          'source': source,
          'stateCode': widget.w.billing.text('stateCode'),
        };
        final result = Record(
          jsonOf(
            await widget.w.api.preview('/customers/import/quote', payload),
          ),
        );
        if (!active()) return;
        toCreate += result.integer('created');
        skipped += result.integer('skipped');
        invalid += result.integer('invalid');
        batches.add({
          'body': {...payload, 'importToken': result.text('importToken')},
          'key': newCommandId(),
          'create': result.integer('created'),
        });
        setState(
          () => progress =
              'Checked ${offset + result.records('rows').length} / ${rows.length} contacts',
        );
      }
      if (!mounted || !active()) return;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Confirm customer import'),
          content: Text(
            '$toCreate new customers\n$skipped existing / duplicate contacts skipped\n$invalid invalid contacts skipped\n\nExisting names, GST details, safety flags and balances stay intact. No money or messages are created.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: toCreate == 0 ? null : () => Navigator.pop(c, true),
              child: Text('Import $toCreate customers'),
            ),
          ],
        ),
      );
      if (proceed != true || !active()) return;
      for (final batch in batches) {
        if (!active()) return;
        if (batch['create'] == 0) continue;
        final result = Record(
          jsonOf(
            await widget.w.command(
              '/customers/import',
              jsonOf(batch['body']),
              key: batch['key'],
            ),
          ),
        );
        saved += result.integer('created');
        if (!active()) return;
        setState(() => progress = 'Saved $saved / $toCreate new customers');
      }
      if (active()) {
        setState(() {
          selected.clear();
          progress =
              'Import complete · $saved customers created. Re-importing the same numbers will skip existing customers.';
        });
      }
    } catch (e) {
      if (active()) {
        setState(
          () => error = 'Saved $saved customers so far. ${failureMessage(e)}',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final visible = List.generate(contacts.length, (i) => i)
        .where(
          (i) => '${contacts[i].name} ${contacts[i].phone}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
    final eligible = visible.where((i) => contacts[i].valid).toList(),
        chosen = eligible.where(selected.contains).length;
    return Screen(
      title: 'Import customers',
      bottom: FilledButton.icon(
        onPressed: busy || selected.isEmpty ? null : review,
        icon: const Icon(Icons.fact_check_outlined),
        label: Text(busy ? 'Working…' : 'Review ${selected.length} selected'),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Add contacts as customers. Review first; existing accounts are preserved.',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (DeviceContacts.available ||
                          widget.deviceReader != null)
                        OutlinedButton.icon(
                          onPressed: busy ? null : fromDevice,
                          icon: const Icon(Icons.contacts_outlined),
                          label: const Text('From phone'),
                        ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : fromFile,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('CSV / vCard file'),
                      ),
                    ],
                  ),
                  if (contacts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'CSV: name, phone, alternatePhone, address, email. Google Contacts CSV and UTF-8 vCard are supported.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  if (progress.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(progress),
                    ),
                  if (error != null) InfoBox(error!, error: true),
                  if (busy) const LinearProgressIndicator(),
                  if (contacts.isNotEmpty) ...[
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Find a loaded contact',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    Row(
                      children: [
                        Checkbox(
                          tristate: true,
                          value: chosen == 0
                              ? false
                              : chosen == eligible.length
                              ? true
                              : null,
                          onChanged: busy || eligible.isEmpty
                              ? null
                              : (_) => setState(() {
                                  if (chosen == eligible.length) {
                                    selected.removeAll(eligible);
                                  } else {
                                    selected.addAll(eligible);
                                  }
                                }),
                        ),
                        const Expanded(
                          child: Text('Select all matching valid contacts'),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(selected.clear),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                    Text(
                      '${selected.length} selected · ${contacts.where((r) => !r.valid).length} invalid / duplicate',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (contacts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Icon(
                  Icons.contact_page_outlined,
                  size: 48,
                  color: Pro.secondary(context),
                ),
              ),
            ),
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (c, index) {
              final i = visible[index], r = contacts[i];
              return CheckboxListTile(
                value: selected.contains(i),
                onChanged: busy || !r.valid
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          selected.add(i);
                        } else {
                          selected.remove(i);
                        }
                      }),
                title: Text(r.name.isEmpty ? 'Name missing' : r.name),
                subtitle: Text(
                  r.error ??
                      [
                        r.phone,
                        r.data['alternatePhone'],
                      ].where((v) => v != null && '$v'.isNotEmpty).join(' / '),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}
