import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../domain/records.dart';

abstract final class Pro {
  static const ink = Color(0xFF17243B),
      muted = Color(0xFF65718A),
      blue = Color(0xFF087C72),
      canvas = Color(0xFFF3F6F5),
      line = Color(0xFFDEE8E4),
      navy = Color(0xFF153E43),
      green = Color(0xFF087A5B),
      red = Color(0xFFB42336),
      amber = Color(0xFF9A600D);
  static ThemeData get theme {
    final scheme = ColorScheme.fromSeed(seedColor: blue).copyWith(
      primary: blue,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: ink,
      outline: line,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'NotoSans',
      colorScheme: scheme,
      chipTheme: ChipThemeData(
        labelStyle: const TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        selectedColor: blue.withValues(alpha: .1),
        backgroundColor: Colors.white,
        side: const BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      scaffoldBackgroundColor: canvas,
      visualDensity: VisualDensity.standard,
      appBarTheme: const AppBarTheme(
        backgroundColor: blue,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'NotoSans',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: ink,
          letterSpacing: -.8,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        bodyLarge: TextStyle(fontSize: 16, height: 1.4, color: ink),
        bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: muted),
        labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: blue, width: 1.8),
        ),
        labelStyle: const TextStyle(fontSize: 13, color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: shape,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: blue,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 50),
          shape: shape,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: ink,
          side: const BorderSide(color: line),
          shape: shape,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 74,
        backgroundColor: Colors.white,
        indicatorColor: blue.withValues(alpha: .1),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: navy,
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: const DividerThemeData(color: line, space: 24),
    );
  }
}

String inr(Money value) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
).format(value.paise / 100);
String displayDate(String value) {
  final d = DateTime.tryParse(value);
  return d == null ? 'Not set' : DateFormat('dd/MM/yyyy').format(d);
}

String displayDateTime(String value) {
  final d = DateTime.tryParse(value);
  return d == null
      ? value
      : '${DateFormat('dd/MM/yyyy HH:mm').format(d)}${d.isUtc ? ' UTC' : ''}';
}

String? requiredValue(String? v) =>
    v == null || v.trim().isEmpty ? 'Required' : null;
String? moneyError(String? v, {bool positive = false}) {
  try {
    final m = Money.parse(v?.trim().isEmpty == false ? v! : '0');
    return positive && !m.isPositive ? 'Enter more than zero' : null;
  } on FormatException catch (e) {
    return e.message;
  }
}

Money fieldMoney(TextEditingController c) =>
    Money.parse(c.text.trim().isEmpty ? '0' : c.text.trim());
const decimalKeyboard = TextInputType.numberWithOptions(decimal: true);

class Brand extends StatelessWidget {
  final bool wordmark;
  const Brand({super.key, this.wordmark = true});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(
        width: 34,
        height: 34,
        child: CustomPaint(painter: InvoraMark()),
      ),
      if (wordmark) ...[
        const SizedBox(width: 10),
        const Text(
          'Invora',
          style: TextStyle(
            fontSize: 23,
            fontFamily: 'NotoSans',
            color: Pro.ink,
            fontWeight: FontWeight.w800,
            letterSpacing: -.6,
          ),
        ),
      ],
    ],
  );
}

class InvoraMark extends CustomPainter {
  const InvoraMark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 108, size.height / 108);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 108, 108),
        const Radius.circular(26),
      ),
      Paint()..color = Pro.navy,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(28, 18, 40, 72),
        const Radius.circular(10),
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(33, 25, 30, 52),
        const Radius.circular(6),
      ),
      Paint()..color = const Color(0xFFA8E8CF),
    );
    final stroke = Paint()
      ..color = Pro.navy
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(43, 25)
        ..lineTo(53, 25)
        ..moveTo(43, 83)
        ..lineTo(53, 83),
      stroke,
    );
    stroke
      ..color = const Color(0xFFA8E8CF)
      ..strokeWidth = 9;
    canvas.drawLine(const Offset(80, 72), const Offset(92, 84), stroke);
    canvas.drawCircle(const Offset(67, 59), 19, Paint()..color = Colors.white);
    stroke
      ..color = Pro.navy
      ..strokeWidth = 4;
    canvas.drawCircle(const Offset(67, 59), 19, stroke);
    stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.butt;
    for (final x in [58.0, 64.0, 72.0]) {
      canvas.drawLine(Offset(x, 51), Offset(x, 67), stroke);
    }
    stroke.strokeWidth = 2;
    canvas.drawLine(const Offset(67, 51), const Offset(67, 67), stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant InvoraMark oldDelegate) => false;
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });
  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Pro.line),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class Section extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const Section(this.title, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

class BodyList extends StatelessWidget {
  final List<Widget> children;
  const BodyList({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: children,
        ),
      ),
    ),
  );
}

class Screen extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottom;
  final bool busy;
  const Screen({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottom,
    this.busy = false,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: SafeArea(
      top: false,
      child: FocusScope(
        canRequestFocus: !busy,
        child: AbsorbPointer(absorbing: busy, child: body),
      ),
    ),
    bottomNavigationBar: bottom == null
        ? null
        : SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Pro.line)),
              ),
              child: bottom,
            ),
          ),
  );
}

class Pair extends StatelessWidget {
  final Widget first, second;
  final bool compact, equalHeight;
  const Pair({
    super.key,
    required this.first,
    required this.second,
    this.compact = false,
    this.equalHeight = false,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        box.maxWidth < (compact ? 280 : 420) ||
            MediaQuery.textScalerOf(context).scale(16) > 24
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 12), second],
          )
        : equalHeight
        ? IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: first),
                const SizedBox(width: 12),
                Expanded(child: second),
              ],
            ),
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          ),
  );
}

class Stat extends StatelessWidget {
  final String label, value, note;
  final IconData icon;
  final bool dark;
  const Stat({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.note = '',
    this.dark = false,
  });
  @override
  Widget build(BuildContext context) => Panel(
    color: dark ? Pro.navy : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 21, color: dark ? const Color(0xFF9CBFFF) : Pro.blue),
        const SizedBox(height: 14),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: dark ? const Color(0xFFD3DEF4) : Pro.muted,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -.6,
              color: dark ? Colors.white : Pro.ink,
            ),
          ),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            note,
            style: TextStyle(
              fontSize: 11,
              color: dark ? const Color(0xFFD3DEF4) : Pro.muted,
            ),
          ),
        ],
      ],
    ),
  );
}

class Tag extends StatelessWidget {
  final String label;
  final Color? color;
  const Tag(this.label, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c =
        color ??
        ([
              'InStock',
              'In stock',
              'Completed',
              'Clear',
              'Active',
              'Paid',
            ].contains(label)
            ? Pro.green
            : [
                'Blocked',
                'Fraud',
                'Defaulter',
                'Cancelled',
                'Disabled',
              ].contains(label)
            ? Pro.red
            : label == 'DoNotContact'
            ? Pro.amber
            : Pro.blue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label == 'InStock'
            ? 'In stock'
            : label == 'DoNotContact'
            ? 'Do not contact'
            : label,
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 11),
      ),
    );
  }
}

class KeyValue extends StatelessWidget {
  final String label, value;
  final bool strong;
  const KeyValue(this.label, this.value, {super.key, this.strong = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 5, child: Text(label)),
        const SizedBox(width: 16),
        Expanded(
          flex: 4,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: Pro.ink,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

class InfoBox extends StatelessWidget {
  final String text;
  final bool error;
  const InfoBox(this.text, {super.key, this.error = false});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFFEEF0) : const Color(0xFFEDF3FF),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
          color: error ? Pro.red : Pro.blue,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: error ? Pro.red : Pro.ink),
          ),
        ),
      ],
    ),
  );
}

class Empty extends StatelessWidget {
  final String title, message;
  final IconData icon;
  final Widget? action;
  const Empty({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFFEBF1FD),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Pro.blue, size: 30),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

class MenuTile extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  const MenuTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Pro.line),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFEDF3FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Pro.blue, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Pro.ink,
          ),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right_rounded, color: Pro.muted),
      ),
    ),
  );
}

void toast(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
Future<T?> navigate<T>(BuildContext context, Widget page) {
  // Do not restore an old search/filter focus on return and scroll back to it.
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

Future<String?> chooseDate(
  BuildContext context,
  String value, {
  bool future = false,
}) async {
  final d = await showDatePicker(
    context: context,
    initialDate: DateTime.tryParse(value) ?? DateTime.now(),
    firstDate: DateTime(2000),
    lastDate: future ? DateTime(2100) : DateTime.now(),
  );
  return d == null ? null : day(d);
}
