import { useRouter } from "expo-router";
import { Pressable, Text, View } from "react-native";
import {
  Caption,
  Card,
  ErrorNotice,
  Header,
  Notice,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { Icon, IconName } from "@/components/icon";
import { useAuth } from "@/lib/auth";
import { query, useData } from "@/lib/use-data";
import { dateLabel, money } from "@/lib/format";
import { LedgerAccount, Page, Row } from "@/lib/types";
import { palette } from "@/lib/theme";
export default function Today() {
  const router = useRouter();
  const { branchId, branches, session, can, startupError, reconnect } =
    useAuth();
  const summary = useData<Row>(
    branchId && can("reports.view")
      ? "/dashboard/summary?branchId=" + branchId
      : null,
  );
  const dues = useData<Page<LedgerAccount>>(
    branchId && can("customers.credit.view")
      ? "/lenden/accounts?" +
          query({
            branchId,
            pageSize: 3,
            filter: "owed",
            sortBy: "originalDate",
          })
      : null,
  );
  const actions: {
    label: string;
    note: string;
    icon: IconName;
    path: string;
    permission: string;
  }[] = [
    {
      label: "New sale",
      note: "Scan, bill & collect",
      icon: "sell",
      path: "/sell",
      permission: "sales.create",
    },
    {
      label: "Receive stock",
      note: "Phones & accessories",
      icon: "stock",
      path: "/stock-receive",
      permission: "inventory.adjust",
    },
    {
      label: "LenDen",
      note: "Give, receive & follow up",
      icon: "ledger",
      path: "/lenden",
      permission: "customers.credit.view",
    },
    {
      label: "Payments",
      note: "Record actual money",
      icon: "receipt",
      path: "/payments",
      permission: "payments.view",
    },
  ];
  return (
    <Screen>
      <Header
        title={
          "Hello, " +
          (session?.user.displayName?.split(" ")[0] || "shopkeeper") +
          "."
        }
        kicker={
          branches.find((x) => x.id === branchId)?.name.toUpperCase() ||
          "YOUR SHOP"
        }
        detail="A clear view of your shop, wherever you are."
        back={false}
      />
      <ErrorNotice
        error={startupError || summary.error}
        retry={() =>
          void reconnect()
            .then(() => summary.reload())
            .catch(() => undefined)
        }
      />
      {can("reports.view") && (
        <Card
          style={{ backgroundColor: palette.pine, borderColor: palette.pine }}
        >
          <Text
            style={{
              color: "#DAE9D8",
              fontSize: 12,
              fontWeight: "700",
              letterSpacing: 1.5,
            }}
          >
            SALES TODAY
          </Text>
          <Text style={[common.amount, { color: "white", fontSize: 38 }]}>
            {summary.loading ? "—" : money(summary.data?.netSales)}
          </Text>
          <View style={common.between}>
            <Caption style={{ color: "#DAE9D8" }}>
              Received {money(summary.data?.paymentsReceived)}
            </Caption>
            <Caption style={{ color: "#DAE9D8" }}>
              Expenses {money(summary.data?.expenses)}
            </Caption>
          </View>
        </Card>
      )}
      <Section title="At your counter">
        <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 12 }}>
          {actions
            .filter((x) => can(x.permission))
            .map((action) => (
              <Pressable
                key={action.path}
                onPress={() => router.push(action.path as never)}
                style={({ pressed }) => ({
                  flexBasis: "46%",
                  flexGrow: 1,
                  minHeight: 126,
                  padding: 17,
                  borderRadius: 20,
                  borderWidth: 1,
                  borderColor: palette.line,
                  backgroundColor: pressed ? palette.pineSoft : palette.paper,
                  gap: 9,
                })}
              >
                <Icon name={action.icon} />
                <Text style={common.name}>{action.label}</Text>
                <Caption>{action.note}</Caption>
              </Pressable>
            ))}
        </View>
      </Section>
      {can("reports.view") && (
        <Section title="Money picture">
          <Card>
            {[
              ["Customer dues", summary.data?.customerOutstanding],
              ["Customer credit", summary.data?.customerCredit],
              ["Supplier payable", summary.data?.supplierPayable],
              ["Supplier owes shop", summary.data?.supplierReceivable],
              ...(can("inventory.cost.view")
                ? [
                    [
                      "Stock purchase value incl. GST",
                      summary.data?.stockPurchaseValue,
                    ],
                  ]
                : []),
            ].map(([label, amount]) => (
              <View key={String(label)} style={common.between}>
                <Caption style={common.grow}>{String(label)}</Caption>
                <Text style={common.number}>{money(amount)}</Text>
              </View>
            ))}
          </Card>
        </Section>
      )}
      {can("customers.credit.view") && (
        <Section title="Ready for collection">
          <ErrorNotice error={dues.error} />
          <Card>
            {dues.data?.items.length ? (
              dues.data.items.map((account) => (
                <Pressable
                  key={account.id}
                  style={common.item}
                  onPress={() =>
                    router.push({
                      pathname: "/customer/[id]",
                      params: { id: account.id },
                    })
                  }
                >
                  <View style={common.between}>
                    <Text style={[common.name, common.grow]}>
                      {account.name}
                    </Text>
                    <Text style={common.number}>{money(account.lenaHai)}</Text>
                  </View>
                  <Caption>
                    Original · {dateLabel(account.originalDate)} ·{" "}
                    {account.phone}
                  </Caption>
                </Pressable>
              ))
            ) : (
              <Caption>No customer dues to collect.</Caption>
            )}
            <SecondaryButton
              label="Open customer ledger"
              onPress={() => router.push("/lenden")}
            />
          </Card>
        </Section>
      )}
      <Notice>
        All figures come from the shop’s posted records. Refresh after the
        counter team posts a transaction.
      </Notice>
    </Screen>
  );
}
