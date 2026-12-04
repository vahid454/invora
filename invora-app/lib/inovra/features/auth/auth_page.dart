import 'package:material_ui/material_ui.dart';

import '../../data/auth_service.dart';
import '../../presentation/components.dart';

class AuthPage extends StatefulWidget {
  final ShopAuthService? service;
  final VoidCallback onDemo;
  const AuthPage({super.key, this.service, required this.onDemo});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();
  bool _busy = false, _hidden = true;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> signIn() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service!.signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> reset() async {
    if (!_email.text.contains('@')) {
      setState(
        () => _error = 'Enter your email above to receive a reset link.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.service!.resetPassword(_email.text);
      if (mounted) {
        showMessage(
          context,
          'If this account exists, a reset link will be sent. Check your inbox.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(28, 40, 28, 24),
            children: [
              const Row(
                children: [
                  BrandMark(),
                  SizedBox(width: 12),
                  Text(
                    'Inovra',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: InovraTheme.pine,
                      letterSpacing: -1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 48),
              const PageHeading(
                eyebrow: 'A little clarity. Every day.',
                title: 'Your shop.\nAll together.',
                subtitle: 'Stock, sales and customer accounts.\nOne calm place to keep things moving.',
              ),
              if (widget.service == null)
                const Notice(
                  'The cloud connection could not be initialised. Restart the app to retry, or explore the design with sample data.',
                ),
              SurfaceCard(
                child: Form(
                  key: _form,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Welcome back',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        const Text('Sign in to your shop account.'),
                        const SizedBox(height: 24),
                        if (_error != null) Notice(_error!, error: true),
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          validator: (v) => v?.contains('@') == true
                              ? null
                              : 'Enter a valid email',
                          decoration: const InputDecoration(
                            labelText: 'Email address',
                            prefixIcon: Icon(Icons.alternate_email_rounded),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _password,
                          obscureText: _hidden,
                          autofillHints: const [AutofillHints.password],
                          validator: requiredText,
                          onFieldSubmitted: (_) {
                            if (!_busy && widget.service != null) signIn();
                          },
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _hidden
                                  ? 'Show password'
                                  : 'Hide password',
                              onPressed: () =>
                                  setState(() => _hidden = !_hidden),
                              icon: Icon(
                                _hidden
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _busy || widget.service == null
                                ? null
                                : reset,
                            child: const Text('Forgot password?'),
                          ),
                        ),
                        FilledButton(
                          onPressed: _busy || widget.service == null
                              ? null
                              : signIn,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Open my shop'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _busy ? null : widget.onDemo,
                icon: const Icon(Icons.explore_outlined),
                label: const Text('Explore the new design'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Sample data only. Your shop records stay untouched.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: InovraTheme.muted),
              ),
              const SizedBox(height: 24),
              TextButton(
                onPressed: _busy || widget.service == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              CreateShopPage(service: widget.service!),
                        ),
                      ),
                child: const Text('New shop? Create an owner account'),
              ),
              const Text(
                'Staff use the account connected by their shop owner.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: InovraTheme.muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CreateShopPage extends StatefulWidget {
  final ShopAuthService service;
  const CreateShopPage({super.key, required this.service});
  @override
  State<CreateShopPage> createState() => _CreateShopPageState();
}

class _CreateShopPageState extends State<CreateShopPage> {
  final _key = GlobalKey<FormState>();
  final _fields = List.generate(6, (_) => TextEditingController());
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.createOwner(
        name: _fields[0].text,
        shopName: _fields[1].text,
        phone: _fields[2].text,
        email: _fields[3].text,
        password: _fields[4].text,
      );
      if (!mounted) return;
      showMessage(
        context,
        'Check your inbox to verify your email, then sign in.',
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create your shop')),
    body: PageList(
      children: [
        const PageHeading(
          title: 'A fresh start.',
          subtitle: 'Create the owner account for your shop.',
        ),
        if (_error != null) Notice(_error!, error: true),
        SurfaceCard(
          child: Form(
            key: _key,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 6; i++) ...[
                  TextFormField(
                    controller: _fields[i],
                    obscureText: i > 3,
                    keyboardType: i == 2
                        ? TextInputType.phone
                        : i == 3
                        ? TextInputType.emailAddress
                        : TextInputType.text,
                    decoration: InputDecoration(
                      labelText: [
                        'Your name',
                        'Shop name',
                        'Mobile number',
                        'Email address',
                        'Password',
                        'Confirm password',
                      ][i],
                    ),
                    validator: (v) {
                      if (requiredText(v) != null) {
                        return 'This field is required';
                      }
                      if (i == 2 && !RegExp(r'^\+?\d{10,13}$').hasMatch(v!)) {
                        return 'Enter a valid mobile number';
                      }
                      if (i == 3 && !v!.contains('@')) {
                        return 'Enter a valid email';
                      }
                      if (i == 4 && v!.length < 12) {
                        return 'Use at least 12 characters';
                      }
                      if (i == 5 && v != _fields[4].text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed: _busy ? null : submit,
                  child: Text(
                    _busy ? 'Creating account…' : 'Create owner account',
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
