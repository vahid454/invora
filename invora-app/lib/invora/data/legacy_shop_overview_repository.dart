import 'package:cloud_firestore/cloud_firestore.dart';

final class ShopProfile {
  final String userId;
  final String name;
  final String shopName;
  final String role;
  const ShopProfile(this.userId, this.name, this.shopName, this.role);
  bool get isOwner => role == 'owner';
}

final class StockOverview {
  final int available;
  final int sold;
  const StockOverview(this.available, this.sold);
}

/// Read-only adapter while old inventory is reviewed for migration. Filters
/// complement, and never replace, verified server authorization rules.
class LegacyShopOverviewRepository {
  final FirebaseFirestore store;
  const LegacyShopOverviewRepository(this.store);
  Future<ShopProfile> profile(String userId) async {
    if (userId.isEmpty) throw StateError('Please sign in again.');
    final row = (await store.collection('users').doc(userId).get()).data();
    if (row == null || !['owner', 'shopkeeper'].contains(row['role'])) {
      throw StateError('An approved shop profile is required.');
    }
    return ShopProfile(
      userId,
      row['username'] as String? ?? 'Shopkeeper',
      row['businessName'] as String? ?? 'Your shop',
      row['role'] as String,
    );
  }

  Stream<StockOverview> watch(ShopProfile profile) => store
      .collection('inventory')
      .where(
        profile.isOwner ? 'ownerId' : 'shopkeeper.id',
        isEqualTo: profile.userId,
      )
      .snapshots()
      .map((snapshot) {
        var available = 0;
        var sold = 0;
        for (final row in snapshot.docs) {
          if (row.data()['isSold'] == true) {
            sold++;
          } else {
            available++;
          }
        }
        return StockOverview(available, sold);
      });
}
