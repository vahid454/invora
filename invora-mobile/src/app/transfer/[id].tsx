import { useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { Alert, Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Field,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useData } from "@/lib/use-data";
import { errorText } from "@/lib/format";
import { Row } from "@/lib/types";
export default function Transfer() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const { request, branchId, branches } = useAuth();
  const result = useData<Row & { items: Row[] }>("/stock-transfers/" + id);
  const [quantities, setQuantities] = useState<Record<string, string>>({});
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const data = result.data;
  const mutate = async (cancel = false) => {
    setBusy(true);
    try {
      await request(
        "/stock-transfers/" + id + (cancel ? "/cancel" : "/receive"),
        {
          method: "POST",
          idempotent: true,
          body: cancel
            ? { reason: "Transfer cancelled from mobile" }
            : {
                items: (data?.items ?? [])
                  .filter((x) => Number(quantities[String(x.id)]) > 0)
                  .map((x) => ({
                    itemId: x.id,
                    quantity: Number(quantities[String(x.id)]),
                  })),
              },
        },
      );
      await result.reload();
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header
        title={String(data?.number || "Transfer")}
        kicker="VERIFY PHYSICAL RECEIPT"
      />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        data && (
          <>
            <Caption>
              {branches.find((x) => x.id === data.fromBranchId)?.name} →{" "}
              {branches.find((x) => x.id === data.toBranchId)?.name} ·{" "}
              {String(data.status)}
            </Caption>
            {data.items.map((item) => (
              <Card key={String(item.id)}>
                <Text style={common.name}>{String(item.description)}</Text>
                <Caption>
                  Dispatched {String(item.quantity)} · Received{" "}
                  {String(item.receivedQuantity)}
                </Caption>
                <Caption>
                  {Array.isArray(item.identifiers)
                    ? item.identifiers.join(" / ")
                    : ""}
                </Caption>
                {branchId === data.toBranchId && (
                  <Field
                    label="Quantity received now"
                    value={quantities[String(item.id)] || ""}
                    onChangeText={(v) =>
                      setQuantities((q) => ({ ...q, [String(item.id)]: v }))
                    }
                    keyboardType="number-pad"
                    placeholder="0"
                  />
                )}
              </Card>
            ))}
            {["InTransit", "PartiallyReceived"].includes(
              String(data.status),
            ) && (
              <View style={{ gap: 10 }}>
                {branchId === data.toBranchId && (
                  <PrimaryButton
                    label="Confirm physical receipt"
                    loading={busy}
                    onPress={() => void mutate()}
                  />
                )}
                <SecondaryButton
                  label="Cancel unreceived stock"
                  danger
                  onPress={() =>
                    Alert.alert(
                      "Cancel remaining transfer?",
                      "Unreceived quantities will return to the source branch.",
                      [
                        { text: "Keep transfer", style: "cancel" },
                        {
                          text: "Cancel remaining",
                          onPress: () => void mutate(true),
                        },
                      ],
                    )
                  }
                />
              </View>
            )}
          </>
        )
      )}
    </Screen>
  );
}
