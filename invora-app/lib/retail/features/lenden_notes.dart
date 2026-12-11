import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;
import 'ledger.dart';

class LenDenNotesPage extends StatelessWidget {
  final Workspace w;
  final Record person;
  final bool returnToLedgerOnSave;
  const LenDenNotesPage({
    super.key,
    required this.w,
    required this.person,
    this.returnToLedgerOnSave = false,
  });
  @override
  Widget build(BuildContext context) => Screen(
    title: '${person.name} · notes',
    body: PagedRecords(
      workspace: w,
      path: '/customers/${person.id}/followups',
      searchLabel: 'Search existing notes',
      header: [
        if (w.canFollowUpLenDen)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () async {
                  final saved = await navigate<bool>(
                    context,
                    FollowUpPage(w: w, person: person),
                  );
                  if (saved == true &&
                      returnToLedgerOnSave &&
                      context.mounted) {
                    Navigator.pop(context, true);
                  }
                },
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('Add note / promise'),
              ),
              if (w.user.owner)
                OutlinedButton.icon(
                  onPressed: () =>
                      navigate(context, LedgerTimeline(w: w, person: person)),
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('Edit entry notes'),
                ),
            ],
          )
        else
          const InfoBox(
            'Ask the owner to enable notes and promises for your role.',
          ),
        const SizedBox(height: 12),
      ],
      row: (c, r, reload) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.text('kind')} · ${displayDate(r.text('createdAtUtc'))}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (r.text('note').isNotEmpty) Text(r.text('note')),
              if (r.text('promiseDate').isNotEmpty)
                Text('Promise · ${displayDate(r.text('promiseDate'))}'),
              if (r.text('lastNoteReason').isNotEmpty)
                Text(
                  'Correction reason: ${r.text('lastNoteReason')}',
                  style: const TextStyle(fontSize: 12),
                ),
              if (w.user.owner)
                TextButton.icon(
                  onPressed: () async {
                    final saved = await navigate<bool>(
                      c,
                      LenDenNoteEditor(w: w, record: r),
                    );
                    if (saved == true) {
                      if (returnToLedgerOnSave && context.mounted) {
                        Navigator.pop(context, true);
                      } else {
                        reload();
                      }
                    }
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit existing note'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class LenDenNoteEditor extends StatefulWidget {
  final Workspace w;
  final Record record;
  final bool ledgerEntry;
  const LenDenNoteEditor({
    super.key,
    required this.w,
    required this.record,
    this.ledgerEntry = false,
  });
  @override
  State<LenDenNoteEditor> createState() => _LenDenNoteEditorState();
}

class _LenDenNoteEditorState extends State<LenDenNoteEditor> {
  late final note = TextEditingController(text: widget.record.text('note'));
  final reason = TextEditingController(), form = GlobalKey<FormState>();
  final keyId = newCommandId();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Edit existing note',
    busy: busy,
    bottom: FilledButton(
      onPressed: busy || !widget.w.user.owner
          ? null
          : () async {
              if (!form.currentState!.validate()) return;
              setState(() {
                busy = true;
                error = null;
              });
              try {
                await widget.w.command(
                  widget.ledgerEntry
                      ? '/lenden/entries/${widget.record.id}/note'
                      : '/lenden/followups/${widget.record.id}',
                  {
                    'note': note.text.trim(),
                    'reason': reason.text.trim(),
                    'expectedRevision': widget.record.integer('revision'),
                  },
                  key: keyId,
                );
                if (context.mounted) {
                  toast(
                    context,
                    'Note updated. Previous text and reason are retained.',
                  );
                  Navigator.pop(context, true);
                }
              } catch (e) {
                if (mounted) setState(() => error = failureMessage(e));
              } finally {
                if (mounted) setState(() => busy = false);
              }
            },
      child: Text(busy ? 'Saving…' : 'Update existing note'),
    ),
    body: BodyList(
      children: [
        const InfoBox(
          'Change the existing text here. Add a separate note from the notes page when you want a new update. Money, original dates and issued invoices stay unchanged.',
        ),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: note,
                  validator: requiredValue,
                  maxLength: 2000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Existing note *',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: reason,
                  validator: requiredValue,
                  maxLength: 1000,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Reason for updating *',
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
