import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Header,
  Notice,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { dateLabel, errorText, money } from "@/lib/format";
import { useData } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { Row } from "@/lib/types";
type Sale = Row & {
  id: string;
  status: string;
  customerId: string;
  items: Row[];
  returns: Row[];
  total: string;
  paid: string;
  outstanding: string;
  number: string;
  financeProvider: string;
};
export default function SaleDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { can, request } = useAuth();
  const files = useFiles();
  const result = useData<Sale>("/sales/" + id);
  const sale = result.data;
  const invoice = useData<Row>(
    sale && sale.status !== "Draft" ? "/invoices/" + id : null,
  );
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const document = async (print = false, credit?: string) => {
    try {
      await files(
        credit
          ? "/credit-notes/" + credit + "/pdf"
          : "/invoices/" + id + "/pdf",
        credit ? "invora-credit-note.pdf" : "invora-invoice.pdf",
        print,
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  const complete = async () => {
    setBusy(true);
    try {
      await request("/sales/" + id + "/complete", {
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
        title={sale?.number || "Sales invoice"}
        kicker={sale?.status || "BILLING"}
      />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        sale && (
          <>
            <Card>
              <Text style={common.name}>
                {String(invoice.data?.customerName || "Customer")}
              </Text>
              <Caption>{String(invoice.data?.customerPhone || "")}</Caption>
              <Caption>
                {dateLabel(sale.businessDate)} · {sale.status}
              </Caption>
              <Text style={common.amount}>{money(sale.total)}</Text>
              <Caption>
                Actually received · {money(sale.paid)} · Customer due ·{" "}
                {money(sale.outstanding)}
              </Caption>
              {!!sale.financeProvider && (
                <Notice>
                  Finance tagged to {sale.financeProvider}. Provider payout is
                  separate from customer dues.
                </Notice>
              )}
            </Card>
            {sale.status === "Draft" ? (
              <PrimaryButton
                label="Retry posting saved draft"
                loading={busy}
                onPress={() => void complete()}
              />
            ) : (
              <View style={common.wrap}>
                <SecondaryButton
                  label="Share invoice PDF"
                  onPress={() => void document()}
                />
                <SecondaryButton
                  label="Print invoice"
                  onPress={() => void document(true)}
                />
              </View>
            )}
            <Section title="Items">
              <Card>
                {sale.items.map((item) => (
                  <View key={String(item.id)} style={common.item}>
                    <Text style={common.name}>{String(item.description)}</Text>
                    <Caption>
                      {String(item.quantity)} × {money(item.unitPrice)} ·
                      Discount {money(item.discount)}
                    </Caption>
                    <Text style={common.number}>{money(item.total)}</Text>
                    <Caption>
                      Returned · {String(item.returnedQuantity)}
                    </Caption>
                  </View>
                ))}
              </Card>
            </Section>
            <View style={common.wrap}>
              <SecondaryButton
                label="Customer ledger"
                onPress={() =>
                  router.push({
                    pathname: "/customer/[id]",
                    params: { id: sale.customerId },
                  })
                }
              />
              {can("payments.create") && (
                <SecondaryButton
                  label="Receive payment"
                  onPress={() =>
                    router.push({
                      pathname: "/payments",
                      params: { customerId: sale.customerId, invoiceId: id },
                    })
                  }
                />
              )}
            </View>
            {can("sales.return") &&
              ["Completed", "PartiallyReturned"].includes(sale.status) && (
                <PrimaryButton
                  label="Return item / settle refund"
                  onPress={() =>
                    router.push({ pathname: "/sale-return", params: { id } })
                  }
                />
              )}
            <Section title="Credit notes">
              <Card>
                {sale.returns.length ? (
                  sale.returns.map((item) => (
                    <View key={String(item.id)} style={common.item}>
                      <Text style={common.name}>
                        {String(item.number)} · {money(item.credit)}
                      </Text>
                      <Caption>
                        {dateLabel(item.businessDate)} · {String(item.reason)}
                      </Caption>
                      <SecondaryButton
                        label="Share credit note"
                        onPress={() => void document(false, String(item.id))}
                      />
                    </View>
                  ))
                ) : (
                  <Caption>No returned items on this invoice.</Caption>
                )}
              </Card>
            </Section>
          </>
        )
      )}
    </Screen>
  );
}
