import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../invora/presentation/invora_theme.dart';
import '../domain/shop_models.dart';
export '../../invora/presentation/invora_theme.dart';

String rupees(Money value) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
).format(value.paise / 100);
String dayLabel(DateTime? date) =>
    date == null ? 'Date unavailable' : DateFormat('dd MMM yyyy').format(date);
const moneyKeyboard = TextInputType.numberWithOptions(decimal: true);
String? amountError(String? text, {bool positive = false}) {
  try {
    final value = Money.parse(text?.trim().isEmpty ?? true ? '0' : text!);
    if (positive && !value.isPositive) {
      return 'Enter an amount greater than zero';
    }
    return null;
  } on FormatException catch (e) {
    return e.message;
  }
}

String? requiredText(String? v) =>
    v == null || v.trim().isEmpty ? 'This field is required' : null;

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: InovraTheme.pine,
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(
      Icons.storefront_rounded,
      color: Colors.white,
      size: size * .58,
    ),
  );
}

class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: InovraTheme.line.withValues(alpha: .7)),
    ),
    child: child,
  );
}

class PageList extends StatelessWidget {
  final List<Widget> children;
  const PageList({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: children,
        ),
      ),
    ),
  );
}

class PageHeading extends StatelessWidget {
  final String eyebrow, title, subtitle;
  final Widget? action;
  const PageHeading({
    super.key,
    required this.title,
    this.eyebrow = '',
    this.subtitle = '',
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow.isNotEmpty) ...[
          Text(
            eyebrow.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              letterSpacing: 1.6,
              color: InovraTheme.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(title, style: Theme.of(context).textTheme.headlineLarge),
        if (subtitle.isNotEmpty) ...[const SizedBox(height: 6), Text(subtitle)],
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  final String title;
  final Widget? action;
  const SectionHeading(this.title, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        if (action != null) action!,
      ],
    ),
  );
}

class MetricCard extends StatelessWidget {
  final String label, value, detail;
  final IconData icon;
  final bool dark;
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.detail = '',
    this.dark = false,
  });
  @override
  Widget build(BuildContext context) => SurfaceCard(
    color: dark ? InovraTheme.pine : Colors.white,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: dark ? const Color(0xFFD4E7CE) : InovraTheme.pine,
          size: 22,
        ),
        const SizedBox(height: 18),
        Text(
          label,
          style: TextStyle(
            color: dark ? const Color(0xFFD4E7CE) : InovraTheme.muted,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              color: dark ? Colors.white : InovraTheme.ink,
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -.7,
            ),
          ),
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.textScalerOf(context).scale(12) * 3,
            ),
            child: Text(
              detail,
              style: TextStyle(
                color: dark ? const Color(0xFFD4E7CE) : InovraTheme.muted,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class AdaptivePair extends StatelessWidget {
  final Widget first, second;
  const AdaptivePair({super.key, required this.first, required this.second});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 330 ||
          MediaQuery.textScalerOf(context).scale(16) > 24) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 12), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
    },
  );
}

class StatusPill extends StatelessWidget {
  final String label;
  final bool warning;
  const StatusPill(this.label, {super.key, this.warning = false});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: warning ? const Color(0xFFFFF0DA) : InovraTheme.sage,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: warning ? const Color(0xFF855215) : InovraTheme.pine,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class SearchBox extends StatelessWidget {
  final String label;
  final ValueChanged<String> onChanged;
  final Widget? trailing;
  const SearchBox({
    super.key,
    required this.label,
    required this.onChanged,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: trailing,
    ),
  );
}

class EmptyState extends StatelessWidget {
  final String title, detail;
  final IconData icon;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.title,
    required this.detail,
    this.icon = Icons.inbox_outlined,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: InovraTheme.sage,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 32, color: InovraTheme.pine),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(detail, textAlign: TextAlign.center),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

class Notice extends StatelessWidget {
  final String text;
  final bool error;
  const Notice(this.text, {super.key, this.error = false});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFFEDEA) : InovraTheme.sage,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          error ? Icons.error_outline : Icons.info_outline,
          size: 20,
          color: error ? const Color(0xFF9E3527) : InovraTheme.pine,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: error ? const Color(0xFF9E3527) : InovraTheme.pine,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

class DetailLine extends StatelessWidget {
  final String label, value;
  final bool strong;
  const DetailLine(this.label, this.value, {super.key, this.strong = false});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.start,
      spacing: 16,
      runSpacing: 4,
      children: [
        Text(label),
        Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            color: InovraTheme.ink,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class ActionTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: InovraTheme.line),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: InovraTheme.sage,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: InovraTheme.pine),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: InovraTheme.ink,
          ),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    ),
  );
}

void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<DateTime?> pickBusinessDate(
  BuildContext context,
  DateTime value, {
  bool future = false,
}) => showDatePicker(
  context: context,
  initialDate: value,
  firstDate: DateTime(2000),
  lastDate: future
      ? DateTime.now().add(const Duration(days: 3650))
      : DateTime.now(),
);
