import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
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
import { dateLabel, errorText, money } from "@/lib/format";
import { query, useData } from "@/lib/use-data";
import { useFiles } from "@/lib/files";
import { Row, StockUnit, Page } from "@/lib/types";
type Detail = {
  unit: StockUnit;
  current: {
    ram: string;
    storage: string;
    color: string;
    condition: string;
    batteryHealth: number | null;
    notes: string;
  };
  revision: string;
  canEdit: boolean;
  history: Row[];
};
export default function Item() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const { request, branchId, can } = useAuth();
  const files = useFiles();
  const result = useData<Detail>(
    branchId ? "/inventory/" + id + "/details?branchId=" + branchId : null,
  );
  const history = useData<Page<Row>>(
    branchId
      ? "/inventory/movements?" + query({ branchId, unitId: id, pageSize: 20 })
      : null,
  );
  const [edit, setEdit] = useState<Detail["current"] | null>(null);
  const [reason, setReason] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [size, setSize] = useState("50x30");
  const unit = result.data?.unit;
  const save = async () => {
    if (!edit || !result.data) return;
    setBusy(true);
    try {
      await request("/inventory/" + id + "/corrections", {
        method: "POST",
        idempotent: true,
        body: { branchId, revision: result.data.revision, ...edit, reason },
      });
      setEdit(null);
      setReason("");
      await result.reload();
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  const label = async () => {
    try {
      await files(
        "/inventory/labels/pdf?" +
          query({ branchId, kind: "unit", ids: id, size, copies: 1 }),
        "invora-item-label.pdf",
      );
    } catch (e) {
      setError(errorText(e));
    }
  };
  return (
    <Screen>
      <Header
        title={unit?.description || "Item details"}
        kicker="INDIVIDUAL STOCK"
      />
      <ErrorNotice error={error || result.error} />
      {result.loading ? (
        <Busy />
      ) : (
        unit && (
          <>
            <Card>
              <Text style={common.name}>{unit.status}</Text>
              <Text style={common.amount}>{money(unit.sellingPrice)}</Text>
              <Caption>Received · {dateLabel(unit.receivedAtUtc)}</Caption>
              {can("inventory.cost.view") && (
                <Caption>
                  Purchase value · {money(unit.purchaseValue ?? unit.cost)}
                </Caption>
              )}
              {unit.identifiers.map((x) => (
                <Text style={common.name} key={x}>
                  {x}
                </Text>
              ))}
            </Card>
            <Section title="Model details">
              <Card>
                <Caption>
                  RAM / ROM · {result.data?.current.ram || "—"} /{" "}
                  {result.data?.current.storage || "—"}
                </Caption>
                <Caption>Colour · {result.data?.current.color || "—"}</Caption>
                <Caption>Condition · {result.data?.current.condition}</Caption>
                <Caption>{result.data?.current.notes}</Caption>
                {result.data?.canEdit && (
                  <SecondaryButton
                    label="Correct device details"
                    onPress={() => setEdit({ ...result.data!.current })}
                  />
                )}
              </Card>
            </Section>
            {edit && (
              <Card>
                <Field
                  label="RAM"
                  value={edit.ram}
                  onChangeText={(ram) => setEdit({ ...edit, ram })}
                />
                <Field
                  label="ROM / storage"
                  value={edit.storage}
                  onChangeText={(storage) => setEdit({ ...edit, storage })}
                />
                <Field
                  label="Colour"
                  value={edit.color}
                  onChangeText={(color) => setEdit({ ...edit, color })}
                />
                <Field
                  label="Notes"
                  value={edit.notes}
                  onChangeText={(notes) => setEdit({ ...edit, notes })}
                  multiline
                />
                <Field
                  label="Correction reason *"
                  value={reason}
                  onChangeText={setReason}
                />
                <Notice>
                  Corrections are audited. Invoice snapshots and physical IMEI /
                  serial identities stay protected.
                </Notice>
                <PrimaryButton
                  label="Save audited correction"
                  loading={busy}
                  disabled={!reason.trim()}
                  onPress={() => void save()}
                />
                <SecondaryButton
                  label="Cancel edit"
                  onPress={() => setEdit(null)}
                />
              </Card>
            )}
            <Section title="QR sticker">
              <Chips
                value={size}
                onChange={setSize}
                options={["50x30", "60x40", "70x50"].map((x) => ({
                  label: x + " mm",
                  value: x,
                }))}
              />
              <SecondaryButton
                label="Download / share item label"
                onPress={() => void label()}
              />
            </Section>
            <SecondaryButton
              label="Edit catalog prices / billing details"
              onPress={() =>
                router.push({
                  pathname: "/product-edit",
                  params: { id: unit.productVariantId },
                })
              }
            />
          </>
        )
      )}
      <Section title="Stock movement history">
        <ErrorNotice error={history.error} />
        <Card>
          {history.data?.items.map((entry, index) => (
            <View key={String(entry.id ?? index)} style={common.item}>
              <Text style={common.name}>
                {String(entry.kind || entry.type || entry.source || "Movement")}
              </Text>
              <Caption>
                {dateLabel(entry.businessDate || entry.createdAtUtc)} · Quantity{" "}
                {String(entry.quantity ?? "")}
              </Caption>
              <Caption>{String(entry.note || "")}</Caption>
            </View>
          ))}
        </Card>
      </Section>
    </Screen>
  );
}
