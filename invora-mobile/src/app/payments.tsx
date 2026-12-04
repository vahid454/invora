import { useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { Alert, Text, View } from "react-native";
import {
  Access,
  Busy,
  Caption,
  Card,
  Chips,
  ErrorNotice,
  Field,
  Header,
  Notice,
  Pager,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { PartyPicker } from "@/components/party-picker";
import { useAuth } from "@/lib/auth";
import { dateLabel, errorText, money, today } from "@/lib/format";
import { parseMoney } from "@/lib/rules";
import { useData, query } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { Customer, Page, Row } from "@/lib/types";
export default function Payments() {
  const params = useLocalSearchParams<{
    customerId?: string;
    invoiceId?: string;
    kind?: string;
    partyId?: string;
  }>();
  const { request, branchId, can } = useAuth();
  const files = useFiles();
  const [kind, setKind] = useState(
    params.kind === "suppliers" ? "suppliers" : "customers",
  );
  const [party, setParty] = useState<Customer | null>(null);
  const [ignorePrefill, setIgnorePrefill] = useState(false);
  const [amount, setAmount] = useState("");
  const [method, setMethod] = useState("1");
  const [refund, setRefund] = useState("normal");
  const [date, setDate] = useState(today());
  const [note, setNote] = useState("");
  const [reference, setReference] = useState("");
  const [target, setTarget] = useState(params.invoiceId || "auto");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [page, setPage] = useState(1);
  const prefill = useData<{ party: Customer }>(
    !ignorePrefill && (params.customerId || params.partyId)
      ? "/" +
          kind +
          "/" +
          (params.customerId || params.partyId) +
          "?branchId=" +
          branchId
      : null,
  );
  const selected =
    party ?? (!ignorePrefill ? (prefill.data?.party ?? null) : null);
  const options = useData<{
    availableCredit: string;
    documents: (Row & {
      id: string;
      kind: string;
      number: string;
      outstanding: string;
    })[];
  }>(
    selected
      ? "/payments/options?" + query({ branchId, partyId: selected.id })
      : null,
  );
  const history = useData<Page<Row>>(
    branchId
      ? "/payments?" +
          query({ branchId, page, pageSize: 20, partyId: selected?.id })
      : null,
  );
  const save = async () => {
    setBusy(true);
    setError("");
    try {
      if (!selected) throw new Error("Choose a contact.");
      const chosen = options.data?.documents.find((x) => x.id === target);
      const body = {
        branchId,
        partyId: selected.id,
        amount: parseMoney(amount, "Payment", true),
        method: Number(method),
        businessDate: date,
        reference,
        note,
        allocations: [],
        refund: refund === "refund",
        autoAllocate: refund !== "refund" && target === "auto",
        invoiceId:
          refund !== "refund" && chosen && chosen.kind !== "existing-due"
            ? chosen.id
            : null,
        existingDueId:
          refund !== "refund" && chosen?.kind === "existing-due"
            ? chosen.id
            : null,
      };
      const id = await request<string>("/payments", {
        method: "POST",
        idempotent: true,
        body,
      });
      setAmount("");
      await history.reload();
      await options.reload();
      Alert.alert(
        "Payment recorded",
        "The server saved the actual movement and allocation.",
        [
          { text: "Done" },
          {
            text: "Share receipt",
            onPress: () =>
              void files(
                "/payments/" + id + "/receipt/pdf",
                "invora-payment-receipt.pdf",
              ).catch((e) => setError(errorText(e))),
          },
        ],
      );
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  const reverse = async (id: string) => {
    try {
      await request("/payments/" + id + "/reverse", {
        method: "POST",
        idempotent: true,
        body: { reason: "Mistaken entry corrected from mobile" },
      });
      await history.reload();
      await options.reload();
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Access permission={can("payments.view")}>
      <Screen>
        <Header title="Payments." kicker="ACTUAL MONEY MOVEMENTS" />
        <ErrorNotice error={error || history.error} />
        {can("payments.create") && (
          <Section title="Record payment">
            <Chips
              value={kind}
              onChange={(v) => {
                setKind(v);
                setParty(null);
                setIgnorePrefill(true);
                setTarget("auto");
              }}
              options={[
                { label: "Customer", value: "customers" },
                { label: "Supplier", value: "suppliers" },
              ]}
            />
            <PartyPicker
              kind={kind as "customers" | "suppliers"}
              selected={selected}
              onSelect={(p) => {
                setParty(p);
                setIgnorePrefill(true);
                setTarget("auto");
              }}
            />
            <Chips
              value={refund}
              onChange={setRefund}
              options={[
                {
                  label:
                    kind === "customers" ? "Receive payment" : "Pay supplier",
                  value: "normal",
                },
                {
                  label:
                    kind === "customers"
                      ? "Refund to customer"
                      : "Receive supplier refund",
                  value: "refund",
                },
              ]}
            />
            {selected && (
              <>
                <Caption>
                  Available account credit ·{" "}
                  {money(options.data?.availableCredit)}
                </Caption>
                <ErrorNotice error={options.error} />
                {refund !== "refund" && (
                  <>
                    <Caption>Apply to</Caption>
                    <Chips
                      value={target}
                      onChange={setTarget}
                      options={[
                        { label: "Oldest dues automatically", value: "auto" },
                        { label: "On account / advance", value: "none" },
                        ...(options.data?.documents ?? []).map((x) => ({
                          label: x.number + " · " + money(x.outstanding),
                          value: x.id,
                        })),
                      ]}
                    />
                    <Notice>
                      Enter any actual amount. An invoice allocation is capped
                      at its remaining due; any excess stays as account credit.
                    </Notice>
                  </>
                )}
              </>
            )}
            <Field
              label="Actual amount"
              value={amount}
              onChangeText={setAmount}
              keyboardType="decimal-pad"
            />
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
            <Field
              label="Payment date"
              value={date}
              onChangeText={setDate}
              placeholder="YYYY-MM-DD"
            />
            <Field
              label="Reference (optional)"
              value={reference}
              onChangeText={setReference}
            />
            <Field
              label="Note (optional)"
              value={note}
              onChangeText={setNote}
            />
            <PrimaryButton
              label="Record actual payment"
              loading={busy}
              disabled={!selected || !amount}
              onPress={() => void save()}
            />
          </Section>
        )}
        <Section title="Payment history">
          {history.loading ? (
            <Busy />
          ) : (
            <Card>
              {history.data?.items.map((item) => (
                <View key={String(item.id)} style={common.item}>
                  <View style={common.between}>
                    <Text style={[common.name, common.grow]}>
                      {String(item.partyName)}
                    </Text>
                    <Text style={common.number}>{money(item.amount)}</Text>
                  </View>
                  <Caption>
                    {item.direction === "Out" ? "Paid out" : "Received"} ·{" "}
                    {dateLabel(item.businessDate)} ·{" "}
                    {
                      ["", "Cash", "UPI", "Card", "Bank", "Cheque", "Other"][
                        Number(item.method)
                      ]
                    }
                  </Caption>
                  <Caption>
                    {String(item.note || "")}
                    {item.reversed ? " · REVERSED" : ""}
                  </Caption>
                  <View style={common.wrap}>
                    <SecondaryButton
                      label="Receipt"
                      onPress={() =>
                        void files(
                          "/payments/" + item.id + "/receipt/pdf",
                          "invora-payment-receipt.pdf",
                        ).catch((e) => setError(errorText(e)))
                      }
                    />
                    {can("payments.reverse") &&
                      !item.reversed &&
                      !item.reversesPaymentId && (
                        <SecondaryButton
                          label="Reverse mistake"
                          danger
                          onPress={() =>
                            Alert.alert(
                              "Reverse this payment?",
                              "A reversal entry is added. The original stays in the audit trail.",
                              [
                                { text: "Cancel", style: "cancel" },
                                {
                                  text: "Reverse",
                                  style: "destructive",
                                  onPress: () => void reverse(String(item.id)),
                                },
                              ],
                            )
                          }
                        />
                      )}
                  </View>
                </View>
              ))}
            </Card>
          )}
          <Pager
            page={page}
            size={20}
            total={history.data?.totalItems ?? 0}
            onChange={setPage}
          />
        </Section>
      </Screen>
    </Access>
  );
}
