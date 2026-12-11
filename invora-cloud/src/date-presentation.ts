/** Business dates are stored as ISO days; presentation is explicitly day/month/year. */
export const isDateField = (key: string) =>
  /(?:date|DateFrom|DateTo|AtUtc|Utc|timestamp)$|^(from|to|originalFrom|originalTo|validUntil)$/i.test(
    key,
  ) && !/^(candidate|update|validate|mandate)$/i.test(key);
export function canonicalDay(value: unknown): unknown {
  if (typeof value !== "string") return value;
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(value.trim());
  if (!m) return value;
  const iso = `${m[3]}-${m[2]}-${m[1]}`,
    d = new Date(iso);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === iso
    ? iso
    : value;
}
export function presentationDate(value: unknown): string {
  const raw = String(value ?? "");
  const m =
    /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}:\d{2})(?::\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:\d{2}))?$/.exec(
      raw,
    );
  if (!m) return raw;
  const d = new Date(raw.slice(0, 10));
  if (
    Number.isNaN(d.getTime()) ||
    d.toISOString().slice(0, 10) !== raw.slice(0, 10)
  )
    return raw;
  return `${m[3]}/${m[2]}/${m[1]}${m[4] ? ` ${m[4]} ${m[5] === "Z" ? "UTC" : m[5]}` : ""}`;
}
export const presentationDatesInText = (value: string) =>
  value.replace(/\b\d{4}-\d{2}-\d{2}\b/g, (d) => presentationDate(d));
export function normalizeDateFields<T>(value: T): T {
  if (Array.isArray(value))
    return value.map((v) => normalizeDateFields(v)) as T;
  if (!value || typeof value !== "object") return value;
  return Object.fromEntries(
    Object.entries(value).map(([k, v]) => [
      k,
      isDateField(k) ? canonicalDay(v) : normalizeDateFields(v),
    ]),
  ) as T;
}
export function sheetDateNumber(value: unknown): number | undefined {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}(T.*)?$/.test(value))
    return undefined;
  const dayPart=value.slice(0,10), parsedDay=new Date(dayPart);
  if(Number.isNaN(parsedDay.getTime()) || parsedDay.toISOString().slice(0,10)!==dayPart)return undefined;
  const ms = Date.parse(value);
  if (!Number.isFinite(ms)) return undefined;
  return ms / 86400000 + 25569;
}
/** Explicit parsing avoids locale-dependent day/month reversal in shared Sheet controls. */
export const normalizedSheetDay = (cell: string) =>
  `IF(${cell}="","",IFERROR(IF(ISNUMBER(${cell}),TEXT(${cell},"yyyy-mm-dd"),IF(REGEXMATCH(TO_TEXT(${cell}),"^[0-9]{2}/[0-9]{2}/[0-9]{4}$"),LET(daySerial,DATE(VALUE(RIGHT(${cell},4)),VALUE(MID(${cell},4,2)),VALUE(LEFT(${cell},2))),IF(TEXT(daySerial,"dd/mm/yyyy")=${cell},TEXT(daySerial,"yyyy-mm-dd"),"INVALID")),TEXT(DATEVALUE(${cell}),"yyyy-mm-dd"))),"INVALID"))`;
export const sheetDayColumn = (name: string) =>
  `MAP(${name},LAMBDA(sourceDay,IF(sourceDay="","",IFERROR(DATEVALUE(sourceDay),""))))`;
