import { useState } from "react";
import { Alert, Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  Chips,
  ErrorNotice,
  Field,
  Header,
  Pager,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { dateLabel, errorText, money, today } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { useData, query } from "@/lib/use-data";
import { Page, Row } from "@/lib/types";
export default function Expenses() {
  const { request, branchId, can } = useAuth();
  const [category, setCategory] = useState("Shop expense");
  const [description, setDescription] = useState("");
  const [amount, setAmount] = useState("");
  const [method, setMethod] = useState("1");
  const [date, setDate] = useState(today());
  const [page, setPage] = useState(1);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const result = useData<Page<Row>>(
    branchId ? "/expenses?" + query({ branchId, page, pageSize: 20 }) : null,
  );
  const save = async () => {
    setBusy(true);
    try {
      await request("/expenses", {
        method: "POST",
        idempotent: true,
        body: {
          branchId,
          category,
          description,
          amount: parseMoney(amount, "Expense", true),
          method: Number(method),
          businessDate: date,
        },
      });
      setAmount("");
      setDescription("");
      await result.reload();
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  const reverse = async (id: string) => {
    try {
      await request("/expenses/" + id + "/reverse", {
        method: "POST",
        idempotent: true,
        body: { reason: "Mistaken expense corrected from mobile" },
      });
      await result.reload();
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Screen>
      <Header title="Shop expenses." />
      <ErrorNotice error={error || result.error} />
      {can("expenses.create") && (
        <Card>
          <Field label="Category" value={category} onChangeText={setCategory} />
          <Field
            label="What was paid for?"
            value={description}
            onChangeText={setDescription}
          />
          <Field
            label="Actual amount paid"
            value={amount}
            onChangeText={setAmount}
            keyboardType="decimal-pad"
          />
          <Field label="Date" value={date} onChangeText={setDate} />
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
          <PrimaryButton
            label="Record expense"
            disabled={!description || !amount}
            loading={busy}
            onPress={() => void save()}
          />
        </Card>
      )}
      <Section title="History">
        {result.loading ? (
          <Busy />
        ) : (
          <Card>
            {result.data?.items.map((item) => (
              <View key={String(item.id)} style={common.item}>
                <View style={common.between}>
                  <Text style={[common.name, common.grow]}>
                    {String(item.description)}
                  </Text>
                  <Text style={common.number}>{money(item.amount)}</Text>
                </View>
                <Caption>
                  {String(item.category)} · {dateLabel(item.businessDate)}
                  {item.reversed ? " · Reversed" : ""}
                </Caption>
                {can("expenses.reverse") &&
                  !item.reversed &&
                  !item.reversesExpenseId && (
                    <SecondaryButton
                      label="Reverse mistaken expense"
                      danger
                      onPress={() =>
                        Alert.alert(
                          "Reverse expense?",
                          "A correction will be recorded.",
                          [
                            { text: "Cancel", style: "cancel" },
                            {
                              text: "Reverse",
                              onPress: () => void reverse(String(item.id)),
                            },
                          ],
                        )
                      }
                    />
                  )}
              </View>
            ))}
          </Card>
        )}
      </Section>
      <Pager
        page={page}
        size={20}
        total={result.data?.totalItems ?? 0}
        onChange={setPage}
      />
    </Screen>
  );
}
