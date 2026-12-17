import {presentationDate} from "./date-presentation.js";
import PDFDocument from "pdfkit";
import { fileURLToPath } from "node:url";
import { money, decimal, type Row } from "./core.js";

const small = [
  "Zero",
  "One",
  "Two",
  "Three",
  "Four",
  "Five",
  "Six",
  "Seven",
  "Eight",
  "Nine",
  "Ten",
  "Eleven",
  "Twelve",
  "Thirteen",
  "Fourteen",
  "Fifteen",
  "Sixteen",
  "Seventeen",
  "Eighteen",
  "Nineteen",
];
function words(n: number): string {
  if (n < 20) return small[n];
  if (n < 100)
    return (
      [
        "",
        "",
        "Twenty",
        "Thirty",
        "Forty",
        "Fifty",
        "Sixty",
        "Seventy",
        "Eighty",
        "Ninety",
      ][Math.floor(n / 10)] + (n % 10 ? " " + words(n % 10) : "")
    );
  for (const [value, label] of [
    [10000000, "Crore"],
    [100000, "Lakh"],
    [1000, "Thousand"],
    [100, "Hundred"],
  ] as const)
    if (n >= value)
      return (
        words(Math.floor(n / value)) +
        " " +
        label +
        (n % value ? " " + words(n % value) : "")
      );
  return "";
}
export function amountWords(paise: number): string {
  return `INR ${words(Math.floor(paise / 100))}${paise % 100 ? " and " + words(paise % 100) + " Paise" : ""} Only`;
}
const cash = (v: unknown) =>
  (money(v ?? "0") / 100).toLocaleString("en-IN", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });

/** The roll print uses the same posted values and buyer/seller snapshots as A4. */
export function thermalInvoice(
  title: string,
  shop: Row,
  bill: Row,
): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const width = 80 * 72 / 25.4, margin = 11;
    const textWidth = width - 2 * margin;
    const margins = { top: margin, bottom: margin, left: margin, right: margin };
    const buyer = bill.billToSnapshot ?? bill.customerSnapshot ?? {};
    const name = shop.tradeName ?? shop.legalName ?? "Invora";
    const doc = new PDFDocument({
      autoFirstPage: false,
      size: [width, 780],
      margins,
      info: { Title: `${title} ${bill.number}`, Author: name },
    });
    const chunks: Buffer[] = [];
    doc.on("data", (chunk) => chunks.push(chunk));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);
    for (const weight of ["Regular", "Bold"])
      doc.registerFont(weight, fileURLToPath(
        new URL(`../assets/NotoSans-${weight}.ttf`, import.meta.url),
      ));

    const blocks: { text: string; bold: boolean; gap: number }[] = [];
    const add = (lines: unknown[], bold = false, gap = 5) => {
      const text = lines.filter(Boolean).join("\n");
      if (text) blocks.push({ text, bold, gap });
    };
    add([name, title.toUpperCase()], true);
    add([shop.legalName !== name ? shop.legalName : "", shop.address, shop.phone,
      shop.gstin && `GSTIN: ${shop.gstin}`,
      shop.compositionDealer && "Composition taxable person. Not eligible to collect tax on supplies.",
      `Invoice ${bill.number} · ${presentationDate(bill.businessDate)}`]);
    add([`Bill to: ${buyer.businessName || buyer.name || "Customer"}`, buyer.address,
      buyer.phone, buyer.gstin && `GSTIN: ${buyer.gstin}`,
      `Place of supply: ${bill.supplyStateName ?? bill.supplyStateCode ?? shop.stateCode ?? ""}`,
      shop.gstRegistered && !shop.compositionDealer && "Reverse charge: No"]);
    add(["ITEMS  ·  INR"], true);
    for (const item of bill.items ?? []) {
      add([item.description, ...(item.identifiers ?? []),
        `${item.quantity} × INR ${cash(item.unitPrice)}  ·  Line total INR ${cash(item.total)}`,
        item.hsn && `HSN / SAC ${item.hsn}`,
        shop.gstRegistered && !shop.compositionDealer &&
          `Taxable INR ${cash(item.taxable)} · GST ${item.rate ?? 0}%`,
        money(item.igst ?? "0") ? `IGST INR ${cash(item.igst)}` :
          money(item.cgst ?? "0") || money(item.sgst ?? "0")
            ? `CGST INR ${cash(item.cgst)} · SGST / UTGST INR ${cash(item.sgst)}` : "",
      ]);
    }
    if (shop.gstRegistered && !shop.compositionDealer) {
      add([`Taxable total INR ${cash(bill.taxable)}`, money(bill.igst ?? "0") ?
        `IGST INR ${cash(bill.igst)}` : `CGST INR ${cash(bill.cgst)} · SGST / UTGST INR ${cash(bill.sgst)}`]);
    }
    add([`INVOICE TOTAL INR ${cash(bill.total)}`], true);
    add([amountWords(money(bill.total)), bill.finance?.provider &&
      `Finance: ${bill.finance.provider}`, bill.finance?.reference &&
      `Reference: ${bill.finance.reference}`, bill.note, shop.declaration,
      "Authorised signatory"]);

    const style = (bold: boolean) => doc.font(bold ? "Bold" : "Regular").fontSize(bold ? 10 : 8.5);
    doc.x = 0;
    doc.y = 0;
    const height = blocks.reduce((total, block) =>
      total + style(block.bold).heightOfString(block.text, {width: textWidth}) + block.gap,
      2 * margin + 26);
    // Short invoices use only the paper needed. Longer ones paginate.
    doc.addPage({size: [width, Math.min(780, Math.ceil(height))], margins});
    for (const block of blocks) {
      style(block.bold).text(block.text, {width: textWidth});
      doc.y += block.gap;
    }
    doc.end();
  });
}

/** Printed from the immutable posted snapshot; never recalculates a tax bill. */
export function invoiceDocument(
  title: string,
  shop: Row,
  bill: Row,
): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({
      size: "A4",
      margin: 34,
      bufferPages: true,
      info: {
        Title: `${title} ${bill.number}`,
        Author: shop.tradeName ?? shop.legalName ?? "Invora",
      },
    });
    const chunks: Buffer[] = [];
    doc.on("data", (b) => chunks.push(b));
    doc.on("end", () => resolve(Buffer.concat(chunks)));
    doc.on("error", reject);
    for (const weight of ["Regular", "Bold"])
      doc.registerFont(
        weight,
        fileURLToPath(
          new URL(`../assets/NotoSans-${weight}.ttf`, import.meta.url),
        ),
      );
    const compact = shop.invoiceLayout === "compact",
      repairInvoice = (bill.items ?? []).some((l: Row) => l.repairServiceJobId);
    const ink = "#182943",
      muted = "#556276",
      border = "#CBD3DF",
      width = 527;
    const text = (
      value: unknown,
      x: number,
      y: number,
      w: number,
      size = 9,
      bold = false,
      align: "left" | "right" | "center" = "left",
    ) => {
      doc
        .font(bold ? "Bold" : "Regular")
        .fontSize(size)
        .fillColor(ink)
        .text(String(value ?? ""), x, y, { width: w, align });
      return doc.y;
    };
    const line = (y: number) => {
      doc
        .moveTo(34, y)
        .lineTo(561, y)
        .strokeColor(border)
        .lineWidth(0.5)
        .stroke();
    };
    const grid = (y: number, h: number, widths: number[]) => {
      doc.rect(34, y, 527, h).strokeColor(border).lineWidth(0.5).stroke();
      let x = 34;
      for (const w of widths.slice(0, -1)) {
        x += w;
        doc
          .moveTo(x, y)
          .lineTo(x, y + h)
          .stroke();
      }
    };
    const heading = (continued = false) => {
      text(title.toUpperCase(), 34, 30, width, 13, true, "center");
      doc.roundedRect(34, 27, 5, 17, 2).fill("#087C72");
      line(52);
      const nameEnd = text(
        shop.tradeName ?? shop.legalName ?? "Invora",
        42,
        64,
        320,
        compact ? 20 : 23,
        true,
      );
      const sellerEnd = text(
        [
          shop.address,
          [shop.phone, shop.email].filter(Boolean).join(" / "),
          shop.gstRegistered ? `GSTIN: ${shop.gstin}` : "GST: Not registered",
        ]
          .filter(Boolean)
          .join("\n"),
        42,
        nameEnd + 5,
        320,
        8.5,
      );
      text(
        `${bill.isQuotation ? "QUOTATION" : title.includes("Credit") ? "CREDIT NOTE" : "INVOICE"} NO.`,
        385,
        66,
        176,
        8,
        true,
      );
      const metaEnd = text(
        [
          bill.number,
          `Date: ${presentationDate(bill.businessDate)}`,
          bill.originalInvoiceNumber
            ? `Against: ${bill.originalInvoiceNumber}`
            : "",
          bill.validUntil ? `Valid until: ${presentationDate(bill.validUntil)}` : "",
          continued ? "Continued" : "",
        ]
          .filter(Boolean)
          .join("\n"),
        385,
        82,
        176,
        10,
        true,
      );
      doc.y = Math.max(sellerEnd, metaEnd) + 15;
      doc
        .rect(34, 52, 527, doc.y - 52)
        .strokeColor(border)
        .lineWidth(0.5)
        .stroke();
      doc.moveTo(374, 52).lineTo(374, doc.y).stroke();
      doc.y += 12;
    };
    const ensure = (h: number) => {
      if (doc.y + h > 780) {
        doc.addPage();
        heading(true);
      }
    };
    heading();
    const p = bill.billToSnapshot ?? bill.customerSnapshot ?? {},
      top = doc.y;
    text("CUSTOMER / BILL TO", 42, top, 300, 8, true);
    const buyerNameEnd = text(
      p.businessName || p.name || "Customer",
      42,
      top + 16,
      511,
      14,
      true,
    );
    const buyerEnd = text(
      [
        p.businessName && p.name && p.name !== p.businessName ? `Recipient: ${p.name}` : "",
        p.address,
        [p.phone, p.alternatePhone].filter(Boolean).join(" / "),
        p.gstin ? `GSTIN: ${p.gstin}` : "",
        bill.note ? `Note: ${bill.note}` : "",
      ]
        .filter(Boolean)
        .join("\n"),
      42,
      buyerNameEnd + 5,
      320,
    );
    const supplyEnd = text(
      [
        `Place of supply: ${bill.supplyStateName ?? bill.supplyStateCode ?? shop.stateCode ?? ""}`,
        "Reverse charge: No",
        bill.finance?.provider ? `Finance: ${bill.finance.provider}` : "",
        bill.finance?.reference ? `Reference: ${bill.finance.reference}` : "",
      ]
        .filter(Boolean)
        .join("\n"),
      385,
      buyerNameEnd + 5,
      176,
      8.5,
    );
    doc.y = Math.max(buyerEnd, supplyEnd) + 12;
    doc
      .rect(34, top - 5, 527, doc.y - top + 5)
      .strokeColor(border)
      .lineWidth(0.5)
      .stroke();
    doc
      .moveTo(374, buyerNameEnd + 2)
      .lineTo(374, doc.y)
      .stroke();
    doc.y += 12;
    const itemCount = (bill.items ?? []).reduce(
      (n: number, l: Row) => n + Number(l.quantity),
      0,
    );
    text(
      `${bill.isQuotation ? "ESTIMATED ITEMS" : "GOODS SUPPLIED"}  ·  ${(bill.items ?? []).length} lines  ·  ${itemCount} PCS`,
      34,
      doc.y,
      width,
      8,
      true,
    );
    doc.y += 10;
    const columns = [24, 210, 60, 30, 67, 40, 96];
    const tableHead = () => {
      const y = doc.y;
      doc.rect(34, y, width, 29).fill("#E6F1ED");
      grid(y, 29, columns);
      let x = 34;
      [
        "Sl",
        "Description of goods / items",
        "HSN / SAC",
        "Qty",
        "Net rate",
        "GST %",
        "Taxable INR",
      ].forEach((label, i) => {
        text(
          label,
          x + 5,
          y + 8,
          columns[i] - 10,
          7.5,
          true,
          i >= 3 ? "right" : "left",
        );
        x += columns[i];
      });
      doc.y = y + 33;
    };
    tableHead();
    for (const [index, item] of (bill.items ?? []).entries()) {
      const desc = [
        item.description,
        ...(item.identifiers ?? []),
        item.repairServiceJobId
          ? "Repair service · agreed job terms"
          : compact
            ? ""
            : "Service Center Warranty",
      ]
        .filter(Boolean)
        .join("\n");
      doc.font("Bold").fontSize(8.5);
      const h = Math.max(
        compact ? 35 : 43,
        doc.heightOfString(desc, { width: 200 }) + 10,
      );
      if (doc.y + h > 760) {
        doc.addPage();
        heading(true);
        tableHead();
      }
      const y = doc.y,
        qty = Number(item.quantity) || 1;
      const values = [
        index + 1,
        desc,
        item.hsn,
        qty,
        cash(decimal(Math.round(money(item.taxable) / qty))),
        Number(item.rate ?? 0).toString(),
        cash(item.taxable),
      ];
      let x = 34;
      values.forEach((v, i) => {
        text(
          v,
          x + 5,
          y + 6,
          columns[i] - 10,
          8.5,
          i === 1,
          i >= 3 ? "right" : "left",
        );
        x += columns[i];
      });
      doc.y = y + h;
      grid(y, h, columns);
      doc.y += 3;
    }
    ensure(155);
    doc.y += 10;
    const noteY = doc.y;
    text(
      bill.isQuotation
        ? "QUOTATION ONLY · Not a tax invoice. No stock is reserved, payment received or customer debt posted. Prices and availability are confirmed when invoicing."
        : "Net rates and taxable values reflect all applied discounts. GST is shown separately below.",
      34,
      noteY,
      270,
      8,
    );
    let y = noteY;
    const totalRow = (label: string, value: unknown, bold = false) => {
      text(label, 345, y, 112, bold ? 11 : 9, bold);
      text(cash(value), 460, y, 101, bold ? 13 : 9, bold, "right");
      y += bold ? 25 : 18;
    };
    totalRow("Taxable value", bill.taxable);
    if (money(bill.igst)) totalRow("IGST", bill.igst);
    else {
      totalRow("CGST", bill.cgst);
      totalRow("SGST / UTGST", bill.sgst);
    }
    line(y);
    y += 9;
    totalRow(
      bill.isQuotation ? "Quote total" : "Invoice total",
      bill.total,
      true,
    );
    doc.y = y + 15;
    ensure(150);
    const chargeEnd = text(
      `Amount chargeable (in words): ${amountWords(money(bill.total))}`,
      34,
      doc.y,
      width,
      9,
      true,
    );
    doc.y = chargeEnd + 18;
    const groups = new Map<string, Row>();
    for (const item of bill.items ?? []) {
      const key = `${item.hsn}:${item.rate}`,
        old = groups.get(key) ?? {
          hsn: item.hsn,
          rate: item.rate,
          taxable: 0,
          cgst: 0,
          sgst: 0,
          igst: 0,
        };
      for (const k of ["taxable", "cgst", "sgst", "igst"])
        old[k] += money(item[k]);
      groups.set(key, old);
    }
    const taxHead = () => {
      const y = doc.y;
      doc.rect(34, y, width, 26).fill("#E6F1ED");
      grid(y, 26, [75, 75, 75, 75, 75, 75, 77]);
      [
        "HSN / SAC",
        "GST %",
        "Taxable INR",
        "CGST INR",
        "SGST / UT INR",
        "IGST INR",
        "Total tax INR",
      ].forEach((label, i) => text(label, 39 + i * 75, y + 8, 65, 7, true));
      doc.y = y + 30;
    };
    taxHead();
    for (const g of groups.values()) {
      if (doc.y + 28 > 760) {
        doc.addPage();
        heading(true);
        taxHead();
      }
      const y = doc.y;
      [
        g.hsn,
        Number(g.rate).toString(),
        cash(decimal(g.taxable)),
        cash(decimal(g.cgst)),
        cash(decimal(g.sgst)),
        cash(decimal(g.igst)),
        cash(decimal(g.cgst + g.sgst + g.igst)),
      ].forEach((v, i) => text(v, 39 + i * 75, y + 4, 65, 8));
      doc.y = y + 27;
      grid(y, 27, [75, 75, 75, 75, 75, 75, 77]);
    }
    ensure(110);
    doc.y += 14;
    const tax = money(bill.cgst) + money(bill.sgst) + money(bill.igst);
    doc.y =
      text(
        `Tax amount (in words): ${amountWords(tax)}`,
        34,
        doc.y,
        width,
        8.5,
      ) + 17;

    if (
      shop.printPaymentInfo &&
      !bill.isQuotation &&
      (bill.request?.payments ?? []).length
    ) {
      ensure(95);
      doc.y =
        text(
          "Received at issue: " +
            bill.request.payments
              .map(
                (p: Row) =>
                  `${({ 1: "Cash", 2: "UPI", 3: "Card", 4: "Bank", 5: "Cheque", 6: "Other" } as Row)[p.method] ?? "Payment"} INR ${cash(p.amount)}`,
              )
              .join(" · "),
          34,
          doc.y,
          width,
          8,
        ) + 10;
    }
    const termsY = doc.y;
    text(
      repairInvoice ? "REPAIR / GOODS TERMS" : "SERVICE CENTER WARRANTY",
      34,
      termsY,
      300,
      8.5,
      true,
    );
    const termsEnd = text(
      (repairInvoice
        ? "Repair services follow the recorded job estimate and agreed terms. "
        : "") +
        "Manufacturer warranty for goods is covered by the authorised service partner, not the shop. Please visit the authorised service centre for warranty service." +
        (shop.declaration ? `\n${shop.declaration}` : ""),
      34,
      termsY + 16,
      310,
      8,
    );
    text(
      `For ${shop.tradeName ?? shop.legalName ?? "the shop"}`,
      370,
      termsY,
      191,
      9,
      true,
      "right",
    );
    text(
      "Authorised signatory",
      370,
      Math.max(termsY + 55, termsEnd),
      191,
      8,
      false,
      "right",
    );
    const notes = [...(bill.invoiceNotes ?? []).map((n: Row) => n.note)].filter(
      Boolean,
    );
    for (const note of notes) {
      doc.font("Regular").fontSize(8.5);
      const h = doc.heightOfString(String(note), { width }) + 36;
      ensure(h);
      doc.y += 12;
      const y = doc.y;
      text("NOTE", 34, y, width, 8, true);
      doc.y = text(note, 34, y + 14, width, 8.5) + 8;
    }
    const range = doc.bufferedPageRange();
    for (let i = 0; i < range.count; i++) {
      doc.switchToPage(i);
      doc
        .font("Regular")
        .fontSize(7)
        .fillColor(muted)
        .text(`Computer generated ${title.toLowerCase()} · Invora`, 34, 792, {
          width: 420,
          lineBreak: false,
        });
      doc.text(`Page ${i + 1} of ${range.count}`, 465, 792, {
        width: 96,
        align: "right",
        lineBreak: false,
      });
    }
    doc.end();
  });
}
