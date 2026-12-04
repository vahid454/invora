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
  SecondaryButton,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { dateLabel, errorText, money } from "@/lib/format";
import { query, useData, useDebounced } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { LedgerAccount, Page, Row } from "@/lib/types";
import { palette } from "@/lib/theme";
export default function LenDen() {
  const router = useRouter();
  const { branchId, can } = useAuth();
  const files = useFiles();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [page, setPage] = useState(1);
  const [size, setSize] = useState("20");
  const [filter, setFilter] = useState("");
  const [sort, setSort] = useState("originalDate");
  const [from, setFrom] = useState("");
  const [to, setTo] = useState("");
  const [error, setError] = useState("");
  const [showFilters, setShowFilters] = useState(false);
  const filters = {
    branchId,
    search: term,
    filter,
    sortBy: sort,
    sortDirection: sort === "amount" ? "desc" : "asc",
    originalFrom: from,
    originalTo: to,
  };
  const result = useData<Page<LedgerAccount>>(
    branchId && can("customers.credit.view")
      ? "/lenden/accounts?" + query({ ...filters, page, pageSize: size })
      : null,
  );
  const summary = useData<Row>(
    branchId && can("customers.credit.view")
      ? "/lenden/summary?" + query(filters)
      : null,
  );
  const exportFile = async (pdf: boolean) => {
    try {
      await files(
        "/lenden/accounts/" +
          (pdf ? "call-sheet/pdf" : "export") +
          "?" +
          query(filters),
        "invora-collections." + (pdf ? "pdf" : "csv"),
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Access permission={can("customers.credit.view")}>
      <Screen>
        <Header
          title="LenDen."
          kicker="ONE CUSTOMER LEDGER"
          back={false}
          detail="Give adds. Receive reduces. One customer balance."
        />
        <Card style={{ backgroundColor: palette.pineSoft }}>
          <View style={common.between}>
            <View>
              <Caption>Lena hai</Caption>
              <Text style={common.amount}>{money(summary.data?.lenaHai)}</Text>
            </View>
            <View>
              <Caption>Dena hai</Caption>
              <Text style={common.number}>{money(summary.data?.denaHai)}</Text>
            </View>
          </View>
          <Caption>
            {String(summary.data?.accounts ?? "—")} accounts match these filters
          </Caption>
        </Card>
        <PrimaryButton
          label="+ Give / receive money"
          onPress={() => router.push("/lenden-entry")}
        />
        <Field
          label="Find customer or phone"
          value={search}
          onChangeText={(v) => {
            setSearch(v);
            setPage(1);
          }}
          placeholder="Name or either mobile number"
        />
        <Chips
          value={filter}
          onChange={(v) => {
            setFilter(v);
            setPage(1);
          }}
          options={[
            { label: "All balances", value: "" },
            { label: "Lena hai", value: "owed" },
            { label: "Dena hai", value: "credit" },
            { label: "Promise missed", value: "missed" },
          ]}
        />
        <View style={common.wrap}>
          <SecondaryButton
            label={
              showFilters ? "Close filters" : "Filters · " + size + "/page"
            }
            onPress={() => setShowFilters(!showFilters)}
          />
          {can("reports.export") && (
            <SecondaryButton
              label="A4 collection PDF"
              onPress={() => void exportFile(true)}
            />
          )}
        </View>
        {showFilters && (
          <View style={{ gap: 16 }}>
            <View style={common.columns}>
              <View style={common.grow}>
                <Field
                  label="Original date from"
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
                  label="To"
                  value={to}
                  onChangeText={(v) => {
                    setTo(v);
                    setPage(1);
                  }}
                  placeholder="YYYY-MM-DD"
                />
              </View>
            </View>
            <Caption>Sort by</Caption>
            <Chips
              value={sort}
              onChange={(v) => {
                setSort(v);
                setPage(1);
              }}
              options={[
                { label: "Original date", value: "originalDate" },
                { label: "Name", value: "name" },
                { label: "Amount", value: "amount" },
              ]}
            />
            <Caption>Rows per page</Caption>
            <Chips
              value={size}
              onChange={(v) => {
                setSize(v);
                setPage(1);
              }}
              options={["20", "50", "100"].map((x) => ({ label: x, value: x }))}
            />
          </View>
        )}
        <ErrorNotice
          error={error || result.error || summary.error}
          retry={() => void result.reload()}
        />
        {showFilters && can("reports.export") && (
          <View style={common.wrap}>
            <SecondaryButton
              label="Export CSV"
              onPress={() => void exportFile(false)}
            />
          </View>
        )}
        {result.loading ? (
          <Busy />
        ) : result.data?.items.length ? (
          <Card>
            {result.data.items.map((account) => (
              <Pressable
                accessibilityRole="button"
                key={account.id}
                style={common.item}
                onPress={() =>
                  router.push({
                    pathname: "/customer/[id]",
                    params: { id: account.id },
                  })
                }
              >
                <Caption>
                  Original ·{" "}
                  {dateLabel(account.originalDate || account.firstOriginalDate)}
                </Caption>
                <View style={common.between}>
                  <View style={common.grow}>
                    <Text style={common.name}>{account.name}</Text>
                    <Caption>
                      {account.phone}
                      {account.alternatePhone
                        ? " / " + account.alternatePhone
                        : ""}
                    </Caption>
                  </View>
                  <View>
                    <Text
                      style={[
                        common.number,
                        {
                          color:
                            Number(account.netBalance) >= 0
                              ? "#176B46"
                              : palette.danger,
                        },
                      ]}
                    >
                      {money(Math.abs(Number(account.netBalance)))}
                    </Text>
                    <Caption>
                      {Number(account.netBalance) >= 0
                        ? "Lena hai"
                        : "Dena hai"}
                    </Caption>
                  </View>
                </View>
                {account.safetyStatus !== "Clear" && (
                  <Caption>Internally flagged · contact disabled</Caption>
                )}
              </Pressable>
            ))}
          </Card>
        ) : (
          <Empty
            title="No open customer balances"
            detail="Only customers with a balance appear here."
          />
        )}
        <Pager
          page={page}
          size={Number(size)}
          total={result.data?.totalItems ?? 0}
          onChange={setPage}
        />
      </Screen>
    </Access>
  );
}
