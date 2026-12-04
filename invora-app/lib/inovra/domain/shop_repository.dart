import 'shop_models.dart';

abstract interface class ShopRepository {
  bool get isDemo;
  bool get supportsLedgerPosting;
  Future<ShopIdentity> identity();
  Stream<ShopData> watch();
  Future<void> addStock(StockDraft draft);
  Future<void> sell(SaleDraft draft);
  Future<void> recordMoney({
    required String commandId,
    required ShopCustomer customer,
    required Money amount,
    required LedgerDirection direction,
    required DateTime date,
    required String note,
    DateTime? promiseDate,
  });
  Future<void> signOut();
  void dispose();
}
