import { useLocalSearchParams, useRouter } from "expo-router";
import { useState } from "react";
import { Alert, Pressable, StyleSheet, Text, View } from "react-native";
import {
  Caption,
  Eyebrow,
  Field,
  Notice,
  PrimaryButton,
  Screen,
  Title,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { palette, type } from "@/lib/theme";

export default function FollowUp() {
  const { customerId, customerName } = useLocalSearchParams<{
    customerId: string;
    customerName: string;
  }>();
  const router = useRouter();
  const { request, branchId } = useAuth();
  const [promiseDate, setPromiseDate] = useState("");
  const [note, setNote] = useState("");
  const [saving, setSaving] = useState(false);
  const save = async () => {
    if (!note.trim()) return;
    setSaving(true);
    try {
      await request("/lenden/followups", {
        method: "POST",
        idempotent: true,
        body: {
          branchId,
          customerId,
          kind: promiseDate.trim() ? "Promise" : "Note",
          note: note.trim(),
          promiseDate: promiseDate.trim() || null,
          nextContactDate: promiseDate.trim() || null,
          amount: null,
          saleId: null,
          existingDueId: null,
        },
      });
      Alert.alert(
        "Follow-up saved",
        promiseDate.trim()
          ? "The promise date is saved for collection follow-up."
          : "The customer note is saved.",
        [{ text: "Done", onPress: () => router.back() }],
      );
    } catch (error) {
      Alert.alert(
        "Could not save follow-up",
        error instanceof Error ? error.message : "Use YYYY-MM-DD for the date.",
      );
    } finally {
      setSaving(false);
    }
  };
  return (
    <Screen>
      <View style={styles.head}>
        <View>
          <Eyebrow>COLLECTION FOLLOW-UP</Eyebrow>
          <Title>Promise / note.</Title>
          <Caption>{customerName}</Caption>
        </View>
        <Pressable onPress={() => router.back()}>
          <Text style={styles.link}>Close</Text>
        </Pressable>
      </View>
      <Notice>
        A promise date is optional. Use a note for a call result even if the
        customer does not promise a date.
      </Notice>
      <Field
        label="Promise payment date (optional)"
        value={promiseDate}
        onChangeText={setPromiseDate}
        placeholder="YYYY-MM-DD"
        autoCapitalize="none"
      />
      <Field
        label="Call note"
        value={note}
        onChangeText={setNote}
        placeholder="Customer said they will pay after salary…"
        multiline
        textAlignVertical="top"
        style={styles.note}
      />
      <PrimaryButton
        label="Save follow-up"
        onPress={save}
        loading={saving}
        disabled={!note.trim()}
      />
    </Screen>
  );
}
const styles = StyleSheet.create({
  head: { flexDirection: "row", justifyContent: "space-between" },
  link: {
    color: palette.pine,
    fontFamily: type,
    fontSize: 14,
    fontWeight: "900",
  },
  note: { minHeight: 110, paddingTop: 13 },
});
