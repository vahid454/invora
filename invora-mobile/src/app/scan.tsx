import { CameraView, useCameraPermissions } from "expo-camera";
import { useLocalSearchParams, useRouter } from "expo-router";
import { useRef, useState } from "react";
import { Alert, StyleSheet, Text, View } from "react-native";
import {
  Caption,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useSaleDraft } from "@/lib/sale-draft";
import { errorText } from "@/lib/format";
import { Product, StockUnit } from "@/lib/types";
import { palette } from "@/lib/theme";
export default function Scan() {
  const router = useRouter();
  const { intent } = useLocalSearchParams<{ intent?: string }>();
  const { request, branchId } = useAuth();
  const draft = useSaleDraft();
  const [permission, ask] = useCameraPermissions();
  const locked = useRef(false);
  const [busy, setBusy] = useState(false);
  const scan = async ({ data }: { data: string }) => {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    try {
      const match = await request<{
        kind: string;
        unit?: StockUnit;
        productVariantId?: string;
      }>(
        "/inventory/scan?branchId=" +
          branchId +
          "&value=" +
          encodeURIComponent(data),
      );
      if (match.kind === "unit" && match.unit) {
        const unit = match.unit;
        if (intent === "sale") {
          if (unit.status !== "InStock")
            throw new Error(
              "This item is " + unit.status + " and cannot be sold.",
            );
          draft.add({
            key: unit.id,
            stockUnitId: unit.id,
            productVariantId: unit.productVariantId,
            description: unit.description,
            sellingPrice: Number(unit.sellingPrice),
            quantity: 1,
            available: 1,
            identifiers: unit.identifiers,
          });
          router.back();
        } else
          router.replace({
            pathname: "/inventory/[id]",
            params: { id: unit.id },
          });
      } else if (match.productVariantId) {
        if (intent === "sale") {
          const product = await request<Product>(
            "/products/" + match.productVariantId,
          );
          if (product.serialized)
            throw new Error(
              "Scan the individual phone IMEI or item label. A model label cannot choose a unique phone.",
            );
          const available = await request<Record<string, number>>(
            "/inventory/quantity-availability?branchId=" +
              branchId +
              "&ids=" +
              product.id,
          );
          if (!available[product.id])
            throw new Error("This item is out of stock.");
          draft.add({
            key: product.id,
            stockUnitId: null,
            productVariantId: product.id,
            description: product.name,
            sellingPrice: Number(product.sellingPrice),
            quantity: 1,
            available: available[product.id],
            identifiers: [],
          });
          router.back();
        } else
          router.replace({
            pathname: "/product-edit",
            params: { id: match.productVariantId },
          });
      } else throw new Error("No matching stock found.");
    } catch (e) {
      Alert.alert("Scan could not be used", errorText(e), [
        {
          text: "Scan again",
          onPress: () => {
            locked.current = false;
            setBusy(false);
          },
        },
        { text: "Close", onPress: () => router.back() },
      ]);
    }
  };
  if (!permission?.granted)
    return (
      <Screen>
        <Header title="Scan your stock" />
        <Caption>
          Camera access lets you scan item labels and IMEI barcodes. It is used
          only while this screen is open.
        </Caption>
        <PrimaryButton label="Allow camera" onPress={() => void ask()} />
        <SecondaryButton label="Back to search" onPress={() => router.back()} />
      </Screen>
    );
  return (
    <View style={{ flex: 1, backgroundColor: "#123F31" }}>
      <CameraView
        style={StyleSheet.absoluteFill}
        barcodeScannerSettings={{
          barcodeTypes: ["qr", "code128", "code39", "ean13", "ean8"],
        }}
        onBarcodeScanned={busy ? undefined : scan}
      />
      <View
        style={{ position: "absolute", top: 60, left: 24, right: 24, gap: 20 }}
      >
        <SecondaryButton label="Close scanner" onPress={() => router.back()} />
        <Text
          style={{
            color: "white",
            fontSize: 20,
            fontWeight: "800",
            textAlign: "center",
          }}
        >
          {busy ? "Finding item…" : "Scan QR / IMEI barcode / serial"}
        </Text>
      </View>
      <View
        pointerEvents="none"
        style={{
          position: "absolute",
          top: "38%",
          left: "12%",
          right: "12%",
          height: 210,
          borderWidth: 2,
          borderColor: palette.lime,
          borderRadius: 24,
        }}
      />
    </View>
  );
}
