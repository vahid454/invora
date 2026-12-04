import * as LocalAuthentication from "expo-local-authentication";
import * as SecureStore from "expo-secure-store";
import {
  createContext,
  PropsWithChildren,
  useContext,
  useEffect,
  useState,
} from "react";
import { AppState, Modal, Platform } from "react-native";
import { useAuth } from "./auth";
import {
  Caption,
  Busy,
  ErrorNotice,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
} from "@/components/ui";
const Context = createContext<{
  enabled: boolean;
  toggle: () => Promise<void>;
}>({ enabled: false, toggle: async () => {} });
const key = "invora.mobile.biometric.v1";
export function AppLock({ children }: PropsWithChildren) {
  const { session, logout } = useAuth();
  const [enabled, setEnabled] = useState(false);
  const [locked, setLocked] = useState(false);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [lockReady, setLockReady] = useState(Platform.OS === "web");
  useEffect(() => {
    if (Platform.OS === "web") return;
    void SecureStore.getItemAsync(key)
      .then((value) => {
        setEnabled(value === "1");
        setLocked(value === "1");
        setLockReady(true);
      })
      .catch(() => {
        setError(
          "Device lock settings could not be loaded. Sign out and try again.",
        );
        setEnabled(true);
        setLocked(true);
        setLockReady(true);
      });
  }, []);
  useEffect(() => {
    const subscription = AppState.addEventListener("change", (state) => {
      if (enabled && state !== "active") setLocked(true);
    });
    return () => subscription.remove();
  }, [enabled]);
  const authenticate = async () => {
    const supported =
      (await LocalAuthentication.hasHardwareAsync()) &&
      (await LocalAuthentication.isEnrolledAsync());
    if (!supported)
      throw new Error("Set up a device fingerprint or Face ID first.");
    const result = await LocalAuthentication.authenticateAsync({
      promptMessage: "Unlock Invora",
      cancelLabel: "Cancel",
      disableDeviceFallback: false,
    });
    return result.success;
  };
  const toggle = async () => {
    if (Platform.OS === "web")
      throw new Error(
        "Device lock is available in the installed Android / iPhone app.",
      );
    if (!(await authenticate())) throw new Error("Unlock was cancelled.");
    await SecureStore.setItemAsync(key, enabled ? "0" : "1");
    setEnabled(!enabled);
    setLocked(false);
  };
  const unlock = async () => {
    setBusy(true);
    try {
      if (await authenticate()) {
        setLocked(false);
        setError("");
      } else setError("Unlock cancelled. Try again.");
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unlock failed.");
    } finally {
      setBusy(false);
    }
  };
  if (!lockReady) return <Busy />;
  return (
    <Context.Provider value={{ enabled, toggle }}>
      {children}
      <Modal
        visible={!!session && enabled && locked}
        animationType="fade"
        onRequestClose={() => {}}
      >
        <Screen style={{ justifyContent: "center" }}>
          <Header title="Your shop is locked." kicker="INVORA" back={false} />
          <Caption>
            Verify your device identity to view customer and financial records.
          </Caption>
          <ErrorNotice error={error} />
          <PrimaryButton
            label="Unlock Invora"
            loading={busy}
            onPress={() => void unlock()}
          />
          <SecondaryButton
            label="Sign out"
            onPress={() => void logout().catch(() => undefined)}
          />
        </Screen>
      </Modal>
    </Context.Provider>
  );
}
export function useAppLock() {
  return useContext(Context);
}
