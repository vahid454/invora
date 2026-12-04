import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert, Linking, Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  ErrorNotice,
  Header,
  Notice,
  Pager,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { dateLabel, errorText, money } from "@/lib/format";
import { useData, query } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { Customer, LedgerAccount, Page, Row } from "@/lib/types";
import { canContact } from "@/lib/rules";
export default function CustomerDetail() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { request, branchId, can } = useAuth();
  const files = useFiles();
  const [page, setPage] = useState(1);
  const [error, setError] = useState("");
  const detail = useData<{ party: Customer; balance: string }>(
    "/customers/" + id + "?branchId=" + branchId,
  );
  const account = useData<LedgerAccount>(
    branchId && can("customers.credit.view")
      ? "/lenden/accounts/" + id + "?branchId=" + branchId
      : null,
  );
  const ledger = useData<Page<Row> & { openingBalance: string }>(
    branchId && can("customers.credit.view")
      ? "/customers/" +
          id +
          "/ledger?" +
          query({ branchId, page, pageSize: 20 })
      : null,
  );
  const follow = useData<Page<Row>>(
    "/customers/" + id + "/followups?" + query({ branchId, pageSize: 5 }),
  );
  const customer = detail.data?.party;
  const safe = !!customer && canContact(customer.safetyStatus);
  const balance = Number(account.data?.netBalance ?? detail.data?.balance ?? 0);
  const contact = async (whatsapp: boolean) => {
    setError("");
    try {
      const reminder = await request<{ phone: string; message: string }>(
        "/lenden/accounts/" + id + "/reminder?branchId=" + branchId,
      );
      let phone = reminder.phone.replace(/\D/g, "");
      if (phone.length === 10) phone = "91" + phone;
      await Linking.openURL(
        whatsapp
          ? "https://wa.me/" +
              phone +
              "?text=" +
              encodeURIComponent(reminder.message)
          : "tel:+" + phone,
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  const statement = async () => {
    try {
      await files(
        "/customers/" +
          id +
          "/statement/pdf?" +
          query({ branchId, from: account.data?.originalDate || undefined }),
        "invora-customer-statement.pdf",
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Screen>
      <Header title={customer?.name || "Customer"} kicker="CUSTOMER ACCOUNT" />
      <ErrorNotice error={error || detail.error || account.error} />
      {detail.loading ? (
        <Busy />
      ) : (
        <>
          <Caption>
            {customer?.phone}
            {customer?.alternatePhone ? " / " + customer.alternatePhone : ""}
          </Caption>
          {!!customer?.address && <Caption>{customer.address}</Caption>}
          <Card>
            <Caption>
              {balance >= 0
                ? "Lena hai · customer pays shop"
                : "Dena hai · shop owes customer"}
            </Caption>
            <Text style={common.amount}>{money(Math.abs(balance))}</Text>
            <Caption>
              Original date · {dateLabel(account.data?.originalDate)}
            </Caption>
            <Caption>Promise · {dateLabel(account.data?.promiseDate)}</Caption>
          </Card>
          {!safe && (
            <Notice tone="danger">
              Internally flagged. Calls, messages, reminders and new dealings
              are disabled. Existing money records remain available.
            </Notice>
          )}
          <View style={common.wrap}>
            <SecondaryButton
              label="Receive"
              onPress={() =>
                router.push({
                  pathname: "/lenden-entry",
                  params: {
                    customerId: id,
                    customerName: customer?.name,
                    phone: customer?.phone,
                    direction: "In",
                  },
                })
              }
            />
            <SecondaryButton
              label="Give"
              disabled={!safe}
              onPress={() =>
                router.push({
                  pathname: "/lenden-entry",
                  params: {
                    customerId: id,
                    customerName: customer?.name,
                    phone: customer?.phone,
                    direction: "Out",
                  },
                })
              }
            />
            <SecondaryButton
              label="Promise / note"
              onPress={() =>
                router.push({
                  pathname: "/follow-up",
                  params: { customerId: id, customerName: customer?.name },
                })
              }
            />
            <SecondaryButton
              label="Edit customer"
              onPress={() =>
                router.push({
                  pathname: "/contact-edit",
                  params: { id, kind: "customers" },
                })
              }
            />
          </View>
          <View style={common.wrap}>
            <SecondaryButton
              label="WhatsApp"
              disabled={!safe || balance <= 0}
              onPress={() => void contact(true)}
            />
            <SecondaryButton
              label="Call"
              disabled={!safe || balance <= 0}
              onPress={() => void contact(false)}
            />
            {can("reports.export") && (
              <SecondaryButton
                label="Share statement"
                onPress={() => void statement()}
              />
            )}
          </View>
        </>
      )}
      <Section title="Ledger · oldest first">
        <ErrorNotice error={ledger.error} />
        {ledger.loading ? (
          <Busy />
        ) : (
          <Card>
            <Caption>
              Opening balance · {money(ledger.data?.openingBalance)}
            </Caption>
            {ledger.data?.items.map((entry, index) => {
              const delta = Number(entry.debit) - Number(entry.credit);
              const running =
                Number(ledger.data?.openingBalance || 0) +
                ledger
                  .data!.items.slice(0, index + 1)
                  .reduce((n, e) => n + Number(e.debit) - Number(e.credit), 0);
              return (
                <View key={String(entry.id)} style={common.item}>
                  <View style={common.between}>
                    <Text style={common.name}>{String(entry.kind)}</Text>
                    <Text style={common.number}>
                      {delta >= 0 ? "+" : "−"}
                      {money(Math.abs(delta))}
                    </Text>
                  </View>
                  <Caption>
                    {dateLabel(entry.businessDate)} · {String(entry.note || "")}
                  </Caption>
                  <Caption>Balance after · {money(running)}</Caption>
                </View>
              );
            })}
          </Card>
        )}
        <Pager
          page={page}
          size={20}
          total={ledger.data?.totalItems ?? 0}
          onChange={setPage}
        />
      </Section>
      <Section title="Recent conversations">
        <Card>
          {follow.data?.items.length ? (
            follow.data.items.map((item) => (
              <View key={String(item.id)} style={common.item}>
                <Text style={common.name}>{String(item.kind)}</Text>
                <Caption>{String(item.note)}</Caption>
                <Caption>
                  {dateLabel(item.promiseDate || item.createdAtUtc)}
                </Caption>
              </View>
            ))
          ) : (
            <Caption>No follow-up notes yet.</Caption>
          )}
        </Card>
      </Section>
      {can("business.settings") && (
        <SecondaryButton
          label="Internal customer flag"
          danger
          onPress={() =>
            Alert.alert(
              "Internal safety flag",
              "Select a status. It never erases the ledger.",
              [
                { text: "Cancel", style: "cancel" },
                {
                  text: "Blacklist",
                  onPress: () =>
                    router.push({
                      pathname: "/customer-safety",
                      params: { id, status: "Blocked" },
                    }),
                },
                {
                  text: "Fraud concern",
                  onPress: () =>
                    router.push({
                      pathname: "/customer-safety",
                      params: { id, status: "FraudConcern" },
                    }),
                },
              ],
            )
          }
        />
      )}
    </Screen>
  );
}
