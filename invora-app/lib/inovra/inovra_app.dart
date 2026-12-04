import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'app_shell.dart';
import 'data/auth_service.dart';
import 'data/demo_shop_repository.dart';
import 'data/firebase_shop_repository.dart';
import 'domain/shop_repository.dart';
import 'features/auth/auth_page.dart';
import 'presentation/components.dart';

class InovraApp extends StatelessWidget {
  final ShopAuthService? authService;
  final ShopRepository? repository;
  const InovraApp({super.key, this.authService, this.repository});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Inovra',
    debugShowCheckedModeBanner: false,
    theme: InovraTheme.light,
    themeMode: ThemeMode.light,
    // ignore: deprecated_member_use
    builder: (context, child) => MaterialUiCompatibilityBridge(child: child!),
    home: repository != null
        ? ShopShell(repository: repository!)
        : _SessionGate(service: authService),
  );
}

class _SessionGate extends StatelessWidget {
  final ShopAuthService? service;
  const _SessionGate({this.service});
  Widget login(BuildContext context) => AuthPage(
    service: service,
    onDemo: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => ShopShell(
          repository: DemoShopRepository(),
          onExit: () => Navigator.of(ctx).pop(),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (service == null) return login(context);
    return StreamBuilder<User?>(
      stream: service!.auth.authStateChanges(),
      builder: (context, state) {
        if (state.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: BrandMark(size: 64)));
        }
        final user = state.data;
        if (user == null || !user.emailVerified) return login(context);
        return ShopShell(
          key: ValueKey(user.uid),
          repository: FirebaseShopRepository(service!.store, service!.auth),
        );
      },
    );
  }
}
