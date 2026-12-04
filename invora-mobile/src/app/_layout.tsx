import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { useNetworkState } from "expo-network";
import { Text, View } from "react-native";
import { AuthProvider, useAuth } from "@/lib/auth";
import { SaleDraftProvider } from "@/lib/sale-draft";
import { AppLock } from "@/lib/app-lock";
import { Busy } from "@/components/ui";
const protectedScreens = [
  "(tabs)",
  "checkout",
  "customer/[id]",
  "inventory/[id]",
  "lenden-entry",
  "follow-up",
  "payments",
  "purchases",
  "reports",
  "sale/[id]",
  "sales",
  "scan",
  "stock-receive",
  "sale-return",
  "purchase/[id]",
  "product-edit",
  "contact-edit",
  "contacts",
  "customer-safety",
  "purchase-return",
  "expenses",
  "transfers",
  "transfer/[id]",
  "management",
  "app-settings",
  "explore",
];
function Navigator() {
  const { ready, session } = useAuth();
  const network = useNetworkState();
  if (!ready) return <Busy />;
  return (
    <AppLock>
      <StatusBar style="dark" />
      {network.isConnected === false && (
        <View
          style={{ padding: 12, paddingTop: 40, backgroundColor: "#FFF4D9" }}
        >
          <Text>Offline · reconnect before recording shop transactions.</Text>
        </View>
      )}
      <Stack
        screenOptions={{ headerShown: false, animation: "slide_from_right" }}
      >
        <Stack.Screen name="index" />
        <Stack.Protected guard={!session}>
          <Stack.Screen name="login" />
        </Stack.Protected>
        <Stack.Protected guard={!!session}>
          {protectedScreens.map((name) => (
            <Stack.Screen key={name} name={name} />
          ))}
        </Stack.Protected>
      </Stack>
    </AppLock>
  );
}
export default function Root() {
  return (
    <AuthProvider>
      <SaleDraftProvider>
        <Navigator />
      </SaleDraftProvider>
    </AuthProvider>
  );
}
