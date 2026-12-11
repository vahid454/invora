import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../presentation/documents.dart';
import '../scanning/label_capture.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'inventory.dart';
import 'parties.dart';
import 'sales.dart';

class RepairsPage extends StatefulWidget {
  final Workspace w;
  final String initialStatus;
  const RepairsPage({super.key, required this.w, this.initialStatus = ''});
  @override
  State<RepairsPage> createState() => _RepairsPageState();
}

class _RepairsPageState extends State<RepairsPage> {
  late String status = widget.initialStatus;
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Repair desk',
    body: PagedRecords(
      workspace: widget.w,
      path: '/repairs',
      filters: {'status': status},
      searchLabel: 'Job, customer, phone, IMEI or model',
      header: [
        if (widget.w.can('repairs.create'))
          FilledButton.icon(
            onPressed: () => navigate(context, RepairEditor(w: widget.w)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Receive device'),
          ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in [
                '',
                'Received',
                'Diagnosing',
                'AwaitingApproval',
                'Approved',
                'Repairing',
                'Ready',
                'Delivered',
                'Cancelled',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      s.isEmpty
                          ? 'All jobs'
                          : s == 'AwaitingApproval'
                          ? 'Awaiting approval'
                          : s,
                    ),
                    selected: status == s,
                    onSelected: (_) => setState(() => status = s),
                  ),
                ),
            ],
          ),
        ),
      ],
      row: (c, r, reload) => MenuTile(
        title: '${r.text('number')} · ${r.text('model')}',
        subtitle:
            '${r.text('customerName')} · ${r.text('phone')}\n${r.text('status')} · estimate ${inr(r.money('estimate'))}',
        icon: Icons.build_circle_outlined,
        onTap: () async {
          await navigate(c, RepairDetail(w: widget.w, id: r.id));
          reload();
        },
      ),
    ),
  );
}

class RepairEditor extends StatefulWidget {
  final Workspace w;
  const RepairEditor({super.key, required this.w});
  @override
  State<RepairEditor> createState() => _RepairEditorState();
}

class _RepairEditorState extends State<RepairEditor> {
  final form = GlobalKey<FormState>(), keyId = newCommandId();
  final fields = {
    for (final k in [
      'model',
      'imei',
      'serial',
      'reportedIssue',
      'conditionNote',
      'accessories',
      'estimate',
    ])
      k: TextEditingController(),
  };
  Record? customer;
  String? due, error;
  bool busy = false;
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || customer == null) {
      setState(() => error = 'Choose a customer and complete device details.');
      return;
    }
    setState(() => busy = true);
    try {
      final r = Record(
        jsonOf(
          await widget.w.command('/repairs', {
            'branchId': widget.w.branchId,
            'customerId': customer!.id,
            'businessDate': today(),
            'dueDate': due,
            for (final e in fields.entries) e.key: e.value.text.trim(),
            'estimate': fieldMoney(fields['estimate']!).decimal,
          }, key: keyId),
        ),
      );
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => RepairDetail(w: widget.w, id: r.id),
          ),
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
    title: 'Receive repair device',
    busy: busy,
    bottom: FilledButton.icon(
      onPressed: busy ? null : save,
      icon: const Icon(Icons.check_rounded),
      label: const Text('Create repair job'),
    ),
    body: BodyList(
      children: [
        if (error != null) InfoBox(error!, error: true),
        const InfoBox(
          'This creates an intake record, not a sale or payment. Do not store device unlock PINs or passwords.',
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final c = await chooseParty(context, widget.w);
            if (c != null && mounted) setState(() => customer = c);
          },
          icon: const Icon(Icons.person_outline_rounded),
          label: Text(customer?.name ?? 'Find customer / add new'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final l = await captureBoxLabel(context);
            if (l != null && mounted) {
              setState(() {
                fields['model']!.text = l.get('name');
                fields['imei']!.text = l.get('imei1');
                fields['serial']!.text = l.get('serial');
              });
            }
          },
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Read device / box label'),
        ),
        const SizedBox(height: 12),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                for (final e in {
                  'model': 'Device / model *',
                  'imei': 'IMEI (optional)',
                  'serial': 'Serial (optional)',
                  'reportedIssue': 'Reported problem *',
                  'conditionNote': 'Condition / visible damage',
                  'accessories': 'Accessories received',
                  'estimate': 'Proposed estimate incl. GST (₹)',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: fields[e.key],
                      keyboardType: e.key == 'estimate'
                          ? decimalKeyboard
                          : e.key == 'imei'
                          ? TextInputType.number
                          : null,
                      minLines:
                          ['reportedIssue', 'conditionNote'].contains(e.key)
                          ? 2
                          : 1,
                      maxLines:
                          ['reportedIssue', 'conditionNote'].contains(e.key)
                          ? 4
                          : 1,
                      validator: (v) =>
                          ['model', 'reportedIssue'].contains(e.key)
                          ? requiredValue(v)
                          : e.key == 'estimate'
                          ? moneyError(v)
                          : e.key == 'imei' &&
                                (v?.isNotEmpty ?? false) &&
                                !RegExp(r'^\d{15}$').hasMatch(v!)
                          ? 'Enter 15 digits'
                          : null,
                      decoration: InputDecoration(labelText: e.value),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final d = await chooseDate(context, due ?? today());
            if (d != null && mounted) setState(() => due = d);
          },
          icon: const Icon(Icons.date_range_outlined),
          label: Text(
            due == null ? 'Delivery target (optional)' : displayDate(due!),
          ),
        ),
      ],
    ),
  );
}

Uint8List _conditionPhoto(Uint8List bytes) {
  var pic = image.decodeImage(bytes);
  if (pic == null || pic.width * pic.height > 30000000) {
    throw const FormatException('Use a smaller JPEG/PNG photo.');
  }
  pic = image.bakeOrientation(pic);
  pic = image.copyResize(
    pic,
    width: pic.width >= pic.height ? 800 : null,
    height: pic.height > pic.width ? 800 : null,
  );
  var result = Uint8List.fromList(image.encodeJpg(pic, quality: 60));
  if (result.length > 100000) {
    pic = image.copyResize(
      pic,
      width: pic.width >= pic.height ? 500 : null,
      height: pic.height > pic.width ? 500 : null,
    );
    result = Uint8List.fromList(image.encodeJpg(pic, quality: 45));
  }
  return result;
}

Future<Map<String, String>?> operationDialog(
  BuildContext context,
  String title,
  Map<String, String> labels, {
  Map<String, String> values = const {},
}) => showDialog<Map<String, String>>(
  context: context,
  builder: (_) =>
      _OperationDialog(title: title, labels: labels, values: values),
);

class _OperationDialog extends StatefulWidget {
  final String title;
  final Map<String, String> labels, values;
  const _OperationDialog({
    required this.title,
    required this.labels,
    required this.values,
  });
  @override
  State<_OperationDialog> createState() => _OperationDialogState();
}

class _OperationDialogState extends State<_OperationDialog> {
  late final fields = {
    for (final key in widget.labels.keys)
      key: TextEditingController(text: widget.values[key] ?? ''),
  };
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in fields.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: e.value,
                decoration: InputDecoration(labelText: widget.labels[e.key]),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, {
          for (final e in fields.entries) e.key: e.value.text.trim(),
        }),
        child: const Text('Confirm'),
      ),
    ],
  );
}

class RepairDetail extends StatelessWidget {
  final Workspace w;
  final String id;
  const RepairDetail({super.key, required this.w, required this.id});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Repair job',
    body: ResourceView(
      key: ValueKey(id),
      refreshToken: w.revision,
      load: () => w.api.get('/repairs/$id'),
      builder: (c, raw, reload) {
        final r = Record(jsonOf(raw)),
            closed = ['Delivered', 'Cancelled'].contains(r.text('status'));
        Future<void> send(String action, Json body) async {
          try {
            await w.command('/repairs/$id/$action', {
              'expectedRevision': r.integer('revision'),
              ...body,
            });
            reload();
          } catch (e) {
            if (c.mounted) toast(c, failureMessage(e));
          }
        }

        Future<void> addPhoto(ImageSource source) async {
          try {
            final file = await ImagePicker().pickImage(
              source: source,
              maxWidth: 1600,
              maxHeight: 1600,
              imageQuality: 75,
              requestFullMetadata: false,
            );
            if (file == null || !c.mounted) return;
            final bytes = await compute(
              _conditionPhoto,
              await file.readAsBytes(),
            );
            if (!c.mounted) return;
            final caption = await operationDialog(c, 'Condition photo', {
              'caption': 'Short description *',
            });
            if (caption == null || !c.mounted) return;
            await send('photos', {
              'base64': base64Encode(bytes),
              'contentType': 'image/jpeg',
              'caption': caption['caption'],
            });
          } catch (e) {
            if (c.mounted) toast(c, failureMessage(e));
          }
        }

        return BodyList(
          children: [
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Tag(
                        r.text('status') == 'AwaitingApproval'
                            ? 'Awaiting approval'
                            : r.text('status'),
                      ),
                      Text(
                        r.text('number'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    r.text('model'),
                    style: Theme.of(c).textTheme.titleLarge,
                  ),
                  Text('${r.text('customerName')} · ${r.text('phone')}'),
                  if (r.text('imei').isNotEmpty) Text('IMEI ${r.text('imei')}'),
                  if (r.text('serial').isNotEmpty)
                    Text('Serial ${r.text('serial')}'),
                  const Divider(),
                  Text(r.text('reportedIssue')),
                  KeyValue(
                    'Estimate · incl. GST',
                    inr(r.money('estimate')),
                    strong: true,
                  ),
                  KeyValue(
                    'Customer approval',
                    r.json['approvedEstimate'] == null
                        ? 'Not recorded'
                        : inr(r.money('approvedEstimate')),
                  ),
                  if (r.text('technicianName').isNotEmpty)
                    KeyValue('Technician', r.text('technicianName')),
                  if (r.text('dueDate').isNotEmpty)
                    KeyValue('Target', displayDate(r.text('dueDate'))),
                  if (r.text('conditionNote').isNotEmpty)
                    Text('Condition: ${r.text('conditionNote')}'),
                  if (r.text('accessories').isNotEmpty)
                    Text('Received: ${r.text('accessories')}'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => document(
                c,
                w,
                '/repairs/$id/pdf',
                'Repair ${r.text('number')}',
              ),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Print intake / estimate'),
            ),
            if (w.can('repairs.manage') && !closed) ...[
              const Section('Next action'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!r.flag('billedSaleId') && r.text('billedSaleId').isEmpty)
                    OutlinedButton(
                      onPressed: () async {
                        final v = await operationDialog(
                          c,
                          'Estimate / job note',
                          {
                            'estimate': 'New estimate incl. GST (₹)',
                            'note': 'Job note',
                          },
                          values: {'estimate': r.money('estimate').decimal},
                        );
                        if (v != null) await send('update', v);
                      },
                      child: const Text('Estimate / note'),
                    ),
                  if ([
                    'Received',
                    'Diagnosing',
                    'AwaitingApproval',
                    'Approved',
                  ].contains(r.text('status')))
                    FilledButton(
                      onPressed: () async {
                        final v = await operationDialog(
                          c,
                          'Record customer approval',
                          {
                            'customerName': 'Name of person who agreed *',
                            'channel':
                                'Channel: In person / Phone / WhatsApp *',
                            'note': 'Approval note',
                          },
                          values: {
                            'customerName': r.text('customerName'),
                            'channel': 'In person',
                          },
                        );
                        if (v != null) await send('approve-estimate', v);
                      },
                      child: const Text('Customer agreed'),
                    ),
                  OutlinedButton(
                    onPressed: () async {
                      try {
                        final people = recordsOf(
                          await w.api.get(
                            '/repairs/technicians',
                            query: w.query(),
                          ),
                        );
                        if (!c.mounted) return;
                        final chosen = await showDialog<Record>(
                          context: c,
                          builder: (d) => SimpleDialog(
                            title: const Text('Assign technician'),
                            children: [
                              for (final p in people)
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(d, p),
                                  child: Text(p.name),
                                ),
                            ],
                          ),
                        );
                        if (chosen != null) {
                          await send('update', {'technicianId': chosen.id});
                        }
                      } catch (e) {
                        if (c.mounted) toast(c, failureMessage(e));
                      }
                    },
                    child: const Text('Assign technician'),
                  ),
                  for (final next in switch (r.text('status')) {
                    'Received' => ['Diagnosing', 'AwaitingApproval'],
                    'Diagnosing' => ['AwaitingApproval'],
                    'Approved' => ['Repairing'],
                    'Repairing' => ['Ready'],
                    'Ready' => ['Delivered'],
                    _ => <String>[],
                  })
                    OutlinedButton(
                      onPressed: () async {
                        Json body = {'status': next};
                        if (next == 'Delivered') {
                          final v = await operationDialog(
                            c,
                            'Delivery acknowledgement',
                            {
                              'customerName': 'Received by *',
                              'note': 'Delivery note',
                            },
                            values: {'customerName': r.text('customerName')},
                          );
                          if (v == null) return;
                          body.addAll(v);
                        } else if (!await confirm(
                          c,
                          'Move to $next?',
                          r.text('number'),
                          'Confirm',
                        )) {
                          return;
                        }
                        await send('status', body);
                      },
                      child: Text(
                        next == 'AwaitingApproval'
                            ? 'Awaiting approval'
                            : 'Mark $next',
                      ),
                    ),
                  if (r.text('billedSaleId').isEmpty)
                    TextButton(
                      onPressed: () async {
                        final v = await operationDialog(c, 'Cancel job', {
                          'note': 'Cancellation reason *',
                        });
                        if (v != null) {
                          await send('status', {'status': 'Cancelled', ...v});
                        }
                      },
                      child: const Text('Cancel job'),
                    ),
                ],
              ),
              if (r.text('status') == 'Ready' &&
                  r.text('billedSaleId').isEmpty &&
                  w.can('sales.create'))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton.icon(
                    onPressed: () async {
                      try {
                        final response = Record(
                          jsonOf(
                            await w.command('/repairs/$id/prepare-invoice', {
                              'expectedRevision': r.integer('revision'),
                            }),
                          ),
                        );
                        final customer = await w.detail(
                          '/customers/${r.text('customerId')}',
                        );
                        if (!c.mounted) return;
                        await navigate(
                          c,
                          CheckoutPage(
                            w: w,
                            repairJobId: id,
                            initialCustomer: customer,
                            initial: StockSelection(
                              response.child('product'),
                              response.child('product'),
                              null,
                            ),
                          ),
                        );
                        reload();
                      } catch (e) {
                        if (c.mounted) toast(c, failureMessage(e));
                      }
                    },
                    icon: const Icon(Icons.receipt_long_outlined),
                    label: const Text('Create repair invoice · review first'),
                  ),
                ),
            ],
            if (r.text('billedSaleId').isNotEmpty) ...[
              const Section('Billing'),
              OutlinedButton.icon(
                onPressed: () => navigate(
                  c,
                  InvoiceDetail(w: w, id: r.text('billedSaleId')),
                ),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Open linked invoice'),
              ),
            ],
            const Section('Parts used'),
            for (final p in r.records('parts'))
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyValue(
                      p.name,
                      '${p.integer('quantity')} units',
                      strong: true,
                    ),
                    if (p.flag('returned')) const Tag('Unused · returned'),
                    if (p.flag('writtenOff'))
                      const Tag('Written off', color: Pro.red),
                    if (!closed &&
                        !p.flag('returned') &&
                        !p.flag('writtenOff') &&
                        r.text('billedSaleId').isEmpty &&
                        w.can('repairs.manage'))
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: () async {
                              if (!await confirm(
                                c,
                                'Return unused parts?',
                                'Confirm these parts were not used and physically returned to saleable stock.',
                                'Confirm unused',
                              )) {
                                return;
                              }
                              if (!c.mounted) return;
                              final v = await operationDialog(
                                c,
                                'Return reason',
                                {'reason': 'Reason *'},
                              );
                              if (v != null) {
                                await send('return-part', {
                                  'partId': p.id,
                                  'confirmUnused': true,
                                  ...v,
                                });
                              }
                            },
                            child: const Text('Return unused'),
                          ),
                          if (w.user.owner)
                            TextButton(
                              onPressed: () async {
                                final v = await operationDialog(
                                  c,
                                  'Write off damaged / used part',
                                  {
                                    'reason':
                                        'Reason for noncash inventory loss *',
                                  },
                                );
                                if (v != null) {
                                  await send('write-off-part', {
                                    'partId': p.id,
                                    ...v,
                                  });
                                }
                              },
                              child: const Text('Owner write-off'),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            if (!closed &&
                ['Approved', 'Repairing'].contains(r.text('status')) &&
                w.can('repairs.manage'))
              OutlinedButton.icon(
                onPressed: () async {
                  final stock = await navigate<StockSelection>(
                    c,
                    InventoryPage(w: w, choosing: true),
                  );
                  if (stock == null || !c.mounted) return;
                  if (stock.unitId != null ||
                      stock.product.flag('serialized')) {
                    toast(
                      c,
                      'Choose a counted spare part, not an identified device.',
                    );
                    return;
                  }
                  final v = await operationDialog(
                    c,
                    'Use spare part',
                    {'quantity': 'Quantity used *'},
                    values: {'quantity': '1'},
                  );
                  if (v != null) {
                    await send('parts', {
                      'productVariantId': stock.product.id,
                      'quantity': int.tryParse(v['quantity'] ?? '') ?? 0,
                    });
                  }
                },
                icon: const Icon(Icons.add_box_outlined),
                label: const Text('Use part from stock'),
              ),
            const Section('Condition photos'),
            for (final p in r.records('photos'))
              MenuTile(
                title: p.text('caption'),
                subtitle: displayDate(p.text('createdAtUtc')),
                icon: Icons.photo_outlined,
                onTap: () async {
                  try {
                    final photo = await w.detail('/repairs/$id/photos/${p.id}');
                    if (c.mounted) {
                      await showDialog(
                        context: c,
                        builder: (d) => AlertDialog(
                          title: Text(p.text('caption')),
                          content: Image.memory(
                            base64Decode(photo.text('base64')),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(d),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      );
                    }
                  } catch (e) {
                    if (c.mounted) toast(c, failureMessage(e));
                  }
                },
              ),
            if (r.records('photos').length < 3 && w.can('repairs.manage'))
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => addPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => addPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Choose photo'),
                  ),
                ],
              ),
            const Section('Job history'),
            for (final e in r.records('events'))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${e.text('kind')} · ${e.text('actorName')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(e.text('note')),
                      Text(
                        displayDateTime(e.text('createdAtUtc')),
                        style: const TextStyle(fontSize: 11),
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

class ShiftsPage extends StatelessWidget {
  final Workspace w;
  const ShiftsPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Staff shifts',
    body: PagedRecords(
      workspace: w,
      path: '/shifts',
      searchable: false,
      header: [
        FilledButton.icon(
          onPressed: () async {
            final values = await operationDialog(
              context,
              'Open my shift',
              {'openingCash': 'Opening cash in drawer (₹) *'},
              values: {'openingCash': '0.00'},
            );
            if (values == null) return;
            try {
              await w.command('/shifts', {'branchId': w.branchId, ...values});
              if (context.mounted) {
                toast(context, 'Shift opened.');
              }
            } catch (e) {
              if (context.mounted) toast(context, failureMessage(e));
            }
          },
          icon: const Icon(Icons.login_rounded),
          label: const Text('Open my shift'),
        ),
        const SizedBox(height: 12),
        const InfoBox(
          'Cash reconciliation uses actual cash entries recorded by this staff member during the shift. Shift figures are not the entire shop bank balance.',
        ),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tag(r.text('status')),
              KeyValue(
                r.text('staffName'),
                displayDate(r.text('openedAtUtc')),
                strong: true,
              ),
              KeyValue('Opening cash', inr(r.money('openingCash'))),
              if (r.text('status') == 'Closed') ...[
                KeyValue(
                  'Expected / actual',
                  '${inr(r.money('expectedCash'))} / ${inr(r.money('actualCash'))}',
                ),
                KeyValue(
                  'Difference',
                  inr(r.money('difference')),
                  strong: true,
                ),
              ],
              if (r.text('status') == 'Open')
                OutlinedButton(
                  onPressed: () async {
                    final v = await operationDialog(c, 'Close shift', {
                      'actualCash': 'Cash physically counted (₹) *',
                      'note': 'Closing note',
                    });
                    if (v != null) {
                      try {
                        await w.command('/shifts/${r.id}/close', {
                          'expectedRevision': r.integer('revision'),
                          ...v,
                        });
                        reload();
                      } catch (e) {
                        if (c.mounted) toast(c, failureMessage(e));
                      }
                    }
                  },
                  child: const Text('Count cash & close'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class OwnerReviewPage extends StatelessWidget {
  final Workspace w;
  const OwnerReviewPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: w.user.owner ? 'Owner review' : 'My review requests',
    body: PagedRecords(
      workspace: w,
      path: '/approvals',
      searchLabel: 'Staff, reason or request',
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  Tag(r.text('status')),
                  Tag(
                    r.text('kind') == 'SaleDiscount'
                        ? 'Sale discount'
                        : r.text('kind') == 'CollectionAttempt'
                        ? 'Collection attempt'
                        : r.text('kind') == 'ProductCorrection'
                        ? 'Product price / GST'
                        : 'Stock correction',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                r.text('requesterName'),
                style: Theme.of(c).textTheme.titleMedium,
              ),
              if (r.text('kind') == 'CollectionAttempt') ...[
                Text(
                  r.text('operation') == 'Payout reversal'
                      ? '${r.text('requesterName')} tried to reverse a payout of ${inr(r.money('amount'))} for ${r.text('customerName')}'
                      : '${r.text('requesterName')} tried to receive ${inr(r.money('amount'))} from ${r.text('customerName')}',
                ),
                Text(displayDateTime(r.text('createdAtUtc'))),
                const InfoBox(
                  'No money was posted. Acknowledging this notice does not collect money or grant staff collection permission.',
                ),
                if (w.user.owner)
                  TextButton.icon(
                    onPressed: () => navigate(
                      c,
                      PartyProfile(
                        w: w,
                        person: Record({
                          'id': r.text('customerId'),
                          'name': r.text('customerName'),
                        }),
                      ),
                    ),
                    icon: const Icon(Icons.person_outline),
                    label: const Text('Open customer · collect personally'),
                  ),
              ],
              Text(r.text('reason')),
              if (r.json['amount'] != null)
                KeyValue(
                  r.text('kind') == 'CollectionAttempt'
                      ? 'Attempted collection'
                      : 'Requested discount',
                  inr(r.money('amount')),
                ),
              if (r.text('reviewNote').isNotEmpty)
                Text('Owner note: ${r.text('reviewNote')}'),
              if (r.text('kind') == 'StockCorrection')
                Text(
                  r
                      .child('request')
                      .child('details')
                      .json
                      .entries
                      .map((e) => '${e.key}: ${e.value}')
                      .join(' · '),
                ),
              if (w.user.owner && r.text('status') == 'Pending')
                Wrap(
                  spacing: 8,
                  children: [
                    for (final action
                        in r.text('kind') == 'CollectionAttempt'
                            ? ['acknowledge']
                            : ['approve', 'reject'])
                      OutlinedButton(
                        onPressed: () async {
                          final v = await operationDialog(
                            c,
                            action == 'acknowledge'
                                ? 'Acknowledge collection attempt'
                                : action == 'approve'
                                ? 'Approve this exact request'
                                : 'Reject request',
                            {'note': 'Owner review note *'},
                          );
                          if (v == null) return;
                          try {
                            await w.command('/approvals/${r.id}/$action', {
                              'expectedRevision': r.integer('revision'),
                              ...v,
                            });
                            reload();
                          } catch (e) {
                            if (c.mounted) toast(c, failureMessage(e));
                          }
                        },
                        child: Text(
                          action == 'acknowledge'
                              ? 'Mark reviewed'
                              : action == 'approve'
                              ? 'Approve'
                              : 'Reject',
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
