import {isDateField,presentationDate,presentationDatesInText} from "./date-presentation.js";
import PDFDocument from "pdfkit";
import { fileURLToPath } from "node:url";
import { check, decimal, money, type Row } from "./core.js";
import QRCode from "qrcode";
import { invoiceDocument } from "./invoice-document.js";

const font = (bold = false) =>
  fileURLToPath(
    new URL(
      `../assets/NotoSans-${bold ? "Bold" : "Regular"}.ttf`,
      import.meta.url,
    ),
  );
export async function pdf(
  title: string,
  shop: Row,
  rows: Row[],
  columns: {
    key: string;
    label: string;
    width: number;
    align?: "left" | "right";
  }[],
  invoice?: Row,
  options: { repeatHeaders?: boolean } = {},
): Promise<Buffer> {
  if (invoice) return invoiceDocument(title, shop, invoice);
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({
      size: "A4",
      margins: { top: 36, bottom: 40, left: 34, right: 34 },
      bufferPages: true,
    });
    const chunks: Buffer[] = [];
    doc.on("data", (b) => chunks.push(b));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);
    doc.registerFont("Body", font()).registerFont("Bold", font(true));
    const collectionPrint = columns === collectionColumns;
    const ink = (color: string) => collectionPrint ? "#000000" : color;
    const header = () => {
      doc
        .font("Bold")
        .fontSize(21)
        .fillColor(ink("#14284A"))
        .text(shop.tradeName ?? shop.legalName ?? "Invora");
      doc
        .font("Body")
        .fontSize(9)
        .fillColor(ink("#46536B"))
        .text(
          [shop.address, shop.phone, shop.gstin ? `GSTIN: ${shop.gstin}` : ""]
            .filter(Boolean)
            .join(" · "),
        );
      doc.moveDown(0.7);
      doc.font("Bold").fontSize(14).fillColor(ink("#14284A")).text(title);
      doc
        .font("Body")
        .fontSize(8)
        .fillColor(ink("#46536B"))
        .text(
          `Generated ${presentationDate(new Date().toISOString())}`,
        );
      if (shop.reportContext)
        doc.font("Body").fontSize(8).text(presentationDatesInText(shop.reportContext), { width: 527 });
      doc.moveDown();
    };
    header();
    const borders = (y: number, height: number) => {
      doc.save().strokeColor("#000000").lineWidth(0.7);
      doc.rect(34, y, 527, height).stroke();
      let edge = 34;
      for (const column of columns.slice(0, -1)) {
        edge += column.width;
        doc.moveTo(edge, y).lineTo(edge, y + height).stroke();
      }
      doc.restore();
    };
    const tableHeader = () => {
      const y = doc.y;
      const h = Math.max(
        25,
        ...columns.map(
          (c) =>
            doc
              .font("Bold")
              .fontSize(8)
              .heightOfString(c.label, { width: c.width - 10 }) + 12,
        ),
      );
      doc.rect(34, y, 527, h).fill(collectionPrint ? "#ffffff" : "#edf2fc");
      let x = 39;
      for (const c of columns) {
        doc
          .fillColor(ink("#14284A"))
          .font("Bold")
          .fontSize(8)
          .text(c.label, x, y + 6, {
            width: c.width - 10,
            align: c.align ?? "left",
          });
        x += c.width;
      }
      if (collectionPrint) borders(y, h);
      doc.y = y + h + (collectionPrint ? 0 : 5);
    };
    tableHeader();
    const measure = (v: string, i: number) =>
      doc
        .font("Body")
        .fontSize(9)
        .heightOfString(v || " ", { width: columns[i].width - 10 });
    const newPage = () => {
      doc.addPage();
      if (options.repeatHeaders !== false) {
        header();
        tableHeader();
      }
    };
    for (const row of rows) {
      let values = columns.map((c) => isDateField(c.key) ? presentationDate(row[c.key] ?? "—") : String(row[c.key] ?? "—"));
      // Split unusually long notes into continuation rows instead of allowing
      // PDFKit to create unheaded pages or print through a numeric column.
      while (values.some((v) => v.length)) {
        let available = doc.page.height - 65 - doc.y;
        const wanted = Math.max(
          28,
          ...values.map((v, i) => measure(v, i) + 14),
        );
        if (
          available < 40 ||
          (wanted > available && wanted < doc.page.height - 65 - 190)
        ) {
          newPage();
          available = doc.page.height - 65 - doc.y;
        }
        const parts = values.map((v, i) => {
          if (measure(v, i) <= available - 14) return v;
          let lo = 0,
            hi = v.length;
          while (lo < hi) {
            const mid = Math.ceil((lo + hi) / 2);
            if (measure(v.slice(0, mid), i) <= available - 14) lo = mid;
            else hi = mid - 1;
          }
          check(
            lo > 0,
            "Report header leaves insufficient space for a table row.",
          );
          const cut = v.lastIndexOf(" ", lo);
          return v.slice(0, cut > lo / 2 ? cut : lo);
        });
        const h = Math.max(collectionPrint ? 48 : 28, ...parts.map((v, i) => measure(v, i) + 14)),
          y = doc.y;
        let x = 39;
        parts.forEach((v, i) => {
          doc
            .font("Body")
            .fontSize(9)
            .fillColor(ink("#14284A"))
            .text(v, x, y + 5, {
              width: columns[i].width - 10,
              align: columns[i].align ?? "left",
            });
          x += columns[i].width;
        });
        doc
          .moveTo(34, y + h)
          .lineTo(561, y + h)
          .strokeColor("#dfe5ef")
          .stroke();
        if (collectionPrint) borders(y, h);
        doc.y = y + h + (collectionPrint ? 0 : 3);
        values = values.map((v, i) => v.slice(parts[i].length).trimStart());
        if (values.some((v) => v.length)) newPage();
      }
    }
    const range = doc.bufferedPageRange();
    for (let i = range.start; i < range.start + range.count; i++) {
      doc.switchToPage(i);
      doc
        .font("Body")
        .fontSize(8)
        .fillColor(ink("#66738b"))
        .text(
          `Invora · ${i + 1} / ${range.count} · Private shop report`,
          34,
          doc.page.height - 52,
          { lineBreak: false },
        );
    }
    doc.end();
  });
}
export const collectionColumns = [
  { key: "originalDate", label: "Original Date", width: 67 },
  { key: "name", label: "Customer & Contact", width: 118 },
  { key: "details", label: "Entry Notes", width: 124 },
  {
    key: "originalAmount",
    label: "Original Payment INR",
    width: 75,
    align: "right" as const,
  },
  {
    key: "lenaHai",
    label: "Remaining Payment INR",
    width: 75,
    align: "right" as const,
  },
  { key: "collectionNotes", label: "Notes", width: 68 },
];
export function collectionRows(rows: Row[], q: Row = {}): Row[] {
  // One row per open source keeps original dates and amounts unambiguous and
  // prevents a repeat borrower's entire history overflowing one table cell.
  const result = rows.flatMap((r) =>
    (r.origins?.length ? r.origins : [{}]).map((o: Row) => ({
      ...r,
      // Reserved for handwritten collection updates.
      collectionNotes: "",
      originalDate: o.businessDate ?? r.originalDate,
      originalAmount:
        o.originalAmount ?? o.sourceOriginalAmount ?? o.debit ?? "—",
      lenaHai: o.remaining ?? r.lenaHai,
      name: [
        r.name,
        r.phone,
        r.alternatePhone,
        r.companionName
          ? `Reference: ${r.companionName} ${r.companionPhone ?? ""}`
          : "",
      ]
        .filter(Boolean)
        .join("\n"),
      details: [
        "Entry",
        o.note,
        r.latestNote ? `Note: ${r.latestNote}` : "",
        r.promiseDate ? `Promise: ${presentationDate(r.promiseDate)}` : "",
        r.nextContactDate ? `Next contact: ${presentationDate(r.nextContactDate)}` : "",
        r.lastOutcome ? `Last outcome: ${r.lastOutcome}` : "",
        r.filteredSources
          ? `Full customer balance INR ${r.accountNetBalance}`
          : "",
      ]
        .filter(Boolean)
        .join("\n"),
    })),
  );
  if (!q.sortBy || q.sortBy === "originalDate")
    result.sort(
      (a, b) =>
        (q.sortDirection === "desc" ? -1 : 1) *
          String(a.originalDate ?? "9999").localeCompare(
            String(b.originalDate ?? "9999"),
          ) || a.name.localeCompare(b.name),
    );
  return result;
}
/** Only public label fields; never copy cost, margin or supplier notes. */
export function labelFields(row: Row, showPrice = false) {
  const name = String(row.name || row.description || "Item");
  const price = showPrice
    ? (() => {
        check(
          row.sellingPrice != null && row.sellingPrice !== "",
          "Set the item's selling price before printing a price label.",
        );
        return `₹${decimal(money(row.sellingPrice))}`;
      })()
    : "";
  return {
    name,
    variant: [row.ram, row.storage, row.color].filter(Boolean).join(" / "),
    identity: row.imei1
      ? `IMEI ${row.imei1}`
      : row.serial
        ? `SN ${row.serial}`
        : String(row.sku || row.id),
    price,
  };
}

export function labelRequest(q: Row) {
  check(
    q.kind === "unit" || q.kind === "product",
    "Choose device or product labels.",
  );
  check(
    q.showPrice == null || q.showPrice === "true" || q.showPrice === "false",
    "Choose whether to show price on labels.",
  );
  const copies = Number(q.copies ?? 1);
  check(
    Number.isInteger(copies) && copies >= 1 && copies <= 50,
    "Choose 1–50 whole copies per item.",
  );
  return { kind: q.kind, copies, showPrice: q.showPrice === "true" };
}

export async function labels(
  shopId: string,
  rows: Row[],
  size: string,
  copies: number,
  options: { shopName?: string; showPrice?: boolean } = {},
): Promise<Buffer> {
  const sizes: Record<string, number[]> = {
    "50x30": [50, 30],
    "40x20": [40, 20],
    "30x20": [30, 20],
  };
  check(sizes[size], "Choose 50×30, 40×20 or 30×20 mm labels.");
  check(
    Number.isInteger(copies) &&
      copies >= 1 &&
      copies <= 50 &&
      rows.length > 0 &&
      rows.length * copies <= 200,
    "Print at most 200 labels per batch, with 1–50 whole copies per item.",
  );
  const fields = rows.map((r) => labelFields(r, options.showPrice === true));
  const [w, h] = sizes[size].map((v) => (v * 72) / 25.4);
  const images = await Promise.all(
    rows.map((r) =>
      QRCode.toBuffer(`INVORA:${shopId}:${r.id}`, {
        errorCorrectionLevel: "M",
        margin: 4,
        width: 360,
      }),
    ),
  );
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({
        size: [w, h],
        margin: 3,
        autoFirstPage: false,
      }),
      chunks: Buffer[] = [];
    doc.on("data", (b) => chunks.push(b));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);
    doc.registerFont("Body", font()).registerFont("Bold", font(true));
    const large = size === "50x30",
      header = large ? 14 : 11;
    const footerHeight = large ? 18 : 9;
    const qr = Math.min(h - header - footerHeight - 4, w * 0.43);
    const x = qr + 6,
      width = w - x - 3,
      bottom = h - footerHeight - 3;
    fields.forEach((f, i) => {
      for (let c = 0; c < copies; c++) {
        doc.addPage();
        doc
          .fillColor("black")
          .font("Bold")
          .fontSize(large ? 7.5 : 6.3)
          .text(options.shopName?.trim() || "Invora", 3, 2, {
            width: w - 6,
            height: header - 2,
            ellipsis: true,
            lineGap: 0,
          });
        doc.image(images[i], 2, header, { width: qr, height: qr });
        const priceHeight = f.price ? (large ? 13 : 10) : 0;
        const variantHeight = f.variant ? (large ? 16 : 9) : 0;
        const nameHeight = bottom - header - priceHeight - variantHeight - 2;
        doc
          .font("Bold")
          .fontSize(large ? 7.4 : 6.2)
          .text(f.name, x, header, {
            width,
            height: nameHeight,
            ellipsis: true,
            lineGap: 0,
          });
        if (f.variant)
          doc
            .font("Body")
            .fontSize(large ? 6.2 : 5.4)
            .text(f.variant, x, bottom - priceHeight - variantHeight - 1, {
              width,
              height: variantHeight,
              ellipsis: true,
              lineGap: 0,
            });
        if (f.price) {
          doc.font("Bold");
          let priceSize = large ? 10 : 8;
          while (
            priceSize > 6 &&
            doc.fontSize(priceSize).widthOfString(f.price) > width
          )
            priceSize -= 0.25;
          check(
            doc.fontSize(priceSize).widthOfString(f.price) <= width,
            "Price needs a larger label. Choose 50×30 mm.",
          );
          doc.text(f.price, x, bottom - priceHeight, {
            width,
            height: priceHeight,
            lineBreak: false,
          });
        }
        doc.font("Body").fontSize(large ? 6.2 : 5.2);
        check(
          doc.heightOfString(f.identity, { width: w - 6, lineGap: 0 }) <=
            footerHeight,
          "The full identity does not fit this paper. Choose a larger label or print a stock report.",
        );
        doc.text(f.identity, 3, bottom, {
          width: w - 6,
          height: footerHeight,
          lineGap: 0,
        });
      }
    });
    doc.end();
  });
}
