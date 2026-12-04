import { File, Paths } from "expo-file-system";
import * as Sharing from "expo-sharing";
import * as Print from "expo-print";
import { Platform } from "react-native";
import { useAuth } from "./auth";
export function useFiles() {
  const { download } = useAuth();
  return async (path: string, name: string, print = false) => {
    const blob = await download(path);
    if (Platform.OS === "web") {
      const url = URL.createObjectURL(blob);
      if (print) {
        window.open(url, "_blank");
      } else {
        const anchor = document.createElement("a");
        anchor.href = url;
        anchor.download = name;
        anchor.click();
      }
      setTimeout(() => URL.revokeObjectURL(url), 60_000);
      return;
    }
    const file = new File(Paths.cache, name.replace(/[^a-zA-Z0-9_.-]/g, "_"));
    if (!file.exists) file.create();
    file.write(new Uint8Array(await blob.arrayBuffer()));
    if (print) await Print.printAsync({ uri: file.uri });
    else if (await Sharing.isAvailableAsync())
      await Sharing.shareAsync(file.uri, {
        mimeType: name.endsWith(".csv") ? "text/csv" : "application/pdf",
        dialogTitle: name,
      });
    else throw new Error("File sharing is unavailable on this device.");
  };
}
