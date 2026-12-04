import { useState } from "react";
import { Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Field,
  Header,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { errorText, money, today } from "@/lib/format";
import { query, useData } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { Row } from "@/lib/types";
export default function Reports() {
  const { branchId, can } = useAuth();
  const files = useFiles();
  const [from, setFrom] = useState(today());
  const [to, setTo] = useState(today());
  const [error, setError] = useState("");
  const summary = useData<Row>(
    branchId ? "/dashboard/summary?" + query({ branchId, from, to }) : null,
  );
  const ops = useData<{ topProducts: Row[]; aging: Row[] }>(
    branchId ? "/reports/operations?" + query({ branchId, from, to }) : null,
  );
  const gst = useData<{ sales: Row[]; creditNotes: Row[] }>(
    branchId ? "/reports/gst?" + query({ branchId, from, to }) : null,
  );
  const download = async (kind: string) => {
    try {
      await files(
        "/exports/" + kind + "?" + query({ branchId, from, to }),
        "invora-" + kind + ".csv",
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Screen>
      <Header title="Shop reports." kicker="KNOW YOUR NUMBERS" />
      <View style={common.columns}>
        <View style={common.grow}>
          <Field
            label="From"
            value={from}
            onChangeText={setFrom}
            placeholder="YYYY-MM-DD"
          />
        </View>
        <View style={common.grow}>
          <Field
            label="To"
            value={to}
            onChangeText={setTo}
            placeholder="YYYY-MM-DD"
          />
        </View>
      </View>
      <ErrorNotice error={error || summary.error || ops.error || gst.error} />
      {summary.loading ? (
        <Busy />
      ) : (
        <Card>
          {[
            ["Net sales", "netSales"],
            ["Actually received", "paymentsReceived"],
            ["Paid out", "paymentsPaid"],
            ["Expenses", "expenses"],
            ["Cash flow", "cashFlow"],
            ["Customer dues", "customerOutstanding"],
            ["Customer credit", "customerCredit"],
            ["Supplier payable", "supplierPayable"],
            ["Supplier owes shop", "supplierReceivable"],
            ["Finance tagged", "financeAssigned"],
            ["Available stock incl. purchase tax", "stockPurchaseValue"],
            ...(can("profit.view") ? [["Gross profit", "grossProfit"]] : []),
          ].map(([label, key]) => (
            <View key={key} style={common.between}>
              <Caption style={common.grow}>{label}</Caption>
              <Text style={common.number}>{money(summary.data?.[key])}</Text>
            </View>
          ))}
        </Card>
      )}
      <Section title="Top selling items">
        <Card>
          {ops.data?.topProducts.length ? (
            ops.data.topProducts.map((item) => (
              <View key={String(item.productVariantId)} style={common.item}>
                <Text style={common.name}>{String(item.description)}</Text>
                <Caption>
                  {String(item.quantity)} sold · {money(item.netSales)}
                </Caption>
              </View>
            ))
          ) : (
            <Caption>No sales in this period.</Caption>
          )}
        </Card>
      </Section>
      <Section title="Stock age">
        <Card>
          {ops.data?.aging.map((item) => (
            <View key={String(item.label)} style={common.between}>
              <Caption>{String(item.label)}</Caption>
              <Text style={common.number}>{String(item.devices)}</Text>
            </View>
          ))}
        </Card>
      </Section>
      <Section title="GST summary">
        <Card>
          {gst.data?.sales.length ? (
            gst.data.sales.map((item, index) => (
              <View key={index} style={common.item}>
                <Text style={common.name}>
                  HSN {String(item.hsn)} · {String(item.rate)}%
                </Text>
                <Caption>
                  Taxable {money(item.taxable)} · CGST {money(item.cgst)} · SGST{" "}
                  {money(item.sgst)} · IGST {money(item.igst)}
                </Caption>
              </View>
            ))
          ) : (
            <Caption>No taxable sales in this period.</Caption>
          )}
          <Caption>
            Credit notes are reported separately. This is an internal summary,
            not a government filing.
          </Caption>
        </Card>
      </Section>
      {can("reports.export") && (
        <Section title="Exports">
          <View style={common.wrap}>
            {["sales", "purchases", "payments", "expenses", "inventory"].map(
              (kind) => (
                <SecondaryButton
                  key={kind}
                  label={kind + " CSV"}
                  onPress={() => void download(kind)}
                />
              ),
            )}
          </View>
        </Section>
      )}
    </Screen>
  );
}
