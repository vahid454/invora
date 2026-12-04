export const money = (value: unknown) =>
  new Intl.NumberFormat("en-IN", {
    style: "currency",
    currency: "INR",
    maximumFractionDigits: 2,
  }).format(Number(value ?? 0));
export const today = () =>
  new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Kolkata",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date());
export const dateLabel = (value: unknown) =>
  value
    ? new Intl.DateTimeFormat("en-IN", {
        timeZone: "Asia/Kolkata",
        day: "2-digit",
        month: "short",
        year: "numeric",
      }).format(
        new Date(
          String(value).length === 10
            ? String(value) + "T12:00:00+05:30"
            : String(value),
        ),
      )
    : "—";
export const value = (
  source: Record<string, unknown>,
  key: string,
  fallback = "",
) => String(source[key] ?? fallback);
export const amount = (source: Record<string, unknown>, key: string) =>
  Number(source[key] ?? 0);
export const errorText = (error: unknown) =>
  error instanceof Error
    ? error.message
    : "Something went wrong. Please try again.";
