import * as Crypto from "expo-crypto";
import { useRouter } from "expo-router";
import { useRef, useState } from "react";
import { Modal, Text, View } from "react-native";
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
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { errorText, money, today } from "@/lib/format";
import { parseMoney, paise } from "@/lib/rules";
import { useSaleDraft } from "@/lib/sale-draft";
import { DocumentView, Row } from "@/lib/types";
const providers = ["BAJAJ", "HDBS", "TVS", "DMI", "HomeCredit", "Chola"];
export default function Checkout() {
  const router = useRouter();
  const { request, branchId } = useAuth();
  const draft = useSaleDraft();
  const [cash, setCash] = useState("");
  const [upi, setUpi] = useState("");
  const [card, setCard] = useState("");
  const [discount, setDiscount] = useState("");
  const [finance, setFinance] = useState("");
  const [down, setDown] = useState("");
  const [reference, setReference] = useState("");
  const [date, setDate] = useState(today());
  const [due, setDue] = useState("");
  const [quote, setQuote] = useState<Row | null>(null);
  const [quotedInput, setQuotedInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [postedDraft, setPostedDraft] = useState(false);
  const [confirmPost, setConfirmPost] = useState(false);
  const pending = useRef<{
    id?: string;
    draftKey: string;
    completeKey: string;
    input: string;
  } | null>(null);
  const input = () => ({
    branchId,
    customerId: draft.customer?.id,
    businessDate: date,
    dueDate: due || null,
    interstate: false,
    items: draft.items.map((x) => ({
      productVariantId: x.productVariantId,
      quantity: x.quantity,
      unitPrice: parseMoney(String(x.sellingPrice), "Selling price", true),
      stockUnitId: x.stockUnitId,
      discount: "0.00",
      taxInclusive: true,
    })),
    payments: [
      { amount: parseMoney(cash, "Cash"), method: 1 },
      { amount: parseMoney(upi, "UPI"), method: 2 },
      { amount: parseMoney(card, "Card"), method: 3 },
    ]
      .filter((x) => paise(x.amount) > 0)
      .map((x) => ({ ...x, reference: "", note: "Mobile checkout" })),
    exchange: null,
    supplyStateCode: null,
    finance: finance
      ? {
          provider: finance,
          reference,
          expectedAmount: "0.00",
          customerDownPayment: down.trim()
            ? parseMoney(down, "Agreed down payment")
            : null,
        }
      : null,
    checkoutDiscount: parseMoney(discount, "Discount"),
  });
  const review = async () => {
    setBusy(true);
    setError("");
    try {
      const body = input();
      const result = await request<Row>("/sales/quote", {
        method: "POST",
        body,
      });
      setQuote(result);
      setQuotedInput(JSON.stringify(body));
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  const post = async () => {
    setBusy(true);
    setError("");
    try {
      const body = input();
      const serialized = JSON.stringify(body);
      if (serialized !== quotedInput)
        throw new Error(
          "Details changed. Review the totals again before posting.",
        );
      if (!pending.current)
        pending.current = {
          draftKey: Crypto.randomUUID(),
          completeKey: Crypto.randomUUID(),
          input: serialized,
        };
      if (pending.current.input !== serialized)
        throw new Error(
          "A draft already exists for this checkout. Retry posting it before changing the sale.",
        );
      if (!pending.current.id) {
        const sale = await request<DocumentView>("/sales", {
          method: "POST",
          idempotencyKey: pending.current.draftKey,
          body,
        });
        pending.current.id = sale.id;
        setPostedDraft(true);
      }
      await request("/sales/" + pending.current.id + "/complete", {
        method: "POST",
        idempotencyKey: pending.current.completeKey,
        body: {},
      });
      const id = pending.current.id;
      draft.clear();
      router.replace({ pathname: "/sale/[id]", params: { id } });
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  let current = "";
  try {
    current = JSON.stringify(input());
  } catch {}
  const reviewed = !!quote && current === quotedInput;
  return (
    <Screen>
      <Header title="Review & settle." kicker="CHECKOUT" />
      <ErrorNotice error={error} />
      <Card>
        <Text style={common.name}>
          {draft.customer?.name ?? "Choose a customer first"}
        </Text>
        {draft.items.map((x) => (
          <View key={x.key} style={common.between}>
            <Caption style={common.grow}>
              {x.quantity} × {x.description}
            </Caption>
            <Text style={common.number}>
              {money(x.quantity * x.sellingPrice)}
            </Text>
          </View>
        ))}
      </Card>
      <View style={common.columns}>
        <View style={common.grow}>
          <Field
            label="Sale date"
            value={date}
            onChangeText={setDate}
            placeholder="YYYY-MM-DD"
          />
        </View>
        <View style={common.grow}>
          <Field
            label="Due date (optional)"
            value={due}
            onChangeText={setDue}
            placeholder="YYYY-MM-DD"
          />
        </View>
      </View>
      <Section title="Payment received now">
        <Field
          label="Cash received"
          value={cash}
          onChangeText={setCash}
          keyboardType="decimal-pad"
          placeholder="0.00"
        />
        <Field
          label="UPI received"
          value={upi}
          onChangeText={setUpi}
          keyboardType="decimal-pad"
          placeholder="0.00"
        />
        <Field
          label="Card received"
          value={card}
          onChangeText={setCard}
          keyboardType="decimal-pad"
          placeholder="0.00"
        />
      </Section>
      <Field
        label="Checkout discount"
        value={discount}
        onChangeText={setDiscount}
        keyboardType="decimal-pad"
        placeholder="0.00"
      />
      <Section title="Finance">
        <Chips
          value={finance}
          onChange={setFinance}
          options={[
            { label: "No finance", value: "" },
            ...providers.map((x) => ({ label: x, value: x })),
          ]}
        />
        {!!finance && (
          <>
            <Field
              label="Agreed down payment before discount"
              value={down}
              onChangeText={setDown}
              keyboardType="decimal-pad"
              placeholder="Leave blank if fully financed"
            />
            <Field
              label="Agreement reference (optional)"
              value={reference}
              onChangeText={setReference}
            />
            <Notice>
              Only the unpaid customer down payment goes into LenDen. The
              financed balance is tagged to {finance}.
            </Notice>
          </>
        )}
      </Section>
      <PrimaryButton
        label="Review exact totals"
        onPress={() => void review()}
        loading={busy}
        disabled={!draft.customer || !draft.items.length || postedDraft}
      />
      {reviewed && (
        <Card>
          <View style={common.between}>
            <Caption>Final total</Caption>
            <Text style={common.amount}>{money(quote?.total)}</Text>
          </View>
          <Caption>
            GST:{" "}
            {money(
              Number(quote?.cgst ?? 0) +
                Number(quote?.sgst ?? 0) +
                Number(quote?.igst ?? 0),
            )}{" "}
            · Received: {money(quote?.received)}
          </Caption>
          {finance && (
            <Caption>Finance provider: {money(quote?.financePending)}</Caption>
          )}
          <Notice tone={Number(quote?.outstanding) > 0 ? "warning" : "neutral"}>
            Customer LenDen due: {money(quote?.outstanding)}. Discount is
            already deducted.
          </Notice>
          <PrimaryButton
            label={postedDraft ? "Retry posting saved draft" : "Post invoice"}
            loading={busy}
            onPress={() => setConfirmPost(true)}
          />
        </Card>
      )}
      <SecondaryButton
        label="Back to basket"
        disabled={postedDraft}
        onPress={() => router.back()}
      />
      <Modal
        visible={confirmPost}
        animationType="slide"
        presentationStyle="pageSheet"
        onRequestClose={() => setConfirmPost(false)}
      >
        <Screen style={{ justifyContent: "center" }}>
          <Header
            title="Post this invoice?"
            kicker="FINAL CONFIRMATION"
            back={false}
          />
          <Notice>
            This records the sale, takes stock out and records the actual
            payments you entered.
          </Notice>
          <PrimaryButton
            label="Post invoice now"
            loading={busy}
            onPress={() => {
              setConfirmPost(false);
              void post();
            }}
          />
          <SecondaryButton
            label="Keep reviewing"
            onPress={() => setConfirmPost(false)}
          />
        </Screen>
      </Modal>
    </Screen>
  );
}
