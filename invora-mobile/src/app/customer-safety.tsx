import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert } from "react-native";
import {
  Chips,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { errorText } from "@/lib/format";
export default function Safety() {
  const { id, status: initial } = useLocalSearchParams<{
    id: string;
    status: string;
  }>();
  const router = useRouter();
  const { request, branchId } = useAuth();
  const [status, setStatus] = useState(initial || "Blocked");
  const [reason, setReason] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      await request("/customers/" + id + "/safety", {
        method: "PUT",
        idempotent: true,
        body: { branchId, status, reason },
      });
      Alert.alert(
        "Internal flag updated",
        "The financial ledger remains intact.",
        [{ text: "Done", onPress: () => router.back() }],
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Internal customer flag." />
      <ErrorNotice error={error} />
      <Notice>
        Only the owner or an authorized manager can change this. Flagged
        customers cannot receive reminders or new dealings. Clear the flag only
        after an owner review.
      </Notice>
      <Chips
        value={status}
        onChange={setStatus}
        options={[
          { label: "Blacklist", value: "Blocked" },
          { label: "Fraud concern", value: "FraudConcern" },
          { label: "Clear flag", value: "Clear" },
        ]}
      />
      <Field
        label="Reason *"
        value={reason}
        onChangeText={setReason}
        multiline
      />
      <PrimaryButton
        label="Save internal status"
        disabled={!reason.trim()}
        loading={busy}
        onPress={() => void save()}
      />
    </Screen>
  );
}
