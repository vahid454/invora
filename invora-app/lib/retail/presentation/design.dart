import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../domain/records.dart';
import 'theme_system.dart';
export 'theme_system.dart';

abstract final class Pro {
  static const ink = Color(0xFF111827),
      muted = Color(0xFF64748B),
      blue = Color(0xFF0F766E),
      canvas = Color(0xFFF5F7FA),
      line = Color(0xFFE2E8F0),
      navy = Color(0xFF123E34),
      green = Color(0xFF087A5B),
      red = Color(0xFFB42336),
      amber = Color(0xFF9A600D);
  static ThemeData get theme => ShopTheme.light();
  static ThemeData get darkTheme => ShopTheme.dark();
  static bool isDark(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark;
  static Color text(BuildContext c) => Theme.of(c).colorScheme.onSurface;
  static Color secondary(BuildContext c) =>
      Theme.of(c).colorScheme.onSurfaceVariant;
  static Color surface(BuildContext c) => Theme.of(c).colorScheme.surface;
  static Color border(BuildContext c) => Theme.of(c).colorScheme.outline;
  static Color active(BuildContext c) => Theme.of(c).colorScheme.primary;
  static Color positive(BuildContext c) =>
      isDark(c) ? const Color(0xFF6DDAC0) : green;
  static Color negative(BuildContext c) => Theme.of(c).colorScheme.error;
  static Color caution(BuildContext c) =>
      isDark(c) ? const Color(0xFFF7C86B) : amber;
  static Color tint(BuildContext c) => active(c).withValues(alpha: .08);
  static Color semantic(BuildContext c, Color color) {
    if (!isDark(c)) return color;
    if (color == blue) return active(c);
    if (color == green) return positive(c);
    if (color == red) return negative(c);
    if (color == amber) return caution(c);
    return Color.lerp(color, Colors.white, .45)!;
  }
}

final _currency = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
String inr(Money value) => _currency.format(value.paise / 100);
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
        Text(
          'Invora',
          style: TextStyle(
            fontSize: 23,
            fontFamily: 'NotoSans',
            color: Pro.text(context),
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
    color: color ?? Pro.surface(context),
    elevation: Pro.isDark(context) ? 0 : 2,
    shadowColor: const Color(0x24103730),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Ui.radius),
      side: BorderSide(color: Pro.border(context).withValues(alpha: .7)),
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
        Container(
          padding: const EdgeInsets.only(left: 10),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: Pro.active(context), width: 3),
            ),
          ),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

class BodyList extends StatelessWidget {
  final List<Widget> children;
  final double maxWidth;
  const BodyList({super.key, required this.children, this.maxWidth = 840});
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            for (final child in children)
              child is Form ? _RetainedForm(child: child) : child,
          ],
        ),
      ),
    ),
  );
}

class _RetainedForm extends StatefulWidget {
  final Widget child;
  const _RetainedForm({required this.child});
  @override
  State<_RetainedForm> createState() => _RetainedFormState();
}

class _RetainedFormState extends State<_RetainedForm>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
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
    appBar: AppBar(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: actions,
    ),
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
              decoration: BoxDecoration(
                color: Pro.surface(context),
                border: Border(top: BorderSide(color: Pro.border(context))),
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
            color: dark ? const Color(0xFFD3DEF4) : Pro.secondary(context),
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
              color: dark ? Colors.white : Pro.text(context),
            ),
          ),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            note,
            style: TextStyle(
              fontSize: 11,
              color: dark ? const Color(0xFFD3DEF4) : Pro.secondary(context),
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
            ? Pro.positive(context)
            : [
                'Blocked',
                'Fraud',
                'Defaulter',
                'Cancelled',
                'Disabled',
              ].contains(label)
            ? Pro.negative(context)
            : label == 'DoNotContact'
            ? Pro.caution(context)
            : Pro.active(context));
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
              color: Pro.text(context),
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
      color: (error ? Pro.negative(context) : Pro.active(context)).withValues(
        alpha: .08,
      ),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
          color: error ? Pro.negative(context) : Pro.active(context),
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: error ? Pro.negative(context) : Pro.text(context),
            ),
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
          decoration: BoxDecoration(
            color: Pro.tint(context),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Pro.active(context), size: 30),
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
      color: Pro.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Ui.radius),
        side: BorderSide(color: Pro.border(context).withValues(alpha: .7)),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Pro.tint(context),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Pro.active(context), size: 22),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Pro.text(context),
          ),
        ),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12)),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: Pro.secondary(context),
        ),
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
