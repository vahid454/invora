import * as Crypto from "expo-crypto";
import { useLocalSearchParams, useRouter } from "expo-router";
import { useRef, useState } from "react";
import { Alert, Text, View } from "react-native";
import {
  Access,
  Card,
  Caption,
  Chips,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { PartyPicker } from "@/components/party-picker";
import { useAuth } from "@/lib/auth";
import { useData, query, useDebounced } from "@/lib/use-data";
import { errorText, today } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { Customer, DocumentView, Page, Product, Row } from "@/lib/types";
type Device = {
  id: string;
  imei1: string;
  imei2: string;
  serial: string;
  ram: string;
  storage: string;
  color: string;
};
export default function Receive() {
  const router = useRouter();
  const params = useLocalSearchParams<{ purchase?: string }>();
  const { request, branchId, can } = useAuth();
  const [mode, setMode] = useState(params.purchase ? "purchase" : "stock");
  const [product, setProduct] = useState<Product | null>(null);
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [name, setName] = useState("");
  const [brand, setBrand] = useState("Generic");
  const [category, setCategory] = useState("Mobile");
  const [track, setTrack] = useState("device");
  const [hsn, setHsn] = useState("85171300");
  const [tax, setTax] = useState("");
  const [cost, setCost] = useState("");
  const [price, setPrice] = useState("");
  const [qty, setQty] = useState("1");
  const [devices, setDevices] = useState<Device[]>([
    {
      id: Crypto.randomUUID(),
      imei1: "",
      imei2: "",
      serial: "",
      ram: "",
      storage: "",
      color: "",
    },
  ]);
  const [supplier, setSupplier] = useState<Customer | null>(null);
  const [invoice, setInvoice] = useState("");
  const [date, setDate] = useState(today());
  const [reason, setReason] = useState("Stock physically counted at shop");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const pending = useRef<{
    prepared?: {
      product: Product;
      quantity: number;
      unitCost: string;
      devices: unknown[];
    }[];
    draftId?: string;
    key: string;
    input?: string;
  }>({ key: Crypto.randomUUID() });
  const products = useData<Page<Product>>(
    term.length >= 2
      ? "/products?" + query({ search: term, pageSize: 8 })
      : null,
  );
  const taxes = useData<Row[]>("/tax-rates");
  const selectedTax =
    tax ||
    String(
      taxes.data?.find((x) => x.isActive && String(x.rate) === "18")?.id ??
        taxes.data?.find((x) => x.isActive)?.id ??
        "",
    );
  const brands = useData<string[]>("/brands");
  const categories =
    useData<{ name: string; requiresImei: boolean; group: string }[]>(
      "/categories",
    );
  const serialized = product ? product.serialized : track === "device";
  const mobile = product
    ? product.requiresImei
    : category.toLowerCase().includes("mobile");
  const choose = (p: Product) => {
    setProduct(p);
    setName(p.name);
    setBrand(p.brand);
    setCategory(p.category);
    setHsn(p.hsn);
    setTax(p.taxRateId);
    setPrice(p.sellingPrice);
    setSearch("");
  };
  const update = (id: string, key: keyof Device, value: string) =>
    setDevices((rows) =>
      rows.map((x) => (x.id === id ? { ...x, [key]: value } : x)),
    );
  const save = async () => {
    setBusy(true);
    setError("");
    try {
      const unitCost = parseMoney(cost, "Purchase cost");
      const sellingPrice = parseMoney(price, "Selling price", true);
      const quantity = serialized ? devices.length : Number(qty);
      if (!Number.isInteger(quantity) || quantity < 1)
        throw new Error("Enter a positive whole quantity.");
      if (serialized) {
        const ids = new Set<string>();
        for (const row of devices) {
          if (mobile && !/^\d{15}$/.test(row.imei1))
            throw new Error("Every phone needs a 15-digit IMEI.");
          if (!row.imei1 && !row.serial)
            throw new Error("Every tracked device needs IMEI or serial.");
          for (const value of [row.imei1, row.imei2, row.serial].filter(
            Boolean,
          )) {
            if (ids.has(value.toUpperCase()))
              throw new Error("An identity is repeated.");
            ids.add(value.toUpperCase());
          }
        }
      }
      const deviceStock = serialized
        ? devices.map((x) => ({
            device: {
              imei1: x.imei1 || null,
              imei2: x.imei2 || null,
              serial: x.serial || null,
            },
            ram: x.ram,
            storage: x.storage,
            color: x.color,
            unitCost,
            sellingPrice,
            mrp: sellingPrice,
          }))
        : null;
      const productInput = {
        name,
        brand,
        category,
        hsn,
        taxRateId: selectedTax,
        sku:
          "ITEM-" +
          pending.current.key.replaceAll("-", "").slice(0, 16).toUpperCase(),
        barcode: null,
        ram: "",
        storage: "",
        color: "",
        serialized,
        sellingPrice,
        mrp: sellingPrice,
        warrantyMonths: product?.warrantyMonths ?? (mobile ? 12 : 0),
        productModelId: product?.productModelId ?? null,
      };
      if (mode === "purchase") {
        if (!supplier || !invoice.trim())
          throw new Error("Choose a supplier and enter their invoice number.");
        const signature = JSON.stringify({
          productInput,
          quantity,
          unitCost,
          deviceStock,
          supplier: supplier.id,
          invoice,
          date,
        });
        if (pending.current.input && pending.current.input !== signature)
          throw new Error(
            "A purchase draft is already prepared. Retry with the original details.",
          );
        pending.current.input = signature;
        if (!pending.current.prepared) {
          pending.current.prepared = await request("/products/for-purchase", {
            method: "POST",
            idempotencyKey: pending.current.key,
            body: { product: productInput, quantity, unitCost, deviceStock },
          });
        }
        const body = {
          branchId,
          supplierId: supplier.id,
          supplierInvoice: invoice,
          businessDate: date,
          items: pending.current.prepared!.map((x) => ({
            productVariantId: x.product.id,
            quantity: x.quantity,
            unitCost: x.unitCost,
            discount: "0.00",
            taxInclusive: true,
            devices: x.devices,
          })),
        };
        await request("/purchases/quote", { method: "POST", body });
        if (!pending.current.draftId) {
          const draft = await request<DocumentView>("/purchases", {
            method: "POST",
            idempotencyKey: pending.current.key + "-draft",
            body,
          });
          pending.current.draftId = draft.id;
        }
        await request("/purchases/" + pending.current.draftId + "/complete", {
          method: "POST",
          idempotencyKey: pending.current.key + "-complete",
          body: {},
        });
      } else if (product) {
        if (serialized)
          await request("/inventory/devices", {
            method: "POST",
            idempotent: true,
            body: {
              branchId,
              productVariantId: product.id,
              reason,
              devices: deviceStock,
            },
          });
        else
          await request("/inventory/adjustments", {
            method: "POST",
            idempotent: true,
            body: {
              branchId,
              productVariantId: product.id,
              quantity,
              unitCost,
              reason,
              devices: null,
            },
          });
      } else
        await request("/products/with-stock", {
          method: "POST",
          idempotencyKey: pending.current.key,
          body: {
            product: productInput,
            branchId,
            quantity,
            unitCost,
            reason,
            deviceStock,
          },
        });
      Alert.alert(
        "Stock received",
        mode === "purchase"
          ? "Purchase and supplier payable are recorded. Stock is available to sell."
          : "Stock and its cost are recorded with an audit entry.",
        [{ text: "View stock", onPress: () => router.replace("/inventory") }],
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Access permission={can("inventory.create") || can("inventory.adjust")}>
      <Screen>
        <Header title="Receive stock." kicker="ONE RECEIVING FLOW" />
        <ErrorNotice error={error || products.error} />
        <Chips
          value={mode}
          onChange={setMode}
          options={[
            { label: "Add existing stock", value: "stock" },
            { label: "Supplier purchase", value: "purchase" },
          ]}
        />
        {mode === "purchase" ? (
          <Card>
            <PartyPicker
              kind="suppliers"
              selected={supplier}
              onSelect={setSupplier}
            />
            <Field
              label="Supplier invoice number"
              value={invoice}
              onChangeText={setInvoice}
            />
            <Field
              label="Purchase date"
              value={date}
              onChangeText={setDate}
              placeholder="YYYY-MM-DD"
            />
            <Notice>
              Purchase prices entered below include GST. The server calculates
              tax, cost and supplier payable.
            </Notice>
          </Card>
        ) : (
          <Notice>
            Add stock you already own. A supplier purchase also records the
            supplier bill and payable.
          </Notice>
        )}
        {!product ? (
          <>
            <Field
              label="Find an existing model first"
              value={search}
              onChangeText={setSearch}
              placeholder="Model or accessory name"
            />
            {products.data?.items.map((p) => (
              <SecondaryButton
                key={p.id}
                label={
                  p.brand +
                  " " +
                  p.name +
                  " " +
                  p.ram +
                  " " +
                  p.storage +
                  " " +
                  p.color
                }
                onPress={() => choose(p)}
              />
            ))}
          </>
        ) : (
          <Card>
            <Text style={common.name}>
              {product.brand} {product.name}
            </Text>
            <SecondaryButton
              label="Choose another / new product"
              onPress={() => setProduct(null)}
            />
          </Card>
        )}
        {!product && (
          <Section title="New product">
            <Field
              label="Item / display name"
              value={name}
              onChangeText={setName}
            />
            <Field label="Brand" value={brand} onChangeText={setBrand} />
            {brands.data && (
              <Chips
                value={brand}
                onChange={setBrand}
                options={brands.data.map((x) => ({ label: x, value: x }))}
              />
            )}
            <Field
              label="Category"
              value={category}
              onChangeText={setCategory}
            />
            <Chips
              value={category}
              onChange={(v) => {
                setCategory(v);
                if (v.toLowerCase().includes("mobile")) {
                  setTrack("device");
                  setHsn("85171300");
                } else {
                  setTrack("quantity");
                  setHsn("");
                }
              }}
              options={(
                categories.data ?? [
                  { name: "Mobile" },
                  { name: "Electronics" },
                  { name: "Accessories" },
                ]
              ).map((x) => ({ label: x.name, value: x.name }))}
            />
            <Chips
              value={track}
              onChange={setTrack}
              options={[
                { label: "Unique IMEI / serial", value: "device" },
                { label: "Quantity only", value: "quantity" },
              ]}
            />
            <Field
              label="HSN code"
              value={hsn}
              onChangeText={setHsn}
              keyboardType="number-pad"
            />
            <Caption>GST rate</Caption>
            <Chips
              value={selectedTax}
              onChange={setTax}
              options={(taxes.data ?? [])
                .filter((x) => x.isActive)
                .map((x) => ({
                  label: String(x.name) + " · " + String(x.rate) + "%",
                  value: String(x.id),
                }))}
            />
          </Section>
        )}
        <View style={common.columns}>
          <View style={common.grow}>
            <Field
              label="Purchase cost / item"
              value={cost}
              onChangeText={setCost}
              keyboardType="decimal-pad"
            />
          </View>
          <View style={common.grow}>
            <Field
              label="Selling price / item"
              value={price}
              onChangeText={setPrice}
              keyboardType="decimal-pad"
            />
          </View>
        </View>
        {serialized ? (
          <Section title={"Individual devices · " + devices.length}>
            {devices.map((row, index) => (
              <Card key={row.id}>
                <View style={common.between}>
                  <Text style={common.name}>Device {index + 1}</Text>
                  {devices.length > 1 && (
                    <SecondaryButton
                      label="Remove"
                      danger
                      onPress={() =>
                        setDevices((rows) =>
                          rows.filter((x) => x.id !== row.id),
                        )
                      }
                    />
                  )}
                </View>
                <Field
                  label={mobile ? "IMEI 1 *" : "IMEI 1 (optional)"}
                  value={row.imei1}
                  onChangeText={(v) => update(row.id, "imei1", v)}
                  keyboardType="number-pad"
                  maxLength={15}
                />
                <Field
                  label="IMEI 2 (optional)"
                  value={row.imei2}
                  onChangeText={(v) => update(row.id, "imei2", v)}
                  keyboardType="number-pad"
                  maxLength={15}
                />
                <Field
                  label="Serial number"
                  value={row.serial}
                  onChangeText={(v) => update(row.id, "serial", v)}
                  autoCapitalize="characters"
                />
                <View style={common.columns}>
                  <View style={common.grow}>
                    <Field
                      label="RAM"
                      value={row.ram}
                      onChangeText={(v) => update(row.id, "ram", v)}
                      placeholder="e.g. 8GB"
                    />
                  </View>
                  <View style={common.grow}>
                    <Field
                      label="Storage / ROM"
                      value={row.storage}
                      onChangeText={(v) => update(row.id, "storage", v)}
                      placeholder="e.g. 128GB"
                    />
                  </View>
                </View>
                <Field
                  label="Colour"
                  value={row.color}
                  onChangeText={(v) => update(row.id, "color", v)}
                />
              </Card>
            ))}
            <SecondaryButton
              label="+ Add another device"
              onPress={() =>
                setDevices((rows) => [
                  ...rows,
                  {
                    id: Crypto.randomUUID(),
                    imei1: "",
                    imei2: "",
                    serial: "",
                    ram: "",
                    storage: "",
                    color: "",
                  },
                ])
              }
            />
          </Section>
        ) : (
          <Field
            label="Quantity physically received"
            value={qty}
            onChangeText={setQty}
            keyboardType="number-pad"
          />
        )}
        <Field label="Reason / note" value={reason} onChangeText={setReason} />
        <PrimaryButton
          label={
            mode === "purchase"
              ? "Post purchase & receive stock"
              : "Save inventory stock"
          }
          onPress={() => void save()}
          loading={busy}
          disabled={!name.trim() || !price || !cost}
        />
      </Screen>
    </Access>
  );
}
