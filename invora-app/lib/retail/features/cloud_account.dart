import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';

import '../data/cloud_gateway.dart';
import 'workbook_setup.dart';
import '../data/token_vault.dart';
import '../domain/records.dart';
import '../domain/gst_states.dart';
import '../application/workspace.dart';
import '../presentation/design.dart';
import '../presentation/async_views.dart';

class RegisterShopPage extends StatefulWidget {
  final TokenVault vault;
  const RegisterShopPage({super.key, required this.vault});
  @override
  State<RegisterShopPage> createState() => _RegisterShopPageState();
}

class _RegisterShopPageState extends State<RegisterShopPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      shop = TextEditingController(),
      phone = TextEditingController(),
      address = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      repeat = TextEditingController();
  String? stateCode;
  bool busy = false, created = false;
  String? error;
  @override
  void dispose() {
    for (final c in [name, shop, phone, address, email, password, repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> create() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.text.trim(),
        password: password.text,
      );
      await widget.vault.write(
        'invora-shop-registration',
        jsonEncode({
          'uid': result.user!.uid,
          'name': name.text.trim(),
          'shopName': shop.text.trim(),
          'phone': phone.text.trim(),
          'address': address.text.trim(),
          'stateCode': stateCode,
        }),
      );
      await result.user!.updateDisplayName(name.text.trim());
      await result.user!.sendEmailVerification();
      password.clear();
      repeat.clear();
      if (mounted) setState(() => created = true);
    } catch (e) {
      if (mounted) setState(() => error = cloudAuthMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    TextEditingController c,
    String label, {
    bool secret = false,
    TextInputType? keyboard,
    String? Function(String?)? validate,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: c,
      obscureText: secret,
      keyboardType: keyboard,
      validator: validate ?? requiredValue,
      decoration: InputDecoration(labelText: label),
    ),
  );
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Create your shop',
    busy: busy,
    body: BodyList(
      children: [
        Text(
          created ? 'Check your email' : 'A fresh start for your shop',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 12),
        Text(
          created
              ? 'Open the verification link sent to ${email.text.trim()}. Then return and sign in to finish opening your shop.'
              : 'One account for your phone and browser. Your shop records stay together.',
        ),
        const SizedBox(height: 24),
        if (error != null) InfoBox(error!, error: true),
        if (!created)
          Form(
            key: form,
            child: Panel(
              child: Column(
                children: [
                  field(name, 'Your full name'),
                  field(shop, 'Shop name'),
                  field(address, 'Shop address'),
                  DropdownButtonFormField<String>(
                    initialValue: stateCode,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Shop state'),
                    validator: requiredValue,
                    items: shopStates.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => stateCode = v),
                  ),
                  const SizedBox(height: 16),
                  field(
                    phone,
                    'Shop mobile number',
                    keyboard: TextInputType.phone,
                    validate: (v) =>
                        RegExp(r'^\+?[0-9 ]{10,16}$').hasMatch(v ?? '')
                        ? null
                        : 'Enter a valid mobile number.',
                  ),
                  field(
                    email,
                    'Email address',
                    keyboard: TextInputType.emailAddress,
                    validate: (v) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '')
                        ? null
                        : 'Enter a valid email.',
                  ),
                  field(
                    password,
                    'Password · at least 12 characters',
                    secret: true,
                    validate: (v) => (v?.length ?? 0) >= 12
                        ? null
                        : 'Use at least 12 characters.',
                  ),
                  field(
                    repeat,
                    'Confirm password',
                    secret: true,
                    validate: (v) =>
                        v == password.text ? null : 'Passwords do not match.',
                  ),
                  FilledButton(
                    onPressed: busy ? null : create,
                    child: Text(
                      busy
                          ? 'Creating account…'
                          : 'Create account & verify email',
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (created) ...[
          FilledButton.icon(
            onPressed: busy
                ? null
                : () async {
                    setState(() {
                      busy = true;
                      error = null;
                    });
                    try {
                      await FirebaseAuth.instance.currentUser?.reload();
                      if (FirebaseAuth.instance.currentUser?.emailVerified !=
                          true) {
                        throw const FormatException(
                          'Open the verification email first, then return here and continue.',
                        );
                      }
                      if (context.mounted) Navigator.pop(context, true);
                    } catch (e) {
                      if (mounted) setState(() => error = cloudAuthMessage(e));
                    } finally {
                      if (mounted) setState(() => busy = false);
                    }
                  },
            icon: const Icon(Icons.mark_email_read_outlined),
            label: const Text('I have verified my email · continue'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to sign in'),
          ),
        ],
        const SizedBox(height: 20),
        const Text(
          'Owner and staff access is checked on every financial action. No default passwords or shared setup keys.',
        ),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: () => launchUrl(
            Uri(
              scheme: 'mailto',
              path: 'vahidmansuri702@gmail.com',
              queryParameters: {'subject': 'Invora account support'},
            ),
          ),
          icon: const Icon(Icons.support_agent_outlined),
          label: const Text('Contact Invora support'),
        ),
      ],
    ),
  );
}

class CompleteShopPage extends StatefulWidget {
  final CloudGateway api;
  const CompleteShopPage({super.key, required this.api});
  @override
  State<CompleteShopPage> createState() => _CompleteShopPageState();
}

class _CompleteShopPageState extends State<CompleteShopPage> {
  final form = GlobalKey<FormState>();
  final shop = TextEditingController(),
      name = TextEditingController(),
      phone = TextEditingController(),
      address = TextEditingController();
  String? stateCode;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    shop.dispose();
    name.dispose();
    phone.dispose();
    address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Open your shop',
    busy: busy,
    body: BodyList(
      children: [
        const Text(
          'Your email is verified. Add your shop details to continue.',
        ),
        const SizedBox(height: 20),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Column(
            children: [
              for (final item in [
                (shop, 'Shop name'),
                (name, 'Your name'),
                (phone, 'Shop phone'),
                (address, 'Shop address'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TextFormField(
                    controller: item.$1,
                    validator: requiredValue,
                    decoration: InputDecoration(labelText: item.$2),
                  ),
                ),
              DropdownButtonFormField<String>(
                initialValue: stateCode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Shop state'),
                validator: requiredValue,
                items: shopStates.entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: (v) => setState(() => stateCode = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        setState(() => busy = true);
                        try {
                          await widget.api.registerShop({
                            'shopName': shop.text,
                            'name': name.text,
                            'phone': phone.text,
                            'address': address.text,
                            'stateCode': stateCode,
                          });
                          if (context.mounted) Navigator.pop(context, true);
                        } catch (e) {
                          if (mounted) {
                            setState(() => error = cloudAuthMessage(e));
                          }
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
                child: const Text('Create shop'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class SyncStatusPage extends StatelessWidget {
  final Workspace w;
  const SyncStatusPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Data & recovery',
    body: ResourceView(
      load: () => w.api.get('/sync/status'),
      builder: (context, value, reload) {
        final r = Record(jsonOf(value));
        return BodyList(
          children: [
            Text(
              'One shop. One record.',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'Firebase is the primary record. Sheets and encrypted recovery files are copies; failed copies never roll back a saved payment.',
            ),
            const SizedBox(height: 24),
            for (final item in [
              ('firebase', 'Primary database', 'ready'),
              ('sheets', 'Shop workbook', 'not_connected'),
              ('backup', '9 PM encrypted backup', 'not_configured'),
              ('offsite', 'Independent offsite copy', 'not_configured'),
            ])
              Panel(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    r.text(item.$1, item.$3) == 'synced' ||
                            r.text(item.$1, item.$3) == 'ready'
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_sync_outlined,
                  ),
                  title: Text(item.$2),
                  subtitle: Text(r.text(item.$1, item.$3).replaceAll('_', ' ')),
                ),
              ),
            const SizedBox(height: 16),
            if (w.user.owner && !w.api.isDemo) ...[
              OutlinedButton.icon(
                onPressed: () => navigate(context, WorkbookSetupPage(w: w)),
                icon: const Icon(Icons.table_chart_outlined),
                label: Text(
                  r.text('workbookUrl').isEmpty
                      ? 'Connect Google Sheets'
                      : 'Open shop workbook',
                ),
              ),
              if (r.text('workbookOwnerEmail').isNotEmpty)
                Text('Linked shop email: ${r.text('workbookOwnerEmail')}'),
              const SizedBox(height: 12),
            ],
            Text(
              'Last workbook sync: ${displayDateTime(r.text('lastSheetsSyncUtc', 'Not yet connected'))}',
            ),
            if (r.json.containsKey('currentRevision')) ...[
              const SizedBox(height: 8),
              KeyValue(
                'Saved database revision',
                '${r.integer('currentRevision')}',
              ),
              KeyValue(
                'Workbook revision',
                r.json.containsKey('lastMirroredRevision')
                    ? '${r.integer('lastMirroredRevision')}'
                    : 'Not confirmed',
              ),
              KeyValue(
                'Recovery snapshot revision',
                r.json.containsKey('lastBackupRevision')
                    ? '${r.integer('lastBackupRevision')}'
                    : 'Not confirmed',
              ),
            ],
            if (r.text('sheets') == 'pending')
              const InfoBox(
                'Your records are saved in Firebase. The workbook is catching up; it is not yet the latest copy.',
              ),
            if (r.text('sheets') == 'failed')
              InfoBox(
                r.text(
                  'lastSheetsError',
                  'Workbook sync failed. Saved Firebase records are retained; the worker will retry.',
                ),
                error: true,
              ),
            Text(
              'Last encrypted backup: ${displayDateTime(r.text('lastBackupUtc', 'Not yet configured'))}',
            ),
            Text(
              'Last independent offsite copy: ${displayDateTime(r.text('lastOffsiteUtc', 'Not yet confirmed'))}',
            ),
            Text(
              'Schedule: ${r.text('backupSchedule', 'Daily at 9 PM · India time')}',
            ),
            if (r.text('backupAttempt') == 'failed')
              InfoBox(
                r.text(
                  'lastBackupError',
                  'The latest backup attempt needs attention.',
                ),
                error: true,
              ),
            if (r.flag('backupBehind'))
              const InfoBox(
                'New changes are saved in Firebase. The next scheduled recovery file will include them.',
              ),
            if (r.text('offsite') == 'failed')
              const InfoBox(
                'The latest Backblaze copy failed. Check the independent copy separately from the private backup.',
                error: true,
              ),
            const SizedBox(height: 12),
            const InfoBox(
              'Automatic cloud backups do not automatically download onto every phone. Save an encrypted recovery file below for a copy on this device. Configured shop computers can also pull nightly cloud copies.',
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: reload,
              child: const Text('Refresh status'),
            ),
            if (w.user.owner) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => navigate(context, RecoveryExportPage(w: w)),
                icon: const Icon(Icons.enhanced_encryption_outlined),
                label: const Text('Save encrypted recovery file'),
              ),
            ],
            const SizedBox(height: 16),
            const InfoBox(
              'Deleting an app does not delete the shop database. Keep the recovery key outside your phone and test restoration. A phone cache or spreadsheet alone is not a complete backup.',
            ),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri(
                  scheme: 'mailto',
                  path: 'vahidmansuri702@gmail.com',
                  queryParameters: {'subject': 'Invora shop support'},
                ),
              ),
              icon: const Icon(Icons.support_agent_outlined),
              label: const Text('vahidmansuri702@gmail.com'),
            ),
          ],
        );
      },
    ),
  );
}

class RecoveryExportPage extends StatefulWidget {
  final Workspace w;
  const RecoveryExportPage({super.key, required this.w});
  @override
  State<RecoveryExportPage> createState() => _RecoveryExportPageState();
}

class _RecoveryExportPageState extends State<RecoveryExportPage> {
  final password = TextEditingController(), repeat = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    password.clear();
    repeat.clear();
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = Record(
        jsonOf(
          await widget.w.api.preview('/recovery/export', {
            'password': password.text,
          }),
        ),
      );
      password.clear();
      repeat.clear();
      final bytes = base64Decode(result.text('base64')),
          name = result.text('fileName', 'Invora-recovery.invora');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: 'application/octet-stream',
              name: name,
            ),
          ],
          fileNameOverrides: [name],
          title: 'Invora encrypted shop recovery',
        ),
      );
      if (mounted) {
        toast(
          context,
          'Recovery file prepared. Keep the saved file and recovery password separately.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = cloudAuthMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'Save shop recovery',
    busy: busy,
    body: BodyList(
      children: [
        Text(
          'Your shop, in one encrypted file.',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 16),
        const Text(
          'Choose a recovery password and save the file to your phone, computer or another drive. Keep the password separately. It is not saved in the app or in your pending actions.',
        ),
        const SizedBox(height: 24),
        if (error != null) InfoBox(error!, error: true),
        Form(
          key: form,
          child: Panel(
            child: Column(
              children: [
                TextFormField(
                  controller: password,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  validator: (v) => (v?.length ?? 0) >= 16
                      ? null
                      : 'Use at least 16 characters.',
                  decoration: const InputDecoration(
                    labelText: 'Recovery password',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: repeat,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  validator: (v) =>
                      v == password.text ? null : 'Passwords do not match.',
                  decoration: const InputDecoration(
                    labelText: 'Repeat recovery password',
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: busy ? null : save,
                  icon: const Icon(Icons.save_alt_outlined),
                  label: Text(
                    busy
                        ? 'Encrypting shop data…'
                        : 'Create & save recovery file',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const InfoBox(
          'This file contains your shop records. Login passwords are managed separately by Firebase and are not exported. Contact Invora support for a reviewed restore; importing a recovery file never overwrites a running shop automatically.',
        ),
      ],
    ),
  );
}
