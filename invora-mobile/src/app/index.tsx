import { Redirect } from "expo-router";
import { Busy, Screen } from "@/components/ui";
import { useAuth } from "@/lib/auth";
export default function Index() {
  const { ready, session } = useAuth();
  if (!ready)
    return (
      <Screen scroll={false}>
        <Busy />
      </Screen>
    );
  return <Redirect href={session ? "/today" : "/login"} />;
}
