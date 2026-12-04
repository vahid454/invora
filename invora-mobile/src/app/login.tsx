import { Redirect } from "expo-router";
import { useEffect, useState } from "react";
import { Text, View } from "react-native";
import {
  Card,
  Caption,
  ErrorNotice,
  Field,
  PrimaryButton,
  Screen,
  SecondaryButton,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { errorText } from "@/lib/format";
import { palette, type } from "@/lib/theme";
export default function Login() {
  const { ready, session, login, baseUrl, configure, startupError } = useAuth();
  const [url, setUrl] = useState(baseUrl);
  const [editing, setEditing] = useState(!baseUrl);
  const [name, setName] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    queueMicrotask(() => {
      setUrl(baseUrl);
      setEditing(!baseUrl);
    });
  }, [baseUrl]);
  if (ready && session) return <Redirect href="/today" />;
  const connect = async () => {
    setBusy(true);
    try {
      await configure(url);
      setEditing(false);
      setError("");
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  const submit = async () => {
    setBusy(true);
    setError("");
    try {
      await login(name.trim(), password);
      setPassword("");
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen style={{ justifyContent: "center", gap: 24, paddingVertical: 28 }}>
      <View style={{ gap: 12 }}>
        <Text
          style={{
            fontFamily: type,
            fontSize: 48,
            fontWeight: "900",
            letterSpacing: -2,
            color: palette.pine,
          }}
        >
          invora<Text style={{ color: "#7B9C3A" }}>.</Text>
        </Text>
        <Text
          style={{
            fontFamily: type,
            fontSize: 34,
            fontWeight: "800",
            lineHeight: 40,
            color: palette.ink,
            letterSpacing: -1,
          }}
        >
          Your shop.{"\n"}Always within reach.
        </Text>
        <Caption>Invoices, stock and one simple customer ledger.</Caption>
      </View>
      <ErrorNotice error={error || startupError} />
      {editing ? (
        <Card>
          <Field
            label="Shop server address"
            value={url}
            onChangeText={setUrl}
            placeholder="https://shop.example.com"
            keyboardType="url"
            autoCapitalize="none"
            autoCorrect={false}
          />
          <Caption>
            Use the same shop server as your computer. The owner provides this
            address.
          </Caption>
          <PrimaryButton
            label="Connect to shop"
            onPress={() => void connect()}
            loading={busy}
            disabled={!url.trim()}
          />
        </Card>
      ) : (
        <Card>
          <Field
            label="Owner / staff login"
            value={name}
            onChangeText={setName}
            autoCapitalize="none"
            autoCorrect={false}
            autoComplete="username"
            placeholder="Your login"
          />
          <Field
            label="Password"
            value={password}
            onChangeText={setPassword}
            secureTextEntry
            autoComplete="current-password"
            placeholder="Your password"
            onSubmitEditing={() => void submit()}
          />
          <PrimaryButton
            label="Open my shop"
            onPress={() => void submit()}
            loading={busy}
            disabled={!name.trim() || !password}
          />
          <Caption>{baseUrl.replace(/^https?:\/\//, "")}</Caption>
          <SecondaryButton
            label="Change shop address"
            onPress={() => setEditing(true)}
          />
        </Card>
      )}
      <Text style={[common.label, { textAlign: "center" }]}>
        Invora 1.1 · Secure session · Shared shop records
      </Text>
    </Screen>
  );
}
