import { useRouter } from "expo-router";
import { useState } from "react";
import { Pressable, Text, View } from "react-native";
import {
  Access,
  Busy,
  Caption,
  Card,
  Chips,
  Empty,
  ErrorNotice,
  Field,
  Header,
  Pager,
  PrimaryButton,
  Screen,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { dateLabel, money } from "@/lib/format";
import { query, useData, useDebounced } from "@/lib/use-data";
import { DocumentView, Page } from "@/lib/types";
export default function Sales() {
  const router = useRouter();
  const { branchId, can } = useAuth();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [finance, setFinance] = useState("");
  const [page, setPage] = useState(1);
  const result = useData<Page<DocumentView>>(
    branchId
      ? "/sales?" +
          query({
            branchId,
            search: term,
            from,
            to,
            finance,
            page,
            pageSize: 20,
          })
      : null,
  );
  return (
    <Access permission={can("sales.view")}>
      <Screen>
        <Header title="Sales & invoices." kicker="BILLING" />
        <PrimaryButton
          label="+ New sale"
          onPress={() => router.push("/sell")}
        />
        <Field
          label="Invoice, customer or phone"
          value={search}
          onChangeText={(v) => {
            setSearch(v);
            setPage(1);
          }}
        />
        <View style={common.columns}>
          <View style={common.grow}>
            <Field
              label="From date"
              value={from}
              onChangeText={(v) => {
                setFrom(v);
                setPage(1);
              }}
              placeholder="YYYY-MM-DD"
            />
          </View>
          <View style={common.grow}>
            <Field
              label="To date"
              value={to}
              onChangeText={(v) => {
                setTo(v);
                setPage(1);
              }}
              placeholder="YYYY-MM-DD"
            />
          </View>
        </View>
        <Chips
          value={finance}
          onChange={(v) => {
            setFinance(v);
            setPage(1);
          }}
          options={[
            { label: "All providers", value: "" },
            ...["BAJAJ", "HDBS", "TVS", "DMI", "HomeCredit", "Chola"].map(
              (x) => ({ label: x, value: x }),
            ),
          ]}
        />
        <ErrorNotice error={result.error} retry={() => void result.reload()} />
        {result.loading ? (
          <Busy />
        ) : result.data?.items.length ? (
          <Card>
            {result.data.items.map((sale) => (
              <Pressable
                key={sale.id}
                style={common.item}
                onPress={() =>
                  router.push({
                    pathname: "/sale/[id]",
                    params: { id: sale.id },
                  })
                }
              >
                <View style={common.between}>
                  <Text style={[common.name, common.grow]}>
                    {sale.number || "Draft invoice"}
                  </Text>
                  <Text style={common.number}>{money(sale.total)}</Text>
                </View>
                <Caption>
                  {sale.partyName} · {dateLabel(sale.businessDate)}
                </Caption>
                <Caption>
                  {sale.status}
                  {sale.financeProvider ? " · " + sale.financeProvider : ""}
                </Caption>
              </Pressable>
            ))}
          </Card>
        ) : (
          <Empty
            title="No matching invoices"
            detail="Try another name, date or finance provider."
          />
        )}
        <Pager
          page={page}
          size={20}
          total={result.data?.totalItems ?? 0}
          onChange={setPage}
        />
      </Screen>
    </Access>
  );
}
