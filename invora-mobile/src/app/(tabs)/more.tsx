import { useRouter } from "expo-router";
import { Alert, Pressable, Text, View } from "react-native";
import {
  Caption,
  Card,
  Header,
  Notice,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { Icon, IconName } from "@/components/icon";
import { useAuth } from "@/lib/auth";
import { palette } from "@/lib/theme";
const links: {
  label: string;
  detail: string;
  path: string;
  icon: IconName;
  permission: string;
}[] = [
  {
    label: "Sales & invoices",
    detail: "Invoice search, PDFs, returns and refunds",
    path: "/sales",
    icon: "receipt",
    permission: "sales.view",
  },
  {
    label: "Purchases",
    detail: "Receive goods and manage supplier bills",
    path: "/purchases",
    icon: "stock",
    permission: "purchase.view",
  },
  {
    label: "Payments",
    detail: "Receipts, refunds and invoice allocations",
    path: "/payments",
    icon: "ledger",
    permission: "payments.view",
  },
  {
    label: "Customers & suppliers",
    detail: "Contacts, addresses and account history",
    path: "/contacts",
    icon: "people",
    permission: "customers.view",
  },
  {
    label: "Stock transfers",
    detail: "Dispatch and verify branch receipts",
    path: "/transfers",
    icon: "truck",
    permission: "inventory.transfer",
  },
  {
    label: "Shop expenses",
    detail: "Record costs and correct mistakes",
    path: "/expenses",
    icon: "ledger",
    permission: "expenses.view",
  },
  {
    label: "Reports & exports",
    detail: "Sales, GST, collections and stock value",
    path: "/reports",
    icon: "chart",
    permission: "reports.view",
  },
  {
    label: "Shop management",
    detail: "Business details, team and branches",
    path: "/management",
    icon: "settings",
    permission: "business.settings",
  },
];
export default function More() {
  const router = useRouter();
  const { session, branches, branchId, selectBranch, can, logout, baseUrl } =
    useAuth();
  return (
    <Screen>
      <Header title="Your workspace." kicker="INVORA" back={false} />
      <Card style={{ backgroundColor: palette.pineSoft }}>
        <Text style={common.name}>{session?.user.displayName}</Text>
        <Caption>
          {session?.user.isOwner ? "Business owner" : "Shop staff"} ·{" "}
          {branches.find((x) => x.id === branchId)?.name}
        </Caption>
        <Caption>{baseUrl.replace(/^https?:\/\//, "")}</Caption>
      </Card>
      <Section title="Manage your shop">
        <Card>
          {links
            .filter((x) => can(x.permission))
            .map((link) => (
              <Pressable
                key={link.path}
                accessibilityRole="button"
                accessibilityLabel={link.label}
                style={[common.item, common.row]}
                onPress={() => router.push(link.path as never)}
              >
                <View
                  style={{
                    padding: 11,
                    borderRadius: 13,
                    backgroundColor: palette.pineSoft,
                  }}
                >
                  <Icon name={link.icon} />
                </View>
                <View style={common.grow}>
                  <Text style={common.name}>{link.label}</Text>
                  <Caption>{link.detail}</Caption>
                </View>
                <Icon name="arrow" size={18} />
              </Pressable>
            ))}
        </Card>
      </Section>
      {branches.length > 1 && (
        <Section title="Working branch">
          <View style={common.wrap}>
            {branches.map((branch) => (
              <SecondaryButton
                key={branch.id}
                label={(branchId === branch.id ? "✓ " : "") + branch.name}
                onPress={() => void selectBranch(branch.id)}
              />
            ))}
          </View>
        </Section>
      )}
      <Notice>
        Your phone connects to the shop’s database. Device changes do not move
        or erase the shop records. Keep the server backup policy enabled.
      </Notice>
      <SecondaryButton
        label="Security & app settings"
        onPress={() => router.push("/app-settings")}
      />
      <SecondaryButton
        label="Sign out"
        danger
        onPress={() =>
          Alert.alert(
            "Sign out from this phone?",
            "The local session will be removed.",
            [
              { text: "Cancel", style: "cancel" },
              {
                text: "Sign out",
                style: "destructive",
                onPress: () => void logout().catch(() => undefined),
              },
            ],
          )
        }
      />
      <Caption style={{ textAlign: "center" }}>
        Invora 1.1 · Android & iPhone
      </Caption>
    </Screen>
  );
}
