import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert } from "react-native";
import {
  Card,
  Caption,
  Chips,
  ErrorNotice,
  Field,
  Header,
  Notice,
  PrimaryButton,
  Screen,
} from "@/components/ui";
import { PartyPicker } from "@/components/party-picker";
import { useAuth } from "@/lib/auth";
import { errorText, money, today } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { useData } from "@/lib/use-data";
import { Customer, LedgerAccount } from "@/lib/types";
export default function LenDenEntry() {
  const params = useLocalSearchParams<{
    customerId?: string;
    customerName?: string;
    phone?: string;
    direction?: string;
  }>();
  const router = useRouter();
  const { request, branchId } = useAuth();
  const [selected, setSelected] = useState<Customer | null>(
    params.customerId
      ? {
          id: params.customerId,
          name: params.customerName || "Selected customer",
          phone: params.phone || "",
        }
      : null,
  );
  const [direction, setDirection] = useState(
    params.direction === "Out" ? "Out" : "In",
  );
  const [amount, setAmount] = useState("");
  const [method, setMethod] = useState("1");
  const [date, setDate] = useState(today());
  const [reason, setReason] = useState("");
  const [reference, setReference] = useState("");
  const [oldDue, setOldDue] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const account = useData<LedgerAccount>(
    selected && branchId
      ? "/lenden/accounts/" + selected.id + "?branchId=" + branchId
      : null,
  );
  const save = async () => {
    setBusy(true);
    setError("");
    try {
      const parsed = parseMoney(amount, "Amount", true);
      if (!selected) throw new Error("Choose a customer.");
      if (!reason.trim()) throw new Error("Add a reason for this entry.");
      if (oldDue)
        await request("/lenden/existing-dues", {
          method: "POST",
          idempotent: true,
          body: {
            branchId,
            customerId: selected.id,
            reference: reference || "Mobile register",
            description: reason,
            financeReference: "",
            amount: parsed,
            businessDate: date,
            dueDate: null,
            companionName: "",
            companionPhone: "",
          },
        });
      else if (direction === "In")
        await request("/payments", {
          method: "POST",
          idempotent: true,
          body: {
            branchId,
            partyId: selected.id,
            amount: parsed,
            method: Number(method),
            businessDate: date,
            reference,
            note: reason,
            allocations: [],
            autoAllocate: true,
            refund: false,
          },
        });
      else
        await request("/lenden/entries", {
          method: "POST",
          idempotent: true,
          body: {
            branchId,
            customerId: selected.id,
            direction,
            amount: parsed,
            method: Number(method),
            businessDate: date,
            reference,
            note: reason,
          },
        });
      Alert.alert(
        "Ledger updated",
        oldDue
          ? "The old due was added without recording cash movement."
          : direction === "In"
            ? "The payment reduced the customer balance."
            : "Money given increased the customer balance.",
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
      <Header title="Give / receive." kicker="CUSTOMER LEDGER" />
      <ErrorNotice error={error} />
      <Chips
        value={oldDue ? "old" : direction}
        onChange={(v) => {
          setOldDue(v === "old");
          if (v !== "old") setDirection(v);
        }}
        options={[
          { label: "Receive", value: "In" },
          { label: "Give", value: "Out" },
          { label: "Add old due", value: "old" },
        ]}
      />
      <PartyPicker selected={selected} onSelect={setSelected} />
      {account.data && (
        <Card>
          <Caption>Current balance: {money(account.data.netBalance)}</Caption>
          <Caption>
            After this entry:{" "}
            {money(
              Number(account.data.netBalance) +
                (oldDue || direction === "Out" ? 1 : -1) * Number(amount || 0),
            )}
          </Caption>
        </Card>
      )}
      {oldDue && (
        <Notice>
          Use the original date in your handwritten register. This adds debt; it
          does not record cash given today.
        </Notice>
      )}
      <Field
        label="Amount"
        value={amount}
        onChangeText={setAmount}
        keyboardType="decimal-pad"
        placeholder="0.00"
      />
      <Field
        label={oldDue ? "Original date" : "Transaction date"}
        value={date}
        onChangeText={setDate}
        placeholder="YYYY-MM-DD"
      />
      {!oldDue && (
        <Chips
          value={method}
          onChange={setMethod}
          options={[
            { label: "Cash", value: "1" },
            { label: "UPI", value: "2" },
            { label: "Card", value: "3" },
            { label: "Bank", value: "4" },
          ]}
        />
      )}
      <Field
        label="Reason / item / conversation"
        value={reason}
        onChangeText={setReason}
        multiline
      />
      <Field
        label="Reference (optional)"
        value={reference}
        onChangeText={setReference}
      />
      <PrimaryButton
        label={
          oldDue
            ? "Add old due"
            : direction === "In"
              ? "Record received money"
              : "Record given money"
        }
        loading={busy}
        disabled={!selected || !amount || !reason.trim()}
        onPress={() => void save()}
      />
    </Screen>
  );
}
