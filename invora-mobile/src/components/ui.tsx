import { PropsWithChildren, ReactNode } from "react";
import {
  ActivityIndicator,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  StyleProp,
  StyleSheet,
  Text,
  TextInput,
  TextInputProps,
  TextProps,
  View,
  ViewStyle,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { useRouter } from "expo-router";
import { palette, type } from "@/lib/theme";
import { Icon } from "./icon";

export function Screen({
  children,
  scroll = true,
  style,
}: PropsWithChildren<{ scroll?: boolean; style?: StyleProp<ViewStyle> }>) {
  const body = <View style={[s.screen, style]}>{children}</View>;
  return (
    <SafeAreaView style={s.safe} edges={["top", "left", "right", "bottom"]}>
      <KeyboardAvoidingView
        style={{ flex: 1 }}
        behavior={Platform.OS === "ios" ? "padding" : undefined}
      >
        {scroll ? (
          <ScrollView
            keyboardShouldPersistTaps="handled"
            contentContainerStyle={s.scroll}
            showsVerticalScrollIndicator={false}
          >
            {body}
          </ScrollView>
        ) : (
          body
        )}
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}
export function Eyebrow({ children }: PropsWithChildren) {
  return <Text style={s.eyebrow}>{children}</Text>;
}
export function Title({ children }: PropsWithChildren) {
  return (
    <Text accessibilityRole="header" style={s.title}>
      {children}
    </Text>
  );
}
export function Caption({
  children,
  style,
  ...props
}: PropsWithChildren<TextProps>) {
  return (
    <Text style={[s.caption, style]} {...props}>
      {children}
    </Text>
  );
}
export function Card({
  children,
  style,
}: PropsWithChildren<{ style?: StyleProp<ViewStyle> }>) {
  return <View style={[s.card, style]}>{children}</View>;
}
export function Section({
  title,
  action,
  children,
}: PropsWithChildren<{ title: string; action?: ReactNode }>) {
  return (
    <View style={s.section}>
      <View style={s.sectionHead}>
        <Text accessibilityRole="header" style={s.sectionTitle}>
          {title}
        </Text>
        {action}
      </View>
      {children}
    </View>
  );
}
export function PrimaryButton({
  label,
  onPress,
  loading = false,
  disabled = false,
}: {
  label: string;
  onPress: () => void;
  loading?: boolean;
  disabled?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: disabled || loading, busy: loading }}
      disabled={disabled || loading}
      onPress={onPress}
      style={({ pressed }) => [
        s.primary,
        (pressed || disabled || loading) && s.faded,
      ]}
    >
      {loading ? (
        <ActivityIndicator color={palette.paper} />
      ) : (
        <Text style={s.primaryText}>{label}</Text>
      )}
    </Pressable>
  );
}
export function SecondaryButton({
  label,
  onPress,
  danger = false,
  disabled = false,
}: {
  label: string;
  onPress: () => void;
  danger?: boolean;
  disabled?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => [
        s.secondary,
        danger && s.dangerBorder,
        (pressed || disabled) && s.faded,
      ]}
    >
      <Text style={[s.secondaryText, danger && s.dangerText]}>{label}</Text>
    </Pressable>
  );
}
export function Field({
  label,
  style,
  ...props
}: TextInputProps & { label: string }) {
  return (
    <View style={s.field}>
      <Text style={s.label}>{label}</Text>
      <TextInput
        accessibilityLabel={label}
        placeholderTextColor="#7B8B80"
        style={[
          s.input,
          props.multiline && { minHeight: 90, paddingTop: 12 },
          style,
        ]}
        {...props}
      />
    </View>
  );
}
export function Notice({
  children,
  tone = "neutral",
}: PropsWithChildren<{ tone?: "neutral" | "warning" | "danger" }>) {
  return (
    <View
      style={[
        s.notice,
        tone === "warning" && s.warning,
        tone === "danger" && s.danger,
      ]}
    >
      <Text style={[s.noticeText, tone === "danger" && s.dangerText]}>
        {children}
      </Text>
    </View>
  );
}
export function Empty({ title, detail }: { title: string; detail: string }) {
  return (
    <View style={s.empty}>
      <Text style={s.emptyTitle}>{title}</Text>
      <Caption>{detail}</Caption>
    </View>
  );
}
export function Busy() {
  return (
    <View style={s.busy}>
      <ActivityIndicator color={palette.pine} />
      <Caption>Loading your shop…</Caption>
    </View>
  );
}
export function Header({
  title,
  kicker,
  detail,
  back = true,
}: {
  title: string;
  kicker?: string;
  detail?: string;
  back?: boolean;
}) {
  const router = useRouter();
  return (
    <View style={s.header}>
      {back && (
        <Pressable
          accessibilityLabel="Go back"
          accessibilityRole="button"
          style={s.back}
          onPress={() =>
            router.canGoBack() ? router.back() : router.replace("/today")
          }
        >
          <Icon name="back" />
        </Pressable>
      )}
      <View style={{ flex: 1 }}>
        {kicker && <Eyebrow>{kicker}</Eyebrow>}
        <Title>{title}</Title>
        {detail && <Caption>{detail}</Caption>}
      </View>
    </View>
  );
}
export function Chips({
  options,
  value,
  onChange,
}: {
  options: { label: string; value: string }[];
  value: string;
  onChange: (value: string) => void;
}) {
  return (
    <ScrollView
      horizontal
      showsHorizontalScrollIndicator={false}
      contentContainerStyle={s.chips}
    >
      {options.map((item) => (
        <Pressable
          accessibilityRole="button"
          accessibilityState={{ selected: value === item.value }}
          key={item.value}
          onPress={() => onChange(item.value)}
          style={[s.chip, value === item.value && s.chipActive]}
        >
          <Text style={[s.chipText, value === item.value && s.chipTextActive]}>
            {item.label}
          </Text>
        </Pressable>
      ))}
    </ScrollView>
  );
}
export function Pager({
  page,
  size,
  total,
  onChange,
}: {
  page: number;
  size: number;
  total: number;
  onChange: (page: number) => void;
}) {
  return (
    <View style={s.pager}>
      <SecondaryButton
        label="Previous"
        disabled={page <= 1}
        onPress={() => onChange(page - 1)}
      />
      <Caption>
        {page} / {Math.max(1, Math.ceil(total / size))} · {total} records
      </Caption>
      <SecondaryButton
        label="Next"
        disabled={page * size >= total}
        onPress={() => onChange(page + 1)}
      />
    </View>
  );
}
export function ErrorNotice({
  error,
  retry,
}: {
  error: string;
  retry?: () => void;
}) {
  return error ? (
    <View style={{ gap: 8 }}>
      <Notice tone="danger">{error}</Notice>
      {retry && <SecondaryButton label="Try again" onPress={retry} />}
    </View>
  ) : null;
}
export function Access({
  permission,
  children,
}: {
  permission: boolean;
  children: ReactNode;
}) {
  return permission ? (
    <>{children}</>
  ) : (
    <Screen>
      <Header title="Access required" />
      <Notice>Ask the owner to enable access for this section.</Notice>
    </Screen>
  );
}
export const common = StyleSheet.create({
  row: { flexDirection: "row", alignItems: "center", gap: 12 },
  between: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    gap: 12,
  },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  name: {
    fontFamily: type,
    fontSize: 16,
    fontWeight: "700",
    color: palette.ink,
  },
  number: {
    fontFamily: type,
    fontSize: 17,
    fontWeight: "800",
    fontVariant: ["tabular-nums"],
    color: palette.ink,
  },
  item: {
    paddingVertical: 14,
    borderBottomWidth: 1,
    borderBottomColor: palette.line,
    gap: 5,
  },
  link: {
    fontFamily: type,
    fontSize: 14,
    fontWeight: "700",
    color: palette.pine,
  },
  amount: {
    fontFamily: type,
    fontSize: 32,
    fontWeight: "800",
    letterSpacing: -1,
    color: palette.ink,
  },
  label: {
    fontFamily: type,
    fontSize: 12,
    fontWeight: "700",
    color: palette.muted,
  },
  columns: { flexDirection: "row", gap: 12 },
  grow: { flex: 1, minWidth: 0 },
});
const s = StyleSheet.create({
  safe: { flex: 1, backgroundColor: palette.canvas },
  scroll: { flexGrow: 1 },
  screen: {
    flex: 1,
    width: "100%",
    maxWidth: 760,
    alignSelf: "center",
    paddingHorizontal: 20,
    paddingTop: 12,
    paddingBottom: 24,
    gap: 20,
  },
  eyebrow: {
    color: "#486D56",
    fontFamily: type,
    fontSize: 11,
    fontWeight: "800",
    letterSpacing: 1.7,
    marginBottom: 5,
  },
  title: {
    color: palette.ink,
    fontFamily: type,
    fontSize: 30,
    fontWeight: "800",
    letterSpacing: -0.8,
  },
  caption: {
    color: palette.muted,
    fontFamily: type,
    fontSize: 14,
    lineHeight: 21,
  },
  card: {
    backgroundColor: palette.paper,
    borderRadius: 20,
    padding: 17,
    borderWidth: 1,
    borderColor: palette.line,
    gap: 10,
  },
  section: { gap: 10 },
  sectionHead: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    gap: 8,
  },
  sectionTitle: {
    color: palette.ink,
    fontFamily: type,
    fontSize: 18,
    fontWeight: "800",
  },
  primary: {
    minHeight: 54,
    alignItems: "center",
    justifyContent: "center",
    paddingHorizontal: 18,
    borderRadius: 15,
    backgroundColor: palette.pine,
  },
  primaryText: {
    color: palette.paper,
    fontFamily: type,
    fontSize: 16,
    fontWeight: "800",
    textAlign: "center",
  },
  secondary: {
    minHeight: 48,
    alignItems: "center",
    justifyContent: "center",
    paddingHorizontal: 14,
    borderRadius: 13,
    borderWidth: 1,
    borderColor: "#C9D7CE",
    backgroundColor: palette.paper,
  },
  secondaryText: {
    color: palette.pine,
    fontFamily: type,
    fontSize: 14,
    fontWeight: "700",
    textAlign: "center",
  },
  faded: { opacity: 0.5 },
  field: { gap: 7 },
  label: {
    color: palette.ink,
    fontFamily: type,
    fontSize: 14,
    fontWeight: "700",
  },
  input: {
    minHeight: 52,
    paddingHorizontal: 14,
    borderRadius: 14,
    borderWidth: 1,
    borderColor: "#C9D7CE",
    backgroundColor: palette.paper,
    color: palette.ink,
    fontFamily: type,
    fontSize: 16,
  },
  notice: { padding: 14, borderRadius: 14, backgroundColor: palette.pineSoft },
  noticeText: {
    color: "#315B47",
    fontFamily: type,
    fontSize: 14,
    lineHeight: 21,
  },
  warning: { backgroundColor: palette.warningSoft },
  danger: { backgroundColor: palette.dangerSoft },
  dangerBorder: { borderColor: "#E5B5B0" },
  dangerText: { color: palette.danger },
  empty: {
    padding: 24,
    borderRadius: 18,
    borderWidth: 1,
    borderStyle: "dashed",
    borderColor: "#BFCBC2",
    gap: 7,
  },
  emptyTitle: {
    color: palette.ink,
    fontFamily: type,
    fontWeight: "800",
    fontSize: 16,
  },
  busy: {
    minHeight: 170,
    alignItems: "center",
    justifyContent: "center",
    gap: 12,
  },
  header: { flexDirection: "row", gap: 12, alignItems: "center" },
  back: {
    minWidth: 44,
    minHeight: 44,
    borderRadius: 14,
    backgroundColor: palette.paper,
    alignItems: "center",
    justifyContent: "center",
    borderWidth: 1,
    borderColor: palette.line,
  },
  chips: { gap: 8 },
  chip: {
    minHeight: 44,
    paddingHorizontal: 15,
    justifyContent: "center",
    borderRadius: 99,
    borderWidth: 1,
    borderColor: palette.line,
    backgroundColor: palette.paper,
  },
  chipActive: { backgroundColor: palette.pine, borderColor: palette.pine },
  chipText: {
    fontFamily: type,
    fontSize: 14,
    color: palette.pine,
    fontWeight: "700",
  },
  chipTextActive: { color: palette.paper },
  pager: {
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    gap: 8,
  },
});
