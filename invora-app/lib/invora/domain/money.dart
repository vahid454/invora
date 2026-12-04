/// Exact INR amounts. Financial persistence uses integer paise, never doubles.
final class Money implements Comparable<Money> {
  // Within JavaScript's exact integer range for possible future web builds.
  static const maxPaise = 99999999999999;
  static const zero = Money._(0);
  final int paise;
  const Money._(this.paise);

  factory Money.fromPaise(int value) {
    if (value.abs() > maxPaise) {
      throw const FormatException('Amount exceeds the supported range.');
    }
    return Money._(value);
  }

  factory Money.parse(String value, {bool allowNegative = false}) {
    final input = value.trim();
    if (!RegExp(r'^-?\d{1,12}(?:\.\d{1,2})?$').hasMatch(input) ||
        (!allowNegative && input.startsWith('-'))) {
      throw const FormatException('Enter an amount with at most two decimals.');
    }
    final negative = input.startsWith('-');
    final parts = (negative ? input.substring(1) : input).split('.');
    final whole = int.parse(parts[0]);
    final fraction = parts.length == 2
        ? int.parse(parts[1].padRight(2, '0'))
        : 0;
    return Money.fromPaise((whole * 100 + fraction) * (negative ? -1 : 1));
  }

  Money operator +(Money other) => Money.fromPaise(paise + other.paise);
  Money operator -(Money other) => Money.fromPaise(paise - other.paise);
  Money get absolute => Money.fromPaise(paise.abs());
  Money get positive => paise > 0 ? this : zero;
  bool get isPositive => paise > 0;
  bool get isNegative => paise < 0;
  String get decimal {
    final value = paise.abs();
    return '${paise < 0 ? '-' : ''}${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';
  }

  /// Tax-inclusive/exclusive calculations round once at the paise boundary.
  Money ratio(int numerator, int denominator) {
    if (numerator < 0 || denominator <= 0) {
      throw ArgumentError(
        'Ratio must be nonnegative with a positive denominator.',
      );
    }
    final product = BigInt.from(paise.abs()) * BigInt.from(numerator);
    final rounded =
        (product + BigInt.from(denominator ~/ 2)) ~/ BigInt.from(denominator);
    return Money.fromPaise(rounded.toInt() * (paise < 0 ? -1 : 1));
  }

  @override
  int compareTo(Money other) => paise.compareTo(other.paise);
  @override
  bool operator ==(Object other) => other is Money && other.paise == paise;
  @override
  int get hashCode => paise.hashCode;
}
