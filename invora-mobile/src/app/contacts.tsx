import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Pressable, Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  Chips,
  ErrorNotice,
  Field,
  Header,
  Pager,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { PartyPicker } from "@/components/party-picker";
import { useAuth } from "@/lib/auth";
import { query, useData, useDebounced } from "@/lib/use-data";
import { money } from "@/lib/format";
import { Customer, Page } from "@/lib/types";
export default function Contacts() {
  const params = useLocalSearchParams<{ kind?: string }>();
  const router = useRouter();
  const { branchId } = useAuth();
  const [kind, setKind] = useState(
    params.kind === "suppliers" ? "suppliers" : "customers",
  );
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [page, setPage] = useState(1);
  const [selected, setSelected] = useState<Customer | null>(null);
  const result = useData<Page<Customer & { balance?: string }>>(
    kind === "suppliers"
      ? "/suppliers/accounts?" +
          query({ branchId, search: term, page, pageSize: 20 })
      : "/customers?" + query({ search: term, page, pageSize: 20 }),
  );
  return (
    <Screen>
      <Header
        title={kind === "suppliers" ? "Suppliers." : "Customers."}
        kicker="CONTACTS"
      />
      <Chips
        value={kind}
        onChange={(v) => {
          setKind(v);
          setPage(1);
        }}
        options={[
          { label: "Customers", value: "customers" },
          { label: "Suppliers", value: "suppliers" },
        ]}
      />
      <Field
        label="Find name or phone"
        value={search}
        onChangeText={(v) => {
          setSearch(v);
          setPage(1);
        }}
      />
      <Section title="Add / find contact">
        <PartyPicker
          kind={kind as "customers" | "suppliers"}
          selected={selected}
          onSelect={setSelected}
        />
        {selected && (
          <SecondaryButton
            label="Edit selected contact"
            onPress={() =>
              router.push({
                pathname: "/contact-edit",
                params: { id: selected.id, kind },
              })
            }
          />
        )}
      </Section>
      <ErrorNotice error={result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        <Card>
          {result.data?.items.map((customer) => (
            <Pressable
              key={customer.id}
              style={common.item}
              onPress={() =>
                router.push({
                  pathname:
                    kind === "suppliers" ? "/contact-edit" : "/customer/[id]",
                  params: { id: customer.id, kind },
                })
              }
            >
              <Text style={common.name}>{customer.name}</Text>
              <Caption>
                {customer.phone}
                {customer.alternatePhone ? " / " + customer.alternatePhone : ""}
              </Caption>
              <Caption>{customer.address}</Caption>
              {kind === "suppliers" && (
                <View style={common.between}>
                  <Caption>
                    {Number(customer.balance) >= 0
                      ? "We need to pay"
                      : "We need to receive"}
                  </Caption>
                  <Text style={common.number}>
                    {money(Math.abs(Number(customer.balance)))}
                  </Text>
                </View>
              )}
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
