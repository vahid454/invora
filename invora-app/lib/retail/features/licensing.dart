import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import '../presentation/async_views.dart';
import '../presentation/design.dart';
import '../../inovra/domain/shop_models.dart' show newCommandId;

const _distribution = String.fromEnvironment(
  'INVORA_DISTRIBUTION',
  defaultValue: 'direct',
);

class LicenseBanner extends StatelessWidget {
  final Workspace w;
  const LicenseBanner({super.key, required this.w});
  @override
  Widget build(BuildContext c) {
    final l = w.license;
    if (!l.flag('enforced') ||
        (l.flag('writeAllowed') &&
            !['Grace', 'Trial'].contains(l.text('status')))) {
      return const SizedBox.shrink();
    }
    return Container(
      color: l.flag('writeAllowed')
          ? const Color(0xfffff3d9)
          : const Color(0xffffe6e3),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.verified_user_outlined, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l.flag('writeAllowed')
                  ? '${l.text('status') == 'Trial' ? 'Trial access' : 'License setup period'} ends ${displayDate(l.text(l.text('status') == 'Trial' ? 'trialUntilUtc' : 'graceUntilUtc').split('T').first)}.'
                  : 'License renewal needed. Your records remain available to view and export.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: () => navigate(c, ShopLicensePage(w: w)),
            child: const Text('License'),
          ),
        ],
      ),
    );
  }
}

class ShopLicensePage extends StatefulWidget {
  final Workspace w;
  const ShopLicensePage({super.key, required this.w});
  @override
  State<ShopLicensePage> createState() => _ShopLicensePageState();
}

class _ShopLicensePageState extends State<ShopLicensePage>
    with WidgetsBindingObserver {
  int refresh = 0;
  bool busy = false;
  String? error;
  String requestId = newCommandId();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy && mounted) {
      setState(() => refresh++);
    }
  }

  Future<Object?> load() async {
    final data = await widget.w.api.get('/licensing/status');
    widget.w.setLicense(Record(jsonOf(data)));
    return data;
  }

  Future<void> reconcile() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = await widget.w.api.preview('/licensing/reconcile', {});
      widget.w.setLicense(Record(jsonOf(value)));
      if (mounted) setState(() => refresh++);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pay() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final order = Record(
        jsonOf(
          await widget.w.api.send('/licensing/orders', {}, key: requestId),
        ),
      );
      final uri = Uri.parse(order.text('checkoutUrl'));
      if (uri.scheme != 'https' ||
          !{
            'invora-shop.web.app',
            'smartplaza-12656.web.app',
          }.contains(uri.host) ||
          !uri.path.startsWith('/api/v1/licensing/checkout/')) {
        throw const FormatException(
          'The checkout address could not be verified. Contact support.',
        );
      }
      if (!await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: kIsWeb ? '_self' : null,
      )) {
        throw const FormatException(
          'Could not open checkout. Check Pending actions before starting another payment.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Screen(
    title: 'License & renewal',
    busy: busy,
    body: ResourceView(
      refreshToken: refresh,
      load: load,
      builder: (ctx, raw, reload) {
        final l = Record(jsonOf(raw)),
            ready = l.flag('paymentsReady'),
            manualReady = l.flag('manualPaymentsReady'),
            owner = widget.w.user.owner,
            complimentary = l.flag('complimentary');
        final canCheckout = kIsWeb || _distribution != 'play';
        final manualPending = l
            .records('manualRequests')
            .any((r) => r.text('status') == 'Pending');
        return BodyList(
          children: [
            if (error != null) InfoBox(error!, error: true),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Tag(complimentary ? 'COMPLIMENTARY' : 'INVORA ANNUAL'),
                  const SizedBox(height: 14),
                  Text(
                    complimentary ? 'Free' : '₹499',
                    style: TextStyle(fontSize: 42, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    complimentary
                        ? 'Complimentary shop access · No renewal required'
                        : 'One shop · 12 months · No automatic renewal',
                  ),
                  const SizedBox(height: 18),
                  Text(switch (l.text('status')) {
                    'Complimentary' => 'Complimentary access enabled',
                    'Trial' => 'Extended trial access',
                    'Active' => 'Your shop license is active',
                    'Grace' => 'Existing shop setup period',
                    'Expired' => 'Your license has expired',
                    'PaymentRequired' => 'Activate your shop license',
                    _ =>
                      manualReady
                          ? 'Choose how to pay'
                          : 'Payments are being set up',
                  }, style: Theme.of(ctx).textTheme.titleMedium),
                  if (!complimentary && l.text('expiresAtUtc').isNotEmpty)
                    KeyValue(
                      'Valid until',
                      displayDate(l.text('expiresAtUtc').split('T').first),
                    ),
                  if (!complimentary && l.text('graceUntilUtc').isNotEmpty)
                    KeyValue(
                      'Setup access until',
                      displayDate(l.text('graceUntilUtc').split('T').first),
                    ),
                  if (!complimentary && l.text('trialUntilUtc').isNotEmpty)
                    KeyValue(
                      'Trial access until',
                      displayDate(l.text('trialUntilUtc').split('T').first),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Billing & GST • Stock & IMEI • Customers & LenDen • Reports • Staff controls',
                  ),
                  const SizedBox(height: 16),
                  if (widget.w.api.isDemo)
                    const InfoBox(
                      'Demo shop only. No real payment can be taken here.',
                    )
                  else if (complimentary)
                    const InfoBox(
                      'No payment is required while your verified shop-owner email is on the complimentary list. Staff permissions remain unchanged.',
                    )
                  else if (!ready && !manualReady)
                    const InfoBox(
                      'Online payments are not live yet. Existing shop access is unchanged while Invora completes payment setup.',
                    )
                  else if (l.text('mode') == 'test')
                    const InfoBox(
                      'Razorpay is in TEST mode and cannot activate live access. UPI QR payments are real and require receipt verification.',
                    ),
                  if (!owner && !complimentary)
                    const InfoBox(
                      'Only the shop owner can purchase or renew the license.',
                    ),
                  if (owner && canCheckout && !complimentary) ...[
                    const Section('Choose payment method'),
                    OutlinedButton.icon(
                      onPressed:
                          busy ||
                              !manualReady ||
                              manualPending ||
                              widget.w.api.isDemo
                          ? null
                          : () async {
                              await navigate(
                                ctx,
                                ManualLicensePaymentPage(w: widget.w),
                              );
                              if (mounted) setState(() => refresh++);
                            },
                      icon: const Icon(Icons.qr_code_rounded),
                      label: Text(
                        manualPending
                            ? 'UPI payment awaiting review'
                            : 'UPI QR · ₹499',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'QR payments activate after our team verifies receipt. Keep your 12-digit UPI reference.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (owner && canCheckout && !complimentary)
                    FilledButton.icon(
                      onPressed: busy || !ready || widget.w.api.isDemo
                          ? null
                          : pay,
                      icon: const Icon(Icons.lock_outline_rounded),
                      label: Text(
                        l.text('status') == 'Active'
                            ? 'Razorpay · Renew for ₹499'
                            : 'Razorpay · Pay ₹499',
                      ),
                    ),
                  if (owner && canCheckout && !ready && !complimentary)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Razorpay automatic activation will be available after merchant setup.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  if (owner && !canCheckout && !complimentary)
                    const InfoBox(
                      'Purchases are unavailable in this app distribution. Contact Invora support for license assistance.',
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : ready && owner && !widget.w.api.isDemo
                        ? reconcile
                        : () => setState(() => refresh++),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Refresh payment status'),
                  ),
                  const SizedBox(height: 12),
                  if (!complimentary)
                    const Text(
                      'Razorpay payments are verified automatically. UPI QR payments require our team to confirm receipt. A screenshot or submitted reference alone does not activate access. Your shop data is preserved after expiry.',
                      style: TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (l.records('manualRequests').isNotEmpty) ...[
              const Section('UPI payment requests'),
              for (final r in l.records('manualRequests'))
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyValue('Status', r.text('status'), strong: true),
                      SelectableText('UPI reference: ${r.text('reference')}'),
                      if (r.text('status') == 'Pending')
                        const Text(
                          'Awaiting receipt verification. Please do not pay again.',
                          style: TextStyle(fontSize: 12),
                        ),
                      if (r.text('reviewNote').isNotEmpty)
                        Text(r.text('reviewNote')),
                    ],
                  ),
                ),
            ],
            if (l.records('history').isNotEmpty) ...[
              const Section('License payments'),
              for (final p in l.records('history'))
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyValue('Annual license', '₹499.00', strong: true),
                      KeyValue(
                        'Status',
                        '${p.text('status')} · ${p.text('mode')}',
                      ),
                      KeyValue(
                        'Confirmed',
                        displayDate(p.text('paidAtUtc').split('T').first),
                      ),
                      SelectableText(
                        'Payment ${p.id}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      SelectableText(
                        'Order ${p.text('orderId')}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
            InfoBox(
              complimentary
                  ? 'Need help? vahidmansuri702@gmail.com\nComplimentary access is controlled by the platform owner in Firebase.'
                  : 'Need help? vahidmansuri702@gmail.com\nRenewing an active license adds one year after its current expiry. There are no recurring bank debits.',
            ),
          ],
        );
      },
    ),
  );
}

class ManualLicensePaymentPage extends StatefulWidget {
  final Workspace w;
  const ManualLicensePaymentPage({super.key, required this.w});
  @override
  State<ManualLicensePaymentPage> createState() =>
      _ManualLicensePaymentPageState();
}

class _ManualLicensePaymentPageState extends State<ManualLicensePaymentPage> {
  final reference = TextEditingController();
  final requestId = newCommandId();
  bool busy = false, sent = false;
  String? error;
  @override
  void dispose() {
    reference.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final value = reference.text.trim().replaceAll(RegExp(r'[ -]'), '');
    if (!RegExp(r'^\d{12}$').hasMatch(value)) {
      setState(
        () => error =
            'Enter the 12-digit UPI reference / UTR from your payment app.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.w.api.send('/licensing/manual-claims', {
        'reference': value,
      }, key: requestId);
      if (mounted) setState(() => sent = true);
      await widget.w.refreshLicense();
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Screen(
    title: 'UPI QR payment',
    busy: busy,
    body: ResourceView(
      load: () => widget.w.api.get('/licensing/manual-qr'),
      builder: (c, raw, reload) {
        final data = Record(jsonOf(raw));
        return BodyList(
          children: [
            if (error != null) InfoBox(error!, error: true),
            if (!sent)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '₹499 · One year',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      data.text('payeeName'),
                      style: Theme.of(c).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    SelectableText(data.text('upiId')),
                    const SizedBox(height: 16),
                    if (data.text('qrBase64').isNotEmpty)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: Image.memory(
                            base64Decode(data.text('qrBase64')),
                            semanticLabel:
                                'UPI payment QR for 499 rupees to ${data.text('payeeName')}',
                            errorBuilder: (c, e, s) => const InfoBox(
                              'QR image could not load. Use the UPI ID below.',
                              error: true,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    const InfoBox(
                      'Check that your payment app shows the receiving name above and exactly ₹499. Do not pay if the recipient differs.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: data.text('upiId')),
                          ),
                          icon: const Icon(Icons.copy_outlined),
                          label: const Text('Copy UPI ID'),
                        ),
                        if (!kIsWeb)
                          FilledButton.icon(
                            onPressed: busy
                                ? null
                                : () async {
                                    final uri = Uri.parse(data.text('upiUri'));
                                    if (uri.scheme != 'upi' ||
                                        uri.host != 'pay') {
                                      return;
                                    }
                                    try {
                                      if (!await launchUrl(
                                            uri,
                                            mode:
                                                LaunchMode.externalApplication,
                                          ) &&
                                          c.mounted) {
                                        toast(
                                          c,
                                          'No UPI app opened. Use the QR or copy the UPI ID.',
                                        );
                                      }
                                    } catch (_) {
                                      if (c.mounted) {
                                        toast(
                                          c,
                                          'Use the QR or copy the UPI ID.',
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.open_in_new_rounded),
                            label: const Text('Open UPI app'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            if (sent)
              const InfoBox(
                'Payment reference submitted. Your license activates after our team verifies the bank receipt. Please do not pay again. You can check the status in License & renewal.',
              )
            else if (!sent)
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Already paid?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reference,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      maxLength: 16,
                      decoration: const InputDecoration(
                        labelText: 'UPI reference / UTR (12 digits)',
                        helperText: 'From your successful payment details',
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(
                        busy
                            ? 'Submitting…'
                            : 'Submit payment for verification',
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'This submits a request; it does not confirm that we received the money.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}
