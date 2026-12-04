import { useRouter } from "expo-router";
import { useState } from "react";
import { Pressable, Text } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Field,
  Header,
  Pager,
  PrimaryButton,
  Screen,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { query, useData, useDebounced } from "@/lib/use-data";
import { money } from "@/lib/format";
import { DocumentView, Page } from "@/lib/types";
export default function Purchases() {
  const router = useRouter();
  const { branchId } = useAuth();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [page, setPage] = useState(1);
  const result = useData<Page<DocumentView>>(
    branchId
      ? "/purchases?" + query({ branchId, search: term, page, pageSize: 20 })
      : null,
  );
  return (
    <Screen>
      <Header title="Purchases." kicker="SUPPLIER BILLS & STOCK" />
      <PrimaryButton
        label="+ New supplier purchase"
        onPress={() =>
          router.push({ pathname: "/stock-receive", params: { purchase: "1" } })
        }
      />
      <Field
        label="Find supplier / invoice"
        value={search}
        onChangeText={(v) => {
          setSearch(v);
          setPage(1);
        }}
      />
      <ErrorNotice error={result.error} retry={() => void result.reload()} />
      {result.loading ? (
        <Busy />
      ) : (
        <Card>
          {result.data?.items.map((item) => (
            <Pressable
              key={item.id}
              style={common.item}
              onPress={() =>
                router.push({
                  pathname: "/purchase/[id]",
                  params: { id: item.id },
                })
              }
            >
              <Text style={common.name}>{item.number || "Draft purchase"}</Text>
              <Text style={common.number}>{money(item.total)}</Text>
              <Caption>{item.status}</Caption>
            </Pressable>
          ))}
        </Card>
      )}
      <Pager
        page={page}
        size={20}
        total={result.data?.totalItems ?? 0}
        onChange={setPage}
      />
    </Screen>
  );
}
