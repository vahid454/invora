export function parseMoney(
  input: string,
  label = "Amount",
  positive = false,
): string {
  const text = input.trim() || "0";
  if (!/^\d{1,14}(\.\d{1,2})?$/.test(text))
    throw new Error(
      label + " must be a nonnegative amount with at most two decimal places.",
    );
  if (positive && Number(text) <= 0)
    throw new Error(label + " must be greater than zero.");
  if (Number(text) > 99999999999999)
    throw new Error(label + " exceeds the supported range.");
  return Number(text).toFixed(2);
}
export const paise = (input: string | number) =>
  Math.round(Number(input) * 100);
export function normalizeServer(input: string): string {
  const url = new URL(input.trim());
  if (
    url.protocol !== "https:" &&
    !(
      url.protocol === "http:" &&
      /^(localhost|127\.0\.0\.1|10\.\d+\.\d+\.\d+|192\.168\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+)$/.test(
        url.hostname,
      )
    )
  )
    throw new Error(
      "Use an HTTPS shop address, or a private network address for local setup.",
    );
  if (url.username || url.password || url.search || url.hash)
    throw new Error(
      "Enter the shop server address without passwords, query strings or fragments.",
    );
  return (
    url.origin + url.pathname.replace(/\/api\/v1\/?$/, "").replace(/\/$/, "")
  );
}
export const canContact = (status?: string) => !status || status === "Clear";
export function addDraftItem<
  T extends {
    key: string;
    quantity: number;
    available: number;
    stockUnitId: string | null;
  },
>(items: T[], item: T): T[] {
  const found = items.find((x) => x.key === item.key);
  if (!found) return [...items, item];
  if (found.stockUnitId || found.quantity >= found.available) return items;
  return items.map((x) =>
    x.key === item.key ? { ...x, quantity: x.quantity + 1 } : x,
  );
}
