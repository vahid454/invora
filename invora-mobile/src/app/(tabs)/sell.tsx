import { useRouter } from "expo-router";
import { useState } from "react";
import { Pressable, Text, View } from "react-native";
import {
  Access,
  Busy,
  Caption,
  Card,
  Empty,
  ErrorNotice,
  Field,
  Header,
  PrimaryButton,
  SecondaryButton,
  Section,
  Screen as ScreenBody,
  common,
} from "@/components/ui";
import { PartyPicker } from "@/components/party-picker";
import { useAuth } from "@/lib/auth";
import { useData, useDebounced, query } from "@/lib/use-data";
import { useSaleDraft } from "@/lib/sale-draft";
import { money } from "@/lib/format";
import { Page, QuantityStock, StockUnit } from "@/lib/types";
export default function Sell() {
  const router = useRouter();
  const { branchId, can } = useAuth();
  const draft = useSaleDraft();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const units = useData<Page<StockUnit>>(
    branchId && term.length >= 2
      ? "/inventory?" +
          query({ branchId, availableOnly: true, search: term, pageSize: 12 })
      : null,
  );
  const quantities = useData<Page<QuantityStock>>(
    branchId && term.length >= 2
      ? "/inventory/balances?" +
          query({ branchId, search: term, pageSize: 12, status: "InStock" })
      : null,
  );
  return (
    <Access permission={can("sales.create")}>
      <ScreenBody>
        <Header
          title="Make a sale."
          kicker="COUNTER"
          detail="Find the item, choose a customer, then collect payment."
          back={false}
        />
        <PrimaryButton
          label="Scan item QR / barcode"
          onPress={() =>
            router.push({ pathname: "/scan", params: { intent: "sale" } })
          }
        />
        <Section
          title="Find an item"
          action={
            <SecondaryButton
              label="+ Add stock"
              onPress={() => router.push("/stock-receive")}
            />
          }
        >
          <Field
            label="Model, IMEI, serial or item name"
            value={search}
            onChangeText={setSearch}
            autoCorrect={false}
            placeholder="Search available stock"
          />
          <ErrorNotice error={units.error || quantities.error} />
          {units.loading && <Busy />}
          {units.data?.items.map((unit) => (
            <Pressable
              key={unit.id}
              style={common.item}
              onPress={() =>
                draft.add({
                  key: unit.id,
                  stockUnitId: unit.id,
                  productVariantId: unit.productVariantId,
                  description: unit.description,
                  sellingPrice: Number(unit.sellingPrice),
                  quantity: 1,
                  available: 1,
                  identifiers: unit.identifiers,
                })
              }
            >
              <View style={common.between}>
                <View style={common.grow}>
                  <Text style={common.name}>{unit.description}</Text>
                  <Caption>{unit.identifiers.join(" · ")}</Caption>
                </View>
                <Text style={common.number}>{money(unit.sellingPrice)}</Text>
              </View>
              <Text style={common.link}>
                {draft.items.some((x) => x.key === unit.id)
                  ? "Added"
                  : "Add to sale"}
              </Text>
            </Pressable>
          ))}
          {quantities.data?.items
            .filter((x) => x.quantity > 0)
            .map((item) => (
              <Pressable
                key={item.productVariantId}
                style={common.item}
                onPress={() =>
                  draft.add({
                    key: item.productVariantId,
                    stockUnitId: null,
                    productVariantId: item.productVariantId,
                    description: item.name,
                    sellingPrice: Number(item.sellingPrice),
                    quantity: 1,
                    available: item.quantity,
                    identifiers: [],
                  })
                }
              >
                <View style={common.between}>
                  <View style={common.grow}>
                    <Text style={common.name}>{item.name}</Text>
                    <Caption>
                      {item.quantity} available · {item.brand}
                    </Caption>
                  </View>
                  <Text style={common.number}>{money(item.sellingPrice)}</Text>
                </View>
                <Text style={common.link}>Add to sale</Text>
              </Pressable>
            ))}
        </Section>
        <Section title="Customer">
          <PartyPicker selected={draft.customer} onSelect={draft.setCustomer} />
        </Section>
        <Section
          title={
            "Basket · " +
            draft.items.reduce((n, x) => n + x.quantity, 0) +
            " items"
          }
        >
          <Card>
            {!draft.items.length && (
              <Empty
                title="Your sale starts here"
                detail="Scan a phone or find an accessory above."
              />
            )}
            {draft.items.map((item) => (
              <View key={item.key} style={common.item}>
                <Text style={common.name}>{item.description}</Text>
                {!!item.identifiers.length && (
                  <Caption>{item.identifiers.join(" · ")}</Caption>
                )}
                <View style={common.between}>
                  {item.stockUnitId ? (
                    <Caption>1 phone</Caption>
                  ) : (
                    <View style={common.row}>
                      <SecondaryButton
                        label="−"
                        disabled={item.quantity <= 1}
                        onPress={() =>
                          draft.setQuantity(item.key, item.quantity - 1)
                        }
                      />
                      <Text style={common.number}>{item.quantity}</Text>
                      <SecondaryButton
                        label="+"
                        disabled={item.quantity >= item.available}
                        onPress={() =>
                          draft.setQuantity(item.key, item.quantity + 1)
                        }
                      />
                    </View>
                  )}
                  <SecondaryButton
                    label="Remove"
                    danger
                    onPress={() => draft.remove(item.key)}
                  />
                </View>
                <Field
                  label="Selling price per item"
                  defaultValue={String(item.sellingPrice)}
                  key={item.key + "price"}
                  keyboardType="decimal-pad"
                  onEndEditing={(e) => {
                    if (/^\d+(\.\d{1,2})?$/.test(e.nativeEvent.text))
                      draft.setPrice(item.key, Number(e.nativeEvent.text));
                  }}
                />
              </View>
            ))}
            <View style={common.between}>
              <Caption>Items total · includes GST</Caption>
              <Text style={common.number}>
                {money(
                  draft.items.reduce(
                    (sum, x) => sum + x.sellingPrice * x.quantity,
                    0,
                  ),
                )}
              </Text>
            </View>
            <PrimaryButton
              label="Review & collect"
              disabled={!draft.items.length || !draft.customer}
              onPress={() => router.push("/checkout")}
            />
          </Card>
        </Section>
      </ScreenBody>
    </Access>
  );
}
