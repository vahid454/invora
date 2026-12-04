export type Row = Record<string, unknown>;
export interface MobileUser {
  id: string;
  login: string;
  displayName: string;
  isOwner: boolean;
  isActive: boolean;
  permissions: string[];
  branchIds: string[];
}
export interface MobileSession {
  accessToken: string;
  expiresAtUtc: string;
  refreshToken: string;
  user: MobileUser;
}
export interface Branch {
  id: string;
  code: string;
  name: string;
  isActive: boolean;
}
export interface Page<T> {
  items: T[];
  page: number;
  pageSize: number;
  totalItems: number;
}
export interface Customer {
  id: string;
  name: string;
  phone: string;
  alternatePhone?: string;
  address?: string;
  stateCode?: string;
  gstin?: string;
  email?: string;
  safetyStatus?: string;
  creditLimit?: string | null;
}
export interface StockUnit {
  id: string;
  productVariantId: string;
  description: string;
  identifiers: string[];
  sellingPrice: string;
  status: string;
  condition: string;
  receivedAtUtc: string;
  cost?: string;
  purchaseValue?: string;
}
export interface Product {
  id: string;
  name: string;
  brand: string;
  category: string;
  hsn: string;
  sku: string;
  barcode?: string;
  ram: string;
  storage: string;
  color: string;
  serialized: boolean;
  requiresImei: boolean;
  sellingPrice: string;
  mrp: string;
  taxRateId: string;
  warrantyMonths: number;
  productModelId?: string;
}
export interface QuantityStock {
  id: string;
  productVariantId: string;
  name: string;
  quantity: number;
  brand: string;
  category: string;
  sellingPrice: string;
}
export interface LedgerAccount {
  id: string;
  name: string;
  phone: string;
  alternatePhone?: string;
  address?: string;
  netBalance: string;
  lenaHai: string;
  denaHai: string;
  originalDate?: string;
  firstOriginalDate?: string;
  promiseDate?: string;
  safetyStatus: string;
}
export interface SaleDraftItem {
  key: string;
  stockUnitId: string | null;
  productVariantId: string;
  description: string;
  sellingPrice: number;
  quantity: number;
  identifiers: string[];
  available: number;
}
export interface DocumentView {
  id: string;
  number: string;
  status: string;
  total: string;
  partyId?: string;
  partyName?: string;
  phone?: string;
  businessDate?: string;
  financeProvider?: string;
}
