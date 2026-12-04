import { Redirect, Tabs } from "expo-router";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { Busy } from "@/components/ui";
import { Icon, IconName } from "@/components/icon";
import { useAuth } from "@/lib/auth";
import { palette } from "@/lib/theme";
const tabs: { name: string; label: string; icon: IconName }[] = [
  { name: "today", label: "Today", icon: "home" },
  { name: "sell", label: "Sell", icon: "sell" },
  { name: "inventory", label: "Stock", icon: "stock" },
  { name: "lenden", label: "LenDen", icon: "ledger" },
  { name: "more", label: "More", icon: "more" },
];
export default function TabsLayout() {
  const { ready, session } = useAuth();
  const insets = useSafeAreaInsets();
  if (!ready) return <Busy />;
  if (!session) return <Redirect href="/login" />;
  return (
    <Tabs
      screenOptions={{
        headerShown: false,
        tabBarActiveTintColor: palette.pine,
        tabBarInactiveTintColor: "#748578",
        tabBarStyle: {
          backgroundColor: palette.paper,
          borderTopColor: palette.line,
          height: 62 + insets.bottom,
          paddingTop: 6,
          paddingBottom: Math.max(7, insets.bottom),
        },
        tabBarLabelStyle: { fontWeight: "700", fontSize: 11 },
      }}
    >
      {tabs.map((tab) => (
        <Tabs.Screen
          key={tab.name}
          name={tab.name}
          options={{
            title: tab.label,
            tabBarIcon: ({ color }) => (
              <Icon
                name={tab.icon}
                color={typeof color === "string" ? color : palette.pine}
              />
            ),
          }}
        />
      ))}
    </Tabs>
  );
}
