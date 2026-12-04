import { useLocalSearchParams, useRouter } from "expo-router";
import { useEffect, useState } from "react";
import { Alert } from "react-native";
import {
  Busy,
  ErrorNotice,
  Field,
  Header,
  PrimaryButton,
  Screen,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useData } from "@/lib/use-data";
import { errorText } from "@/lib/format";
import { Customer } from "@/lib/types";
export default function ContactEdit() {
  const { id, kind: rawKind } = useLocalSearchParams<{
    id: string;
    kind?: string;
  }>();
  const kind = rawKind === "suppliers" ? "suppliers" : "customers";
  const { request, branchId } = useAuth();
  const router = useRouter();
  const result = useData<{ party: Customer }>(
    "/" + kind + "/" + id + "?branchId=" + branchId,
  );
  const [form, setForm] = useState<Customer | null>(null);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (result.data) queueMicrotask(() => setForm(result.data!.party));
  }, [result.data]);
  const save = async () => {
    if (!form) return;
    setBusy(true);
    try {
      await request("/" + kind + "/" + id, {
        method: "PUT",
        idempotent: true,
        body: {
          name: form.name,
          phone: form.phone,
          alternatePhone: form.alternatePhone || "",
          address: form.address || "",
          email: form.email || "",
          stateCode: form.stateCode || "",
          gstin: form.gstin || "",
          creditLimit: form.creditLimit ?? null,
        },
      });
      Alert.alert("Contact saved", "Contact details were updated.", [
        { text: "Done", onPress: () => router.back() },
      ]);
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Edit contact." />
      <ErrorNotice error={error || result.error} />
      {!form ? (
        <Busy />
      ) : (
        <>
          {(
            [
              "name",
              "phone",
              "alternatePhone",
              "address",
              "email",
              "gstin",
              "stateCode",
            ] as const
          ).map((key) => (
            <Field
              key={key}
              label={
                {
                  name: "Full name",
                  phone: "Primary mobile",
                  alternatePhone: "Second mobile",
                  address: "Address",
                  email: "Email",
                  gstin: "GSTIN",
                  stateCode: "State code",
                }[key]
              }
              value={form[key] || ""}
              onChangeText={(value) => setForm({ ...form, [key]: value })}
              multiline={key === "address"}
              keyboardType={
                key.toLowerCase().includes("phone") ? "phone-pad" : "default"
              }
            />
          ))}
          <PrimaryButton
            label="Save contact"
            loading={busy}
            onPress={() => void save()}
          />
        </>
      )}
    </Screen>
  );
}
