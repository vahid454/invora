import 'money.dart';

enum LedgerDirection { give, receive }

enum CustomerSafety { clear, blocked, fraudConcern }

/// Original register day, without timezone conversion or invalid-date rollover.
final class BusinessDate implements Comparable<BusinessDate> {
  final String iso;
  const BusinessDate._(this.iso);
  factory BusinessDate.parse(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      throw const FormatException('Use an original date in YYYY-MM-DD format.');
    }
    final parts = value.split('-').map(int.parse).toList();
    final day = DateTime.utc(parts[0], parts[1], parts[2]);
    if (day.year != parts[0] || day.month != parts[1] || day.day != parts[2]) {
      throw const FormatException('Original date is invalid.');
    }
    return BusinessDate._(value);
  }
  @override
  int compareTo(BusinessDate other) => iso.compareTo(other.iso);
}

final class LedgerEntry {
  final String id;
  final BusinessDate originalDate;
  final DateTime recordedAt;
  final LedgerDirection direction;
  final Money amount;
  final String note;
  LedgerEntry({
    required this.id,
    required this.originalDate,
    required this.recordedAt,
    required this.direction,
    required this.amount,
    this.note = '',
  }) {
    if (id.trim().isEmpty || !amount.isPositive) {
      throw const FormatException(
        'A ledger entry needs an ID and a positive amount.',
      );
    }
  }
  Money get balanceChange => direction == LedgerDirection.give
      ? amount
      : Money.fromPaise(-amount.paise);
}

final class UnpaidOrigin {
  final String entryId;
  final BusinessDate originalDate;
  final Money remaining;
  const UnpaidOrigin(this.entryId, this.originalDate, this.remaining);
}

final class CustomerLedger {
  final List<LedgerEntry> entries;
  final Money balance;
  final List<UnpaidOrigin> unpaidOrigins;
  const CustomerLedger._(this.entries, this.balance, this.unpaidOrigins);

  /// Oldest-first receipts against one unified register. Server document
  /// allocations remain authoritative when a payment targets a specific bill.
  factory CustomerLedger.calculate(Iterable<LedgerEntry> source) {
    final entries = source.toList()
      ..sort((a, b) {
        var order = a.originalDate.compareTo(b.originalDate);
        if (order == 0) order = a.recordedAt.compareTo(b.recordedAt);
        return order == 0 ? a.id.compareTo(b.id) : order;
      });
    final ids = <String>{};
    var balance = Money.zero;
    var prepaid = 0;
    final origins = <UnpaidOrigin>[];
    var first = 0;
    for (final entry in entries) {
      if (!ids.add(entry.id)) {
        throw const FormatException(
          'Duplicate ledger entry: reconcile before displaying a balance.',
        );
      }
      balance = balance + entry.balanceChange;
      if (entry.direction == LedgerDirection.give) {
        final applied = prepaid < entry.amount.paise
            ? prepaid
            : entry.amount.paise;
        prepaid -= applied;
        final remaining = entry.amount.paise - applied;
        if (remaining > 0) {
          origins.add(
            UnpaidOrigin(
              entry.id,
              entry.originalDate,
              Money.fromPaise(remaining),
            ),
          );
        }
      } else {
        var available = entry.amount.paise;
        while (available > 0 && first < origins.length) {
          final old = origins[first];
          final applied = available < old.remaining.paise
              ? available
              : old.remaining.paise;
          available -= applied;
          final remaining = old.remaining.paise - applied;
          origins[first] = UnpaidOrigin(
            old.entryId,
            old.originalDate,
            Money.fromPaise(remaining),
          );
          if (remaining == 0) first++;
        }
        prepaid += available;
      }
    }
    return CustomerLedger._(
      List.unmodifiable(entries),
      balance,
      List.unmodifiable(origins.where((origin) => origin.remaining.isPositive)),
    );
  }

  Money get lenaHai => balance.positive;
  Money get denaHai => Money.fromPaise(-balance.paise).positive;
  BusinessDate? get oldestUnpaidDate =>
      unpaidOrigins.isEmpty ? null : unpaidOrigins.first.originalDate;
}

bool canContactCustomer(CustomerSafety safety) =>
    safety == CustomerSafety.clear;
