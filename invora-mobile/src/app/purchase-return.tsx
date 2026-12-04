import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert, Text } from "react-native";
import {
  Busy,
  Card,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
  SecondaryButton,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useData } from "@/lib/use-data";
import { errorText, today } from "@/lib/format";
import { Row } from "@/lib/types";
export default function SupplierReturn() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { request } = useAuth();
  const result = useData<{
    items: (Row & {
      id: string;
      availableUnits: { id: string; identifiers: string[] }[];
    })[];
  }>("/purchases/" + id);
  const [selected, setSelected] = useState<Record<string, boolean>>({});
  const [quantities, setQuantities] = useState<Record<string, string>>({});
  const [reference, setReference] = useState("");
  const [reason, setReason] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      const items = (result.data?.items ?? []).flatMap<{
        purchaseItemId: string;
        quantity: number;
        stockUnitId: string | null;
      }>((item) =>
        item.serialized
          ? item.availableUnits
              .filter((unit) => selected[unit.id])
              .map((unit) => ({
                purchaseItemId: item.id,
                quantity: 1,
                stockUnitId: unit.id,
              }))
          : Number(quantities[item.id]) > 0
            ? [
                {
                  purchaseItemId: item.id,
                  quantity: Number(quantities[item.id]),
                  stockUnitId: null,
                },
              ]
            : [],
      );
      await request("/purchases/" + id + "/returns", {
        method: "POST",
        idempotent: true,
        body: {
          reason,
          supplierCreditReference: reference,
          businessDate: today(),
          items,
        },
      });
      Alert.alert(
        "Supplier return posted",
        "Stock and supplier credit are recorded.",
        [{ text: "Done", onPress: () => router.back() }],
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Return to supplier." />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        result.data?.items.map((item) => (
          <Card key={item.id}>
            <Text style={common.name}>{String(item.description)}</Text>
            {item.serialized ? (
              item.availableUnits.map((unit) => (
                <SecondaryButton
                  key={unit.id}
                  label={
                    (selected[unit.id] ? "Selected · " : "Select · ") +
                    unit.identifiers.join(" / ")
                  }
                  onPress={() =>
                    setSelected((s) => ({ ...s, [unit.id]: !s[unit.id] }))
                  }
                />
              ))
            ) : (
              <Field
                label="Return quantity"
                value={quantities[item.id] || ""}
                onChangeText={(v) =>
                  setQuantities((q) => ({ ...q, [item.id]: v }))
                }
                keyboardType="number-pad"
              />
            )}
          </Card>
        ))
      )}
      <Field
        label="Supplier credit reference *"
        value={reference}
        onChangeText={setReference}
      />
      <Field label="Reason *" value={reason} onChangeText={setReason} />
      <Notice>
        The server checks each item still belongs to this purchase and is
        available. Any supplier money actually received is recorded separately
        in Payments.
      </Notice>
      <PrimaryButton
        label="Post supplier return"
        loading={busy}
        disabled={!reference.trim() || !reason.trim()}
        onPress={() => void save()}
      />
    </Screen>
  );
}
