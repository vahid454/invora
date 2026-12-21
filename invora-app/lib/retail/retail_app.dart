import 'dart:convert';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'application/workspace.dart';
import 'data/api_gateway.dart';
import 'data/token_vault.dart';
import 'data/cloud_gateway.dart';
import 'features/cloud_account.dart';
import 'features/licensing.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'data/demo_gateway.dart';
import 'domain/gateway.dart';
import 'domain/records.dart';
import 'presentation/design.dart';
import 'presentation/workspace_views.dart';
import 'presentation/async_views.dart';
import 'features/inventory.dart';
import 'features/parties.dart';
import 'features/purchases.dart';
import 'features/sales.dart';
import 'features/quotations.dart';
import 'features/operations.dart';
import 'features/business_workspace.dart';
import 'features/ledger.dart';
import 'features/used_phones.dart';
import 'features/reports.dart';
import 'features/settings_staff.dart';

class RetailApp extends StatefulWidget {
  final TokenVault? vault;
  final RetailGateway? initialGateway;
  const RetailApp({super.key, this.vault, this.initialGateway});
  @override
  State<RetailApp> createState() => _RetailAppState();
}

class _RetailAppState extends State<RetailApp> {
  late final TokenVault vault = widget.vault ?? const DeviceVault();
  final navigatorKey = GlobalKey<NavigatorState>();
  late final appearance = AppearanceController(vault);
  void bind(RetailGateway api) {
    if (api is ApiGateway) {
      api.onSessionExpired = () {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          navigatorKey.currentState?.popUntil((route) => route.isFirst);
          setState(() {
            gateway = null;
            error =
                'Your session expired or access changed. Please sign in again.';
          });
        });
      };
    }
  }

  RetailGateway? gateway;
  Workspace? _workspace;
  Workspace workspaceFor(RetailGateway api) {
    if (_workspace == null ||
        !identical(_workspace!.api, api) ||
        _workspace!.closed) {
      _workspace = Workspace(api);
    }
    return _workspace!;
  }

  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    unawaited(appearance.restore());
    restore();
  }

  Future<void> restore() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final initial = widget.initialGateway;
      if (initial != null) {
        gateway = initial;
      } else {
        if (Firebase.apps.isNotEmpty) {
          final api = CloudGateway(vault: vault);
          if (await api.restore()) {
            gateway = api;
            bind(api);
          } else {
            api.dispose();
          }
        }
      }
    } catch (e) {
      error = cloudAuthMessage(e);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> leave() async {
    try {
      await gateway?.logout();
      gateway?.dispose();
      if (mounted) setState(() => gateway = null);
    } catch (e) {
      if (mounted) setState(() => error = failureMessage(e));
      rethrow;
    }
  }

  @override
  void dispose() {
    gateway?.dispose();
    appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppearanceScope(
    controller: appearance,
    child: ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => MaterialApp(
        locale: const Locale('en', 'GB'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en', 'GB')],
        navigatorKey: navigatorKey,
        title: 'Invora',
        debugShowCheckedModeBanner: false,
        theme: Pro.theme,
        darkTheme: Pro.darkTheme,
        themeMode: appearance.mode,
        themeAnimationDuration:
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations
            ? Duration.zero
            : Ui.motion,
        home: loading
            ? const _OpeningShop()
            : gateway != null
            ? gateway!.user?.requiresPasswordChange == true
                  ? PasswordPage(
                      w: Workspace(gateway!),
                      requiredChange: true,
                      onLogout: leave,
                      onChanged: () async {
                        if (mounted) setState(() {});
                      },
                    )
                  : ShopShell(
                      key: ObjectKey(gateway),
                      w: workspaceFor(gateway!),
                      onLogout: leave,
                    )
            : LoginPage(
                vault: vault,
                initialError: error,
                onConnected: (api) => setState(() {
                  gateway = api;
                  bind(api);
                  error = null;
                }),
              ),
      ),
    ),
  );
}

class _OpeningShop extends StatelessWidget {
  const _OpeningShop();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Brand(),
            SizedBox(height: 20),
            SizedBox(
              width: 152,
              child: LinearProgressIndicator(
                minHeight: 3,
                semanticsLabel: 'Opening Invora',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class LoginPage extends StatefulWidget {
  final TokenVault vault;
  final String? initialError;
  final ValueChanged<RetailGateway> onConnected;
  const LoginPage({
    super.key,
    required this.vault,
    required this.onConnected,
    this.initialError,
  });
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final form = GlobalKey<FormState>();
  final login = TextEditingController(), password = TextEditingController();
  bool busy = false, obscure = true;
  String? error;
  @override
  void initState() {
    super.initState();
    error = widget.initialError;
  }

  @override
  void dispose() {
    login.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> signIn({bool resume = false}) async {
    if (busy || (!resume && !form.currentState!.validate())) return;
    setState(() {
      busy = true;
      error = null;
    });
    CloudGateway? api;
    try {
      api = CloudGateway(vault: widget.vault);
      try {
        if (resume) {
          await api.loadProfile();
        } else {
          await api.login(login.text, password.text);
        }
      } on RetailFailure catch (e) {
        if (e.status != 428) rethrow;
        final pending = await widget.vault.read('invora-shop-registration');
        final draft = pending == null
            ? <String, dynamic>{}
            : jsonOf(jsonDecode(pending));
        if (draft['uid'] == api.auth.currentUser?.uid) {
          await api.registerShop(draft);
          await widget.vault.remove('invora-shop-registration');
        } else {
          if (!mounted) return;
          final completed = await navigate<bool>(
            context,
            CompleteShopPage(api: api),
          );
          if (completed != true) return;
        }
      }
      password.clear();
      if (mounted) widget.onConnected(api);
    } catch (e) {
      api?.dispose();
      if (mounted) {
        setState(() => error = cloudAuthMessage(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Ui.duration(context),
                curve: Curves.easeOutCubic,
                builder: (_, value, child) => Transform.translate(
                  offset: Offset(0, (1 - value) * 10),
                  child: child,
                ),
                child: const Brand(),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF093D38), Color(0xFF087469)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      color: Color(0xFFADFFDB),
                      size: 32,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'One shop.\nEverything in hand.',
                      style: TextStyle(
                        fontSize: 27,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.8,
                        color: Pro.isDark(context)
                            ? Pro.text(context)
                            : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                padding: const EdgeInsets.all(18),
                child: Form(
                  key: form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Welcome back',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Pro.text(context),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (error != null) InfoBox(error!, error: true),
                      TextFormField(
                        enabled: !busy,
                        controller: login,
                        autofillHints: const [AutofillHints.username],
                        validator: requiredValue,
                        decoration: const InputDecoration(
                          labelText: 'Email or staff mobile number',
                          hintText: 'you@example.com / mobile number',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        enabled: !busy,
                        controller: password,
                        autofillHints: const [AutofillHints.password],
                        obscureText: obscure,
                        validator: requiredValue,
                        onFieldSubmitted: (_) => signIn(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.key_outlined),
                          suffixIcon: IconButton(
                            tooltip: obscure
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () => setState(() => obscure = !obscure),
                            icon: Icon(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      FilledButton.icon(
                        onPressed: busy ? null : () => signIn(),
                        icon: busy
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.arrow_forward_rounded),
                        label: Text(busy ? 'Signing in…' : 'Open my shop'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final verified = await navigate<bool>(
                              context,
                              RegisterShopPage(vault: widget.vault),
                            );
                            if (verified == true && mounted) {
                              await signIn(resume: true);
                            }
                          },
                    child: const Text('Create shop account'),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final email = login.text.trim();
                            if (!email.contains('@')) {
                              setState(
                                () => error = 'Enter your email address first.',
                              );
                              return;
                            }
                            try {
                              await FirebaseAuth.instance
                                  .sendPasswordResetEmail(email: email);
                              if (context.mounted) {
                                toast(
                                  context,
                                  'If this account exists, a password reset email will arrive shortly.',
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => error = cloudAuthMessage(e));
                              }
                            }
                          },
                    child: const Text('Forgot password?'),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final user = FirebaseAuth.instance.currentUser;
                            if (user == null) {
                              setState(
                                () => error = 'Sign in first to resend the verification email.',
                              );
                              return;
                            }
                            try {
                              await user.sendEmailVerification();
                              if (context.mounted) {
                                toast(
                                  context,
                                  'Verification email sent. Check your inbox and spam folder.',
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => error = cloudAuthMessage(e));
                              }
                            }
                          },
                    child: const Text('Resend verification'),
                  ),
                ],
              ),
              if (Firebase.apps.isNotEmpty &&
                  FirebaseAuth.instance.currentUser != null)
                TextButton.icon(
                  onPressed: busy ? null : () => signIn(resume: true),
                  icon: const Icon(Icons.mark_email_read_outlined),
                  label: const Text('I have verified my email · continue'),
                ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => widget.onConnected(DemoGateway()),
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Explore demo shop'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Sign in on any phone or browser to open the same shop. Internet is required to post stock and money safely.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 18),
              const Text(
                'INVORA 3.15.2 · YOUR SHOP, CONNECTED',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, letterSpacing: 1.2),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ShopShell extends StatefulWidget {
  final Workspace w;
  final Future<void> Function() onLogout;
  const ShopShell({super.key, required this.w, required this.onLogout});
  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final _tabMotion = AnimationController(
    vsync: this,
    duration: Ui.motion,
    value: 1,
  );
  late final _tabOffset = Tween<Offset>(
    begin: const Offset(0, .012),
    end: Offset.zero,
  ).animate(_tabMotion.drive(CurveTween(curve: Curves.easeOutCubic)));
  Timer? reviewTimer;
  bool foreground = true, railExpanded = true;
  int tab = 0;
  String _pageBranch = '';
  final _visitedTabs = <int>{0};
  void selectTab(int value) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (value == tab) return;
    if (_visitedTabs.contains(value)) widget.w.revalidate();
    if (MediaQuery.disableAnimationsOf(context)) {
      _tabMotion.value = 1;
    } else {
      _tabMotion.forward(from: 0);
    }
    setState(() {
      tab = value;
      _visitedTabs.add(value);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.w.load().then((_) {
      if (!mounted) return;
      widget.w.refreshOwnerReviews();
      if (widget.w.api.user?.owner == true) {
        reviewTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (foreground) widget.w.refreshOwnerReviews();
        });
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {
      widget.w.revalidate(force: true);
      widget.w.refreshOwnerReviews();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    reviewTimer?.cancel();
    _tabMotion.dispose();
    widget.w.dispose();
    super.dispose();
  }

  void page(Widget child) => navigate(context, child);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.w,
    builder: (c, _) {
      final w = widget.w;
      if (w.loading) {
        return const _OpeningShop();
      }
      if (w.error != null) {
        return Screen(
          title: 'Open your shop',
          body: Empty(
            title: 'Connection needs attention',
            message: w.error!,
            icon: Icons.cloud_off_outlined,
            action: Column(
              children: [
                FilledButton(onPressed: w.load, child: const Text('Reconnect')),
                TextButton(
                  onPressed: () async {
                    try {
                      await widget.onLogout();
                    } catch (e) {
                      if (c.mounted) toast(c, failureMessage(e));
                    }
                  },
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        );
      }
      if (_pageBranch != w.branchId) {
        _pageBranch = w.branchId;
        _visitedTabs
          ..clear()
          ..add(tab);
      }
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF093D38),
          foregroundColor: Colors.white,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                w.business.text('tradeName', 'Invora'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                'Invora · ${w.branchName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: const Color(0xFFADE8D9)),
              ),
            ],
          ),
          actions: [
            if (w.user.owner)
              IconButton(
                tooltip: 'Owner review · ${w.pendingOwnerReviews} pending',
                onPressed: () => page(OwnerReviewPage(w: w)),
                icon: Badge(
                  isLabelVisible: w.pendingOwnerReviews > 0,
                  label: Text('${w.pendingOwnerReviews}'),
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
            IconButton(
              tooltip: 'Pending actions',
              onPressed: () => page(PendingPage(w: w)),
              icon: const Icon(Icons.sync_outlined),
            ),
            PopupMenuButton<String>(
              tooltip: 'Shop / branch',
              onSelected: w.selectBranch,
              itemBuilder: (_) => w.branches
                  .map((b) => PopupMenuItem(value: b.id, child: Text(b.name)))
                  .toList(),
              icon: const Icon(Icons.store_outlined),
            ),
          ],
        ),
        drawer: Drawer(
          child: SafeArea(
            child: Builder(
              builder: (drawerContext) {
                void open(Widget child) {
                  Scaffold.of(drawerContext).closeDrawer();
                  page(child);
                }

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ShopIdentity(
                      name: w.business.text('tradeName', 'Invora'),
                      detail:
                          '${w.user.name} · ${w.user.owner ? 'Owner' : 'Staff'}\n${w.branchName}',
                    ),
                    const SizedBox(height: 16),
                    for (final entry in [
                      ('Overview', Icons.space_dashboard_outlined, 0),
                      ('Stock', Icons.inventory_2_outlined, 1),
                      ('Sell', Icons.point_of_sale_outlined, 2),
                      ('LenDen', Icons.swap_horiz_outlined, 3),
                      ('Workspace', Icons.grid_view_outlined, 4),
                    ])
                      ListTile(
                        selected: tab == entry.$3,
                        selectedColor: Pro.blue,
                        selectedTileColor: Pro.blue.withValues(alpha: .08),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: Icon(entry.$2),
                        title: Text(entry.$1),
                        onTap: () {
                          Scaffold.of(drawerContext).closeDrawer();
                          selectTab(entry.$3);
                        },
                      ),
                    const Divider(height: 32),
                    ShortcutGrid(
                      surface: false,
                      actions: [
                        if (w.can('sales.view'))
                          ShopShortcut(
                            'Invoices',
                            Icons.receipt_long_rounded,
                            () => open(InvoicesPage(w: w)),
                          ),
                        if (w.can('customers.view'))
                          ShopShortcut(
                            'Customers',
                            Icons.people_alt_rounded,
                            () => open(PartiesPage(w: w)),
                          ),
                        if (w.can('reports.view'))
                          ShopShortcut(
                            'Reports',
                            Icons.bar_chart_rounded,
                            () => open(ReportsPage(w: w)),
                          ),
                        if (w.can('business.settings'))
                          ShopShortcut(
                            'Settings',
                            Icons.settings_rounded,
                            () => open(ShopSettingsPage(w: w)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.sync_outlined),
                      title: const Text('Pending actions'),
                      onTap: () => open(PendingPage(w: w)),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Invora · Your shop, connected',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        body: Row(
          children: [
            if (MediaQuery.sizeOf(context).width >= Ui.desktop)
              NavigationRail(
                extended: railExpanded,
                minExtendedWidth: 228,
                leading: IconButton(
                  tooltip: railExpanded
                      ? 'Collapse navigation'
                      : 'Expand navigation',
                  onPressed: () => setState(() => railExpanded = !railExpanded),
                  icon: Icon(
                    railExpanded ? Icons.menu_open_rounded : Icons.menu_rounded,
                  ),
                ),
                selectedIndex: tab,
                onDestinationSelected: (v) => selectTab(v),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.space_dashboard_outlined),
                    label: Text('Overview'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.inventory_2_outlined),
                    label: Text('Inventory'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.point_of_sale_outlined),
                    label: Text('Sales & invoices'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.swap_horiz_outlined),
                    label: Text('LenDen'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    label: Text('Workspace'),
                  ),
                ],
              ),
            Expanded(
              child: Column(
                children: [
                  LicenseBanner(w: w),
                  if (w.api.isDemo)
                    Container(
                      width: double.infinity,
                      color: Pro.caution(context).withValues(alpha: .1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      child: Text(
                        'DEMO SHOP · Training data only · Resets when closed',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Pro.caution(context),
                        ),
                      ),
                    ),
                  Expanded(
                    child: SlideTransition(
                      position: _tabOffset,
                      child: IndexedStack(
                        key: ValueKey(w.branchId),
                        index: tab,
                        children: [
                          for (var pageIndex = 0; pageIndex < 5; pageIndex++)
                            !_visitedTabs.contains(pageIndex)
                                ? const SizedBox.shrink()
                                : TickerMode(
                                    enabled: pageIndex == tab,
                                    child: switch (pageIndex) {
                                      0 =>
                                        w.can('reports.view')
                                            ? OverviewPage(
                                                w: w,
                                                sell: () =>
                                                    page(CheckoutPage(w: w)),
                                                ledger: () => selectTab(3),
                                                stock: () => selectTab(1),
                                              )
                                            : WorkspaceMenu(
                                                w: w,
                                                logout: widget.onLogout,
                                              ),
                                      1 =>
                                        w.can('inventory.view')
                                            ? InventoryPage(
                                                w: w,
                                                embedded: true,
                                              )
                                            : const Empty(
                                                title:
                                                    'Inventory access needed',
                                                message: 'Ask the owner to enable stock access.',
                                              ),
                                      2 => SalesHub(w: w),
                                      3 =>
                                        w.can('customers.credit.view')
                                            ? LiveLedgerPage(w: w)
                                            : const Empty(
                                                title: 'Ledger access needed',
                                                message: 'Ask the owner to enable customer account access.',
                                              ),
                                      _ => WorkspaceMenu(
                                        w: w,
                                        logout: widget.onLogout,
                                      ),
                                    },
                                  ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: MediaQuery.sizeOf(context).width >= Ui.desktop
            ? null
            : NavigationBar(
                animationDuration: Ui.duration(context),
                selectedIndex: tab,
                onDestinationSelected: (v) => selectTab(v),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.space_dashboard_outlined),
                    selectedIcon: Icon(Icons.space_dashboard_rounded),
                    label: 'Overview',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.inventory_2_outlined),
                    selectedIcon: Icon(Icons.inventory_2_rounded),
                    label: 'Stock',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.point_of_sale_outlined),
                    selectedIcon: Icon(Icons.point_of_sale_rounded),
                    label: 'Sell',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.swap_horiz_outlined),
                    selectedIcon: Icon(Icons.swap_horiz_rounded),
                    label: 'LenDen',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: 'Workspace',
                  ),
                ],
              ),
      );
    },
  );
}

class SalesHub extends StatelessWidget {
  final Workspace w;
  const SalesHub({super.key, required this.w});
  @override
  Widget build(BuildContext context) => BodyList(
    maxWidth: Ui.maxContent,
    children: [
      if (w.can('sales.create')) ...[
        Panel(
          color: const Color(0xFF093D38),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (w.can('inventory.view')) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB5F2DD),
                    foregroundColor: Pro.navy,
                  ),
                  onPressed: () => scanForSale(context, w),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan & bill'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF9ABFB6)),
                ),
                onPressed: () => navigate(context, CheckoutPage(w: w)),
                icon: const Icon(Icons.add_shopping_cart_outlined),
                label: const Text('Start new sale'),
              ),
            ],
          ),
        ),
      ],
      const Section('Sales records'),
      MenuTile(
        title: 'Sales & invoices',
        subtitle: 'Find bills · print · share · return items',
        icon: Icons.receipt_long_outlined,
        onTap: () => navigate(context, InvoicesPage(w: w)),
      ),
      if (w.can('payments.view'))
        MenuTile(
          title: 'Payment history',
          subtitle: 'Receipts, refunds and payouts',
          icon: Icons.payments_outlined,
          onTap: () => navigate(context, PaymentsPage(w: w)),
        ),
      if (w.can('customers.view'))
        MenuTile(
          title: 'Customers',
          subtitle: 'Phone numbers, addresses and account details',
          icon: Icons.people_outline_rounded,
          onTap: () => navigate(context, PartiesPage(w: w)),
        ),
      const Section('Finance providers'),
      const Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Tag('BAJAJ'),
                Tag('HDBS'),
                Tag('TVS'),
                Tag('DMI'),
                Tag('HomeCredit'),
                Tag('Chola'),
              ],
            ),
            SizedBox(height: 14),
            Text(
              'Customer down payment goes into LenDen only when unpaid. Finance company amounts stay tagged to the invoice for reconciliation.',
            ),
          ],
        ),
      ),
    ],
  );
}

class WorkspaceMenu extends StatelessWidget {
  final Workspace w;
  final Future<void> Function() logout;
  const WorkspaceMenu({super.key, required this.w, required this.logout});
  Widget cards(
    BuildContext context,
    List<(String, String, IconData, Widget)> entries,
  ) => ShortcutGrid(
    actions: [
      for (final e in entries.where((e) => w.can(e.$1)))
        ShopShortcut(e.$2, e.$3, () => navigate(context, e.$4)),
    ],
  );
  @override
  Widget build(BuildContext context) => BodyList(
    maxWidth: Ui.maxContent,
    children: [
      ShopIdentity(
        name: w.business.text('tradeName', 'Your workspace'),
        detail:
            '${w.user.name} · ${w.user.owner ? 'Owner' : 'Staff'} · ${w.branchName}',
      ),
      if (w.can('sales.create') && w.can('inventory.view')) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => scanForSale(context, w),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Scan & bill'),
        ),
      ],
      const Section('Daily work'),
      if (w.can('reports.view') && w.can('shifts.use'))
        MenuTile(
          title: 'Daily closing',
          subtitle: 'Count cash · review receipts · owner sign-off',
          icon: Icons.fact_check_outlined,
          onTap: () => navigate(context, DailyClosingPage(w: w)),
        ),
      if (w.can('reports.view') && w.can('sales.view'))
        MenuTile(
          title: 'Finance reconciliation',
          subtitle: 'Provider assignments, receipts and remaining balances',
          icon: Icons.account_balance_outlined,
          onTap: () => navigate(context, FinanceWorkspacePage(w: w)),
        ),
      cards(context, [
        (
          'repairs.view',
          'Repair desk',
          Icons.build_circle_outlined,
          RepairsPage(w: w),
        ),
        (
          'shifts.use',
          'Staff shifts',
          Icons.schedule_rounded,
          ShiftsPage(w: w),
        ),
        if (!w.user.owner)
          (
            w.can('sales.create')
                ? 'sales.create'
                : w.can('inventory.adjust')
                ? 'inventory.adjust'
                : 'inventory.create',
            'My review requests',
            Icons.fact_check_outlined,
            OwnerReviewPage(w: w),
          ),
        (
          'sales.view',
          'Quotations',
          Icons.request_quote_outlined,
          QuotationsPage(w: w),
        ),
        (
          'sales.create',
          'New sale',
          Icons.point_of_sale_outlined,
          CheckoutPage(w: w),
        ),
        (
          'customers.view',
          'Customers',
          Icons.people_outline_rounded,
          PartiesPage(w: w),
        ),
        (
          'purchase.view',
          'Purchases',
          Icons.move_to_inbox_outlined,
          PurchasesPage(w: w),
        ),
        (
          'supplier.view',
          'Suppliers',
          Icons.local_shipping_outlined,
          PartiesPage(w: w, supplier: true),
        ),
        (
          'sales.view',
          'Sales & invoices',
          Icons.receipt_long_outlined,
          InvoicesPage(w: w),
        ),
        (
          'reports.view',
          'Reports & insights',
          Icons.bar_chart_rounded,
          ReportsPage(w: w),
        ),
        (
          'expenses.view',
          'Expenses',
          Icons.account_balance_wallet_outlined,
          ExpensesPage(w: w),
        ),
        (
          'inventory.transfer',
          'Stock transfers',
          Icons.compare_arrows_rounded,
          TransfersPage(w: w),
        ),
        (
          'used-devices.manage',
          'Old phones',
          Icons.phonelink_setup_outlined,
          OldPhonesPage(w: w),
        ),
      ]),
      const Section('Shop management'),
      if (w.user.owner)
        MenuTile(
          title: 'License & renewal',
          subtitle: '₹499 per year · One shop',
          icon: Icons.verified_user_outlined,
          onTap: () => navigate(context, ShopLicensePage(w: w)),
        ),

      if (w.user.owner)
        MenuTile(
          title: 'Owner review',
          subtitle: 'Review staff requests and sensitive actions',
          icon: Icons.fact_check_outlined,
          onTap: () => navigate(context, OwnerReviewPage(w: w)),
        ),
      if (w.user.owner) ...[
        MenuTile(
          title: 'Owner attention',
          subtitle: 'Approvals, exceptions and recovery alerts',
          icon: Icons.notification_important_outlined,
          onTap: () => navigate(context, OwnerAlertsPage(w: w)),
        ),
        MenuTile(
          title: 'Shop setup & health',
          subtitle: 'Getting started, workbook and backups',
          icon: Icons.checklist_rounded,
          onTap: () => navigate(context, SetupHealthPage(w: w)),
        ),
      ],

      cards(context, [
        if (w.user.owner)
          (
            'branches.manage',
            'Shop branches',
            Icons.store_outlined,
            BranchesPage(w: w),
          ),
        (
          'inventory.create',
          'Categories & brands',
          Icons.tune_rounded,
          CatalogSettingsPage(w: w),
        ),
        if (w.user.owner)
          (
            'users.manage',
            'Staff & permissions',
            Icons.badge_outlined,
            StaffPage(w: w),
          ),
        if (w.user.owner)
          (
            'audit.view',
            'Staff activity',
            Icons.manage_history_rounded,
            ActivityPage(w: w),
          ),
        if (w.user.owner)
          (
            'business.settings',
            'Shop details',
            Icons.storefront_outlined,
            ShopSettingsPage(w: w),
          ),
        if (w.user.owner)
          (
            'business.settings',
            'Data & recovery',
            Icons.cloud_done_outlined,
            SyncStatusPage(w: w),
          ),
      ]),
      const Section('Your account'),
      if (AppearanceScope.maybeOf(context) != null) ...[
        const Section('Appearance'),
        const AppearancePicker(),
        const SizedBox(height: 12),
      ],
      MenuTile(
        title: 'Pending actions',
        subtitle: 'Review interrupted saves',
        icon: Icons.sync_outlined,
        onTap: () => navigate(context, PendingPage(w: w)),
      ),
      MenuTile(
        title: 'Password & security',
        subtitle: 'Manage your sign-in',
        icon: Icons.lock_outline_rounded,
        onTap: () => navigate(context, PasswordPage(w: w)),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          if (!await confirm(
            context,
            'Sign out?',
            'Your shop records stay in Firebase.',
            'Sign out',
          )) {
            return;
          }
          try {
            await logout();
          } catch (e) {
            if (context.mounted) toast(context, failureMessage(e));
          }
        },
        icon: const Icon(Icons.logout_rounded),
        label: const Text('Sign out'),
      ),
      const SizedBox(height: 12),
      const Text(
        'Invora 3.15.2 · Your shop, connected',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12),
      ),
    ],
  );
}

class PendingPage extends StatelessWidget {
  final Workspace w;
  const PendingPage({super.key, required this.w});
  @override
  Widget build(BuildContext context) => Screen(
    title: 'Pending actions',
    body: ResourceView(
      load: w.api.pending,
      builder: (c, raw, reload) {
        final rows = recordsOf(raw);
        return BodyList(
          children: [
            const InfoBox(
              'If the connection broke while saving, the server may already have recorded the action. Retry the same request here; its original idempotency key prevents duplicate posting.',
            ),
            if (rows.isEmpty)
              const Empty(
                title: 'Everything is synced',
                message: 'There are no unresolved saves on this device.',
                icon: Icons.cloud_done_outlined,
              ),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.text('path'),
                        style: Theme.of(c).textTheme.titleMedium,
                      ),
                      Text(
                        r.text('created'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () async {
                          if (!await confirm(
                            c,
                            'Retry original action?',
                            'This resends exactly the saved values, not a new entry.',
                            'Retry safely',
                          )) {
                            return;
                          }
                          try {
                            final result = await w.api.retryPending(r.id);
                            w.changed();
                            if (!c.mounted) return;
                            final record = Record(jsonOf(result));
                            if (r.text('path') == '/sales' &&
                                record.id.isNotEmpty) {
                              await navigate(
                                c,
                                InvoiceDetail(w: w, id: record.id),
                              );
                            } else if (r.text('path') == '/purchases' &&
                                record.id.isNotEmpty) {
                              await navigate(
                                c,
                                PurchaseDetail(w: w, id: record.id),
                              );
                            } else {
                              toast(
                                c,
                                'Original action resolved. Refresh the affected module to see the result.',
                              );
                            }
                            reload();
                          } catch (e) {
                            if (c.mounted) toast(c, failureMessage(e));
                          }
                        },
                        child: const Text('Retry original action'),
                      ),
                      ExpansionTile(
                        title: const Text(
                          'Review saved values',
                          style: TextStyle(fontSize: 12),
                        ),
                        children: [
                          SelectableText(
                            const JsonEncoder.withIndent('  ').convert(
                              redactPending(
                                jsonOf(jsonDecode(r.text('payload', '{}'))),
                              ),
                            ),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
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

Json redactPending(Json data) => {
  for (final e in data.entries)
    e.key: e.key.toLowerCase().contains('password')
        ? '••••••'
        : e.value is Map
        ? redactPending(jsonOf(e.value))
        : e.value,
};
