import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { errorText, money, dateLabel } from "@/lib/format";
import { useData } from "@/lib/use-data";
import { Row } from "@/lib/types";
export default function Purchase() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { request } = useAuth();
  const result = useData<{
    purchase: Row;
    items: Row[];
    paid: string;
    outstanding: string;
  }>("/purchases/" + id);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const purchase = result.data?.purchase;
  const complete = async () => {
    setBusy(true);
    try {
      await request("/purchases/" + id + "/complete", {
        method: "POST",
        idempotent: true,
        body: {},
      });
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
        title={String(purchase?.number || "Purchase")}
        kicker="SUPPLIER BILL"
      />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        purchase && (
          <>
            <Card>
              <Text style={common.name}>
                Supplier invoice · {String(purchase.supplierInvoice)}
              </Text>
              <Caption>
                {dateLabel(purchase.businessDate)} · {String(purchase.status)}
              </Caption>
              <Text style={common.amount}>{money(purchase.total)}</Text>
              <Caption>
                Paid · {money(result.data?.paid)} · Due ·{" "}
                {money(result.data?.outstanding)}
              </Caption>
            </Card>
            {purchase.status === "Draft" && (
              <PrimaryButton
                label="Complete saved purchase"
                loading={busy}
                onPress={() => void complete()}
              />
            )}
            <Section title="Received items">
              <Card>
                {result.data?.items.map((item) => (
                  <View key={String(item.id)} style={common.item}>
                    <Text style={common.name}>{String(item.description)}</Text>
                    <Caption>
                      {String(item.quantity)} pcs · {money(item.total)}
                    </Caption>
                    <Caption>
                      Returned · {String(item.returnedQuantity)}
                    </Caption>
                  </View>
                ))}
              </Card>
            </Section>
            <SecondaryButton
              label="Pay supplier"
              onPress={() =>
                router.push({
                  pathname: "/payments",
                  params: {
                    kind: "suppliers",
                    partyId: String(purchase.supplierId),
                    invoiceId: id,
                  },
                })
              }
            />
            <SecondaryButton
              label="Return stock to supplier"
              onPress={() =>
                router.push({ pathname: "/purchase-return", params: { id } })
              }
            />
          </>
        )
      )}
    </Screen>
  );
}
