import { useState } from "react";
import { Alert } from "react-native";
import {
  Caption,
  Card,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
  SecondaryButton,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useAppLock } from "@/lib/app-lock";
import { errorText } from "@/lib/format";
export default function AppSettings() {
  const { request, logout, baseUrl } = useAuth();
  const lock = useAppLock();
  const [old, setOld] = useState("");
  const [next, setNext] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const change = async () => {
    setBusy(true);
    try {
      await request("/auth/change-password", {
        method: "POST",
        body: { currentPassword: old, newPassword: next },
      });
      await logout().catch(() => undefined);
      Alert.alert(
        "Password changed",
        "All active sessions are revoked. Sign in with the new password.",
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Security & app settings." />
      <ErrorNotice error={error} />
      <Card>
        <Caption>Connected shop · {baseUrl}</Caption>
        <SecondaryButton
          label={
            lock.enabled
              ? "Disable biometric app lock"
              : "Enable biometric app lock"
          }
          onPress={() =>
            void lock.toggle().catch((e) => setError(errorText(e)))
          }
        />
        <Notice>
          The app lock protects this phone when you leave the app. Server
          permissions still control every action.
        </Notice>
      </Card>
      <Card>
        <Field
          label="Current password"
          value={old}
          onChangeText={setOld}
          secureTextEntry
        />
        <Field
          label="New password (12+ characters)"
          value={next}
          onChangeText={setNext}
          secureTextEntry
        />
        <PrimaryButton
          label="Change password & revoke sessions"
          loading={busy}
          disabled={!old || next.length < 12}
          onPress={() => void change()}
        />
      </Card>
      <Notice>
        Financial data is stored on your shop’s PostgreSQL server. This phone
        stores the protected session only. Daily local and Backblaze recovery
        policies run on the shop computer/server, including uploads and database
        backups.
      </Notice>
    </Screen>
  );
}
