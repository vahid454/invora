import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert, Text } from "react-native";
import {
  Busy,
  Caption,
  Card,
  Chips,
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
import { errorText, money, today } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { Row } from "@/lib/types";
export default function ReturnSale() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { request } = useAuth();
  const result = useData<Row & { items: Row[] }>("/sales/" + id);
  const [quantities, setQuantities] = useState<Record<string, string>>({});
  const [disposition, setDisposition] = useState("Restock");
  const [reason, setReason] = useState("");
  const [settle, setSettle] = useState("credit");
  const [amount, setAmount] = useState("");
  const [method, setMethod] = useState("1");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const save = async () => {
    setBusy(true);
    setError("");
    try {
      const items = Object.entries(quantities)
        .filter(([, qty]) => Number(qty) > 0)
        .map(([saleItemId, qty]) => ({
          saleItemId,
          quantity: Number(qty),
          disposition,
        }));
      if (!items.length)
        throw new Error("Choose the item quantity being returned.");
      await request("/sales/" + id + "/returns", {
        method: "POST",
        idempotent: true,
        body: {
          reason,
          businessDate: today(),
          items,
          cancel: false,
          refund:
            settle === "refund"
              ? {
                  amount: parseMoney(amount, "Refund", true),
                  method: Number(method),
                  reference: "",
                  note: reason,
                }
              : null,
        },
      });
      Alert.alert(
        "Return settled",
        settle === "refund"
          ? "Credit note, stock and refund were posted together."
          : "Credit note posted. Customer credit remains on the ledger.",
        [
          {
            text: "View invoice",
            onPress: () =>
              router.replace({ pathname: "/sale/[id]", params: { id } }),
          },
        ],
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Return & refund." kicker="CREDIT NOTE" />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        result.data?.items
          .filter((x) => Number(x.quantity) > Number(x.returnedQuantity))
          .map((item) => (
            <Card key={String(item.id)}>
              <Text style={common.name}>{String(item.description)}</Text>
              <Caption>
                Remaining returnable ·{" "}
                {Number(item.quantity) - Number(item.returnedQuantity)} ·
                Original total {money(item.total)}
              </Caption>
              <Field
                label="Quantity returning (zero to skip)"
                value={quantities[String(item.id)] || ""}
                onChangeText={(v) =>
                  setQuantities((q) => ({ ...q, [String(item.id)]: v }))
                }
                keyboardType="number-pad"
                placeholder="0"
              />
            </Card>
          ))
      )}
      <Caption>Returned stock condition</Caption>
      <Chips
        value={disposition}
        onChange={setDisposition}
        options={[
          { label: "Ready to resell", value: "Restock" },
          { label: "Damaged", value: "Damaged" },
          { label: "Repair needed", value: "Repair" },
        ]}
      />
      <Field
        label="Return reason *"
        value={reason}
        onChangeText={setReason}
        multiline
      />
      <Chips
        value={settle}
        onChange={setSettle}
        options={[
          { label: "Keep customer credit", value: "credit" },
          { label: "Refund now", value: "refund" },
        ]}
      />
      {settle === "refund" && (
        <>
          <Field
            label="Actual refund paid to customer"
            value={amount}
            onChangeText={setAmount}
            keyboardType="decimal-pad"
          />
          <Chips
            value={method}
            onChange={setMethod}
            options={[
              { label: "Cash", value: "1" },
              { label: "UPI", value: "2" },
              { label: "Card", value: "3" },
              { label: "Bank", value: "4" },
            ]}
          />
        </>
      )}
      <Notice>
        The credit note reverses the original discounted price and GST. A refund
        is money paid out. The server checks that it does not exceed available
        customer credit; financed amounts remain separate.
      </Notice>
      <PrimaryButton
        label={
          settle === "refund"
            ? "Post return & refund together"
            : "Post return to customer credit"
        }
        loading={busy}
        disabled={!reason.trim()}
        onPress={() =>
          Alert.alert(
            "Post this return?",
            "Stock, credit note and the selected refund will be recorded together.",
            [
              { text: "Cancel", style: "cancel" },
              { text: "Post return", onPress: () => void save() },
            ],
          )
        }
      />
      <SecondaryButton label="Cancel" onPress={() => router.back()} />
    </Screen>
  );
}
