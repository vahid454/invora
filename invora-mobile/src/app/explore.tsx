import { Redirect } from "expo-router";

// Compatibility redirect for stale Expo starter links. Invora never exposes starter content.
export default function ExploreRedirect() {
  return <Redirect href="/today" />;
}
