import { useRouter } from "expo-router";
import { useState } from "react";
import { Pressable, Text } from "react-native";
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
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { query, useData, useDebounced } from "@/lib/use-data";
import { errorText } from "@/lib/format";
import { Page, StockUnit, QuantityStock, Row } from "@/lib/types";
type Line = {
  key: string;
  productVariantId: string;
  stockUnitId: string | null;
  description: string;
  quantity: number;
};
export default function Transfers() {
  const router = useRouter();
  const { request, branchId, branches } = useAuth();
  const [destination, setDestination] = useState("");
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [note, setNote] = useState("");
  const [lines, setLines] = useState<Line[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const transfers = useData<Row[]>(
    branchId ? "/stock-transfers?branchId=" + branchId : null,
  );
  const units = useData<Page<StockUnit>>(
    term.length >= 2
      ? "/inventory?" +
          query({ branchId, availableOnly: true, search: term, pageSize: 10 })
      : null,
  );
  const qty = useData<Page<QuantityStock>>(
    term.length >= 2
      ? "/inventory/balances?" + query({ branchId, search: term, pageSize: 10 })
      : null,
  );
  const dispatch = async () => {
    setBusy(true);
    try {
      const result = await request<{ id: string }>("/stock-transfers", {
        method: "POST",
        idempotent: true,
        body: {
          fromBranchId: branchId,
          toBranchId: destination,
          note,
          items: lines.map(({ productVariantId, stockUnitId, quantity }) => ({
            productVariantId,
            stockUnitId,
            quantity,
          })),
        },
      });
      setLines([]);
      router.push({ pathname: "/transfer/[id]", params: { id: result.id } });
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Stock transfers." kicker="BRANCH TO BRANCH" />
      <ErrorNotice error={error || transfers.error} />
      {branches.length < 2 ? (
        <Notice>
          Add another branch in Management before transferring stock.
        </Notice>
      ) : (
        <Section title="Dispatch stock">
          <Caption>Destination branch</Caption>
          <Chips
            value={destination}
            onChange={setDestination}
            options={branches
              .filter((x) => x.id !== branchId)
              .map((x) => ({ label: x.name, value: x.id }))}
          />
          <Field label="Find item" value={search} onChangeText={setSearch} />
          {units.data?.items.map((unit) => (
            <SecondaryButton
              key={unit.id}
              label={unit.description + " · " + unit.identifiers.join(" / ")}
              onPress={() =>
                setLines((current) =>
                  current.some((x) => x.key === unit.id)
                    ? current
                    : [
                        ...current,
                        {
                          key: unit.id,
                          productVariantId: unit.productVariantId,
                          stockUnitId: unit.id,
                          description: unit.description,
                          quantity: 1,
                        },
                      ],
                )
              }
            />
          ))}
          {qty.data?.items
            .filter((x) => x.quantity > 0)
            .map((item) => (
              <SecondaryButton
                key={item.productVariantId}
                label={item.name + " · " + item.quantity + " available"}
                onPress={() =>
                  setLines((current) => {
                    const existing = current.find(
                      (x) => x.key === item.productVariantId,
                    );
                    return existing
                      ? current.map((x) =>
                          x.key === item.productVariantId
                            ? {
                                ...x,
                                quantity: Math.min(
                                  x.quantity + 1,
                                  item.quantity,
                                ),
                              }
                            : x,
                        )
                      : [
                          ...current,
                          {
                            key: item.productVariantId,
                            productVariantId: item.productVariantId,
                            stockUnitId: null,
                            description: item.name,
                            quantity: 1,
                          },
                        ];
                  })
                }
              />
            ))}
          {lines.map((line) => (
            <Card key={line.key}>
              <Text style={common.name}>
                {line.description} × {line.quantity}
              </Text>
              <SecondaryButton
                label="Remove"
                danger
                onPress={() =>
                  setLines((current) =>
                    current.filter((x) => x.key !== line.key),
                  )
                }
              />
            </Card>
          ))}
          <Field label="Transfer note" value={note} onChangeText={setNote} />
          <PrimaryButton
            label="Dispatch selected stock"
            loading={busy}
            disabled={!destination || !lines.length}
            onPress={() => void dispatch()}
          />
        </Section>
      )}
      <Section title="Transfer history">
        {transfers.loading ? (
          <Busy />
        ) : (
          <Card>
            {transfers.data?.map((item) => (
              <Pressable
                key={String(item.id)}
                style={common.item}
                onPress={() =>
                  router.push({
                    pathname: "/transfer/[id]",
                    params: { id: String(item.id) },
                  })
                }
              >
                <Text style={common.name}>{String(item.number)}</Text>
                <Caption>
                  {branches.find((x) => x.id === item.fromBranchId)?.name} →{" "}
                  {branches.find((x) => x.id === item.toBranchId)?.name} ·{" "}
                  {String(item.status)}
                </Caption>
              </Pressable>
            ))}
          </Card>
        )}
      </Section>
    </Screen>
  );
}
