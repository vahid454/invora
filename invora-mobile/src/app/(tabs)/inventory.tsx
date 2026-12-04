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
import { query, useData, useDebounced } from "@/lib/use-data";
import { money } from "@/lib/format";
import { Page, QuantityStock, StockUnit } from "@/lib/types";
import { palette } from "@/lib/theme";
export default function Inventory() {
  const router = useRouter();
  const { branchId, can } = useAuth();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [page, setPage] = useState(1);
  const [kind, setKind] = useState("devices");
  const [status, setStatus] = useState("InStock");
  const [brand, setBrand] = useState("");
  const result = useData<Page<StockUnit>>(
    branchId && kind === "devices"
      ? "/inventory?" +
          query({ branchId, search: term, status, brand, page, pageSize: 20 })
      : null,
  );
  const quantities = useData<Page<QuantityStock>>(
    branchId && kind === "quantity"
      ? "/inventory/balances?" +
          query({ branchId, search: term, status, brand, page, pageSize: 20 })
      : null,
  );
  const brands = useData<string[]>("/brands");
  return (
    <Access permission={can("inventory.view")}>
      <Screen>
        <Header
          title="Your stock."
          kicker="INVENTORY"
          back={false}
          detail="One record for every phone. Clear quantities for every accessory."
        />
        <View style={common.wrap}>
          <PrimaryButton
            label="+ Receive stock"
            onPress={() => router.push("/stock-receive")}
          />
          <SecondaryButton
            label="Scan label"
            onPress={() => router.push("/scan")}
          />
        </View>
        <Field
          label="Search stock"
          value={search}
          onChangeText={(v) => {
            setSearch(v);
            setPage(1);
          }}
          placeholder="Name, IMEI, serial or barcode"
        />
        <Chips
          value={kind}
          onChange={(v) => {
            setKind(v);
            setPage(1);
          }}
          options={[
            { label: "Phones / devices", value: "devices" },
            { label: "Accessories / quantities", value: "quantity" },
          ]}
        />
        <Chips
          value={status}
          onChange={(v) => {
            setStatus(v);
            setPage(1);
          }}
          options={[
            { label: "In stock", value: "InStock" },
            { label: "All statuses", value: "" },
            ...(kind === "devices"
              ? [
                  { label: "Sold", value: "Sold" },
                  { label: "In transit", value: "InTransit" },
                  { label: "Damaged", value: "Damaged" },
                ]
              : []),
          ]}
        />
        {!!brands.data?.length && (
          <Chips
            value={brand}
            onChange={(v) => {
              setBrand(v);
              setPage(1);
            }}
            options={[
              { label: "All brands", value: "" },
              ...brands.data.map((x) => ({ label: x, value: x })),
            ]}
          />
        )}
        <ErrorNotice error={result.error || quantities.error} />
        {result.loading || quantities.loading ? (
          <Busy />
        ) : kind === "devices" ? (
          result.data?.items.length ? (
            <Card>
              {result.data.items.map((unit) => (
                <Pressable
                  key={unit.id}
                  style={common.item}
                  onPress={() =>
                    router.push({
                      pathname: "/inventory/[id]",
                      params: { id: unit.id },
                    })
                  }
                >
                  <View style={common.between}>
                    <Text style={[common.name, common.grow]}>
                      {unit.description}
                    </Text>
                    <Text
                      style={{
                        color:
                          unit.status === "InStock"
                            ? "#176B46"
                            : palette.danger,
                        fontWeight: "700",
                      }}
                    >
                      {unit.status}
                    </Text>
                  </View>
                  <Caption>{unit.identifiers.join(" · ")}</Caption>
                  <Text style={common.number}>{money(unit.sellingPrice)}</Text>
                </Pressable>
              ))}
            </Card>
          ) : (
            <Empty
              title="No matching devices"
              detail="Change the filters or receive stock."
            />
          )
        ) : quantities.data?.items.length ? (
          <Card>
            {quantities.data.items.map((item) => (
              <View key={item.productVariantId} style={common.item}>
                <View style={common.between}>
                  <View style={common.grow}>
                    <Text style={common.name}>{item.name}</Text>
                    <Caption>
                      {item.brand} · {item.category}
                    </Caption>
                  </View>
                  <Text style={common.number}>{item.quantity} pcs</Text>
                </View>
                <Caption>Selling · {money(item.sellingPrice)}</Caption>
                <SecondaryButton
                  label="Product details"
                  onPress={() =>
                    router.push({
                      pathname: "/product-edit",
                      params: { id: item.productVariantId },
                    })
                  }
                />
              </View>
            ))}
          </Card>
        ) : (
          <Empty
            title="No quantity stock"
            detail="Add an accessory or electronics item with quantity tracking."
          />
        )}
        <Pager
          page={page}
          size={20}
          total={
            (kind === "devices" ? result.data : quantities.data)?.totalItems ??
            0
          }
          onChange={setPage}
        />
      </Screen>
    </Access>
  );
}
