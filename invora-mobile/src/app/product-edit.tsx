import { useLocalSearchParams } from "expo-router";
import { useEffect, useState } from "react";
import { Alert } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useData } from "@/lib/use-data";
import { errorText } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { Product } from "@/lib/types";
export default function ProductEdit() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const { request, can } = useAuth();
  const result = useData<Product>("/products/" + id);
  const [form, setForm] = useState<Product | null>(null);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (result.data) queueMicrotask(() => setForm(result.data));
  }, [result.data]);
  const save = async () => {
    if (!form) return;
    setBusy(true);
    try {
      await request("/products/" + id, {
        method: "PUT",
        idempotent: true,
        body: {
          ...form,
          sellingPrice: parseMoney(form.sellingPrice),
          mrp: parseMoney(form.mrp),
          barcode: form.barcode || null,
        },
      });
      await result.reload();
      Alert.alert(
        "Product updated",
        "Future transactions use the updated details. Posted invoices retain their original details.",
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Product details." kicker="CATALOG" />
      <ErrorNotice error={error || result.error} />
      {!form ? (
        <Busy />
      ) : (
        <Card>
          {(
            [
              "name",
              "brand",
              "category",
              "hsn",
              "sellingPrice",
              "mrp",
              "barcode",
            ] as const
          ).map((key) => (
            <Field
              key={key}
              label={
                {
                  name: "Display name",
                  brand: "Brand",
                  category: "Category",
                  hsn: "HSN",
                  sellingPrice: "Selling price",
                  mrp: "MRP",
                  barcode: "Barcode (optional)",
                }[key]
              }
              value={form[key] || ""}
              onChangeText={(value) => setForm({ ...form, [key]: value })}
              keyboardType={
                ["sellingPrice", "mrp"].includes(key)
                  ? "decimal-pad"
                  : "default"
              }
            />
          ))}
          <Caption>
            SKU · {form.sku} ·{" "}
            {form.serialized ? "Individually tracked" : "Quantity tracked"}
          </Caption>
          <Notice>
            Correct a received phone’s colour or memory from its individual
            inventory page. Stock type and SKU are protected after creation.
          </Notice>
          {can("inventory.create") && (
            <PrimaryButton
              label="Save product details"
              loading={busy}
              onPress={() => void save()}
            />
          )}
        </Card>
      )}
    </Screen>
  );
}
