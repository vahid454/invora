import * as Crypto from "expo-crypto";
import * as SecureStore from "expo-secure-store";
import {
  createContext,
  PropsWithChildren,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { Platform } from "react-native";
import { normalizeServer } from "./rules";
import { Branch, MobileSession } from "./types";

const sessionKey = "invora.mobile.session.v2";
const serverKey = "invora.mobile.server.v1";
const branchKey = "invora.mobile.branch.v1";
// Browser preview keeps credentials in memory; native credentials live in Keychain / Keystore.
const previewStore = new Map<string, string>();
const store = {
  get: (key: string) =>
    Platform.OS === "web"
      ? Promise.resolve(previewStore.get(key) ?? null)
      : SecureStore.getItemAsync(key),
  set: (key: string, value: string) =>
    Platform.OS === "web"
      ? Promise.resolve(void previewStore.set(key, value))
      : SecureStore.setItemAsync(key, value),
  remove: (key: string) =>
    Platform.OS === "web"
      ? Promise.resolve(void previewStore.delete(key))
      : SecureStore.deleteItemAsync(key),
};
export type RequestOptions = Omit<RequestInit, "headers" | "body"> & {
  body?: unknown;
  idempotent?: boolean;
  idempotencyKey?: string;
};
type AuthValue = {
  ready: boolean;
  session: MobileSession | null;
  branches: Branch[];
  branchId: string;
  baseUrl: string;
  startupError: string;
  can: (permission: string) => boolean;
  selectBranch: (id: string) => Promise<void>;
  configure: (url: string) => Promise<void>;
  login: (login: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
  request: <T>(path: string, options?: RequestOptions) => Promise<T>;
  download: (path: string) => Promise<Blob>;
  reconnect: () => Promise<void>;
};
const Context = createContext<AuthValue | null>(null);
export class ApiError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}
async function responseError(response: Response) {
  try {
    const body = await response.json();
    return body.errors
      ? Object.values(body.errors).flat().join("\n")
      : body.detail || body.title || "The request failed.";
  } catch {
    return (
      "The shop server could not complete this request (" +
      response.status +
      ")."
    );
  }
}
async function send(url: string, options: RequestInit) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 25_000);
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } catch {
    throw new Error(
      "Cannot reach the shop server. Check your internet / shop Wi-Fi and server address, then retry.",
    );
  } finally {
    clearTimeout(timeout);
  }
}
export function AuthProvider({ children }: PropsWithChildren) {
  const [session, setSession] = useState<MobileSession | null>(null);
  const [branches, setBranches] = useState<Branch[]>([]);
  const [branchId, setBranchId] = useState("");
  const [ready, setReady] = useState(false);
  const [startupError, setStartupError] = useState("");
  const [baseUrl, setBaseUrl] = useState(
    process.env.EXPO_PUBLIC_INVORA_API_URL?.replace(/\/$/, "") ?? "",
  );
  const sessionRef = useRef<MobileSession | null>(null);
  const refreshTask = useRef<Promise<MobileSession | null> | null>(null);
  const commit = useCallback(async (next: MobileSession | null) => {
    // Persist the rotated credential before advertising the new session.
    if (next) await store.set(sessionKey, JSON.stringify(next));
    else await store.remove(sessionKey);
    sessionRef.current = next;
    setSession(next);
  }, []);
  const refresh = useCallback(async () => {
    if (refreshTask.current) return refreshTask.current;
    const current = sessionRef.current;
    if (!current) return null;
    const task = (async () => {
      const response = await send(baseUrl + "/api/v1/auth/mobile/refresh", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ refreshToken: current.refreshToken }),
      });
      if (!response.ok) {
        if (response.status === 401 || response.status === 403)
          await commit(null);
        throw new ApiError(response.status, await responseError(response));
      }
      const next = (await response.json()) as MobileSession;
      if (sessionRef.current?.refreshToken !== current.refreshToken)
        return sessionRef.current;
      await commit(next);
      return next;
    })();
    refreshTask.current = task;
    try {
      return await task;
    } finally {
      refreshTask.current = null;
    }
  }, [baseUrl, commit]);
  const authorized = useCallback(
    async (path: string, options: RequestOptions = {}) => {
      if (!baseUrl)
        throw new Error("Connect this phone to your shop server first.");
      const { body, idempotent, idempotencyKey, ...init } = options;
      const mutation =
        idempotent && !idempotencyKey
          ? "invora.pending." +
            (await Crypto.digestStringAsync(
              Crypto.CryptoDigestAlgorithm.SHA256,
              baseUrl +
                sessionRef.current?.user.id +
                path +
                (init.method ?? "GET") +
                JSON.stringify(body),
            ))
          : undefined;
      const key =
        idempotencyKey ??
        (mutation
          ? ((await store.get(mutation)) ?? Crypto.randomUUID())
          : undefined);
      if (mutation && key) await store.set(mutation, key);
      const execute = (token?: string) =>
        send(baseUrl + "/api/v1" + path, {
          ...init,
          headers: {
            Accept: "*/*",
            ...(body !== undefined
              ? { "Content-Type": "application/json" }
              : {}),
            ...(token ? { Authorization: "Bearer " + token } : {}),
            ...(key ? { "Idempotency-Key": key } : {}),
          },
          body: body === undefined ? undefined : JSON.stringify(body),
        });
      const current = sessionRef.current;
      let response = await execute(current?.accessToken);
      if (response.status === 401 && current?.refreshToken) {
        // Another request may already have rotated this session.
        const next =
          sessionRef.current?.accessToken !== current.accessToken
            ? sessionRef.current
            : await refresh();
        if (next) response = await execute(next.accessToken);
      }
      if (!response.ok) {
        if (
          mutation &&
          response.status >= 400 &&
          response.status < 500 &&
          response.status !== 408 &&
          response.status !== 429
        )
          await store.remove(mutation);
        throw new ApiError(response.status, await responseError(response));
      }
      if (mutation) await store.remove(mutation);
      return response;
    },
    [baseUrl, refresh],
  );
  const request = useCallback(
    async <T,>(path: string, options: RequestOptions = {}): Promise<T> => {
      const response = await authorized(path, options);
      if (response.status === 204) return undefined as T;
      return response.json();
    },
    [authorized],
  );
  const download = useCallback(
    async (path: string) => (await authorized(path)).blob(),
    [authorized],
  );
  const loadBranches = useCallback(async () => {
    const available = (await request<Branch[]>("/branches")).filter(
      (x) => x.isActive,
    );
    setBranches(available);
    const saved = await store.get(branchKey);
    const selected =
      available.find((x) => x.id === saved)?.id ?? available[0]?.id ?? "";
    setBranchId(selected);
    if (selected) await store.set(branchKey, selected);
    setStartupError("");
  }, [request]);
  const initialized = useRef(false);
  useEffect(() => {
    if (initialized.current) return;
    initialized.current = true;
    void (async () => {
      try {
        const savedUrl = await store.get(serverKey);
        if (savedUrl) setBaseUrl(savedUrl);
        const saved = await store.get(sessionKey);
        if (saved) {
          const parsed = JSON.parse(saved) as MobileSession;
          sessionRef.current = parsed;
          setSession(parsed);
        }
      } catch {
        setStartupError(
          "Saved sign-in could not be loaded. Please sign in again.",
        );
      } finally {
        setReady(true);
      }
    })();
  }, []);
  useEffect(() => {
    if (!ready || !session || !baseUrl) return;
    queueMicrotask(
      () =>
        void loadBranches().catch((error) =>
          setStartupError(
            error instanceof Error ? error.message : "Reconnect to the server.",
          ),
        ),
    );
  }, [ready, session?.user.id, baseUrl, loadBranches]); // eslint-disable-line react-hooks/exhaustive-deps
  const configure = useCallback(
    async (url: string) => {
      const normalized = normalizeServer(url);
      if (sessionRef.current && normalized !== baseUrl)
        throw new Error("Sign out before changing the shop server.");
      await store.set(serverKey, normalized);
      setBaseUrl(normalized);
      setStartupError("");
    },
    [baseUrl],
  );
  const login = useCallback(
    async (loginName: string, password: string) => {
      if (!baseUrl) throw new Error("Enter your shop server address first.");
      const response = await send(baseUrl + "/api/v1/auth/mobile/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ login: loginName, password }),
      });
      if (!response.ok)
        throw new ApiError(response.status, await responseError(response));
      await commit(await response.json());
      setStartupError("");
    },
    [baseUrl, commit],
  );
  const logout = useCallback(async () => {
    const current = sessionRef.current;
    await commit(null);
    setBranches([]);
    setBranchId("");
    try {
      if (current)
        await send(baseUrl + "/api/v1/auth/mobile/logout", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ refreshToken: current.refreshToken }),
        });
    } finally {
      /* Session was removed before the network operation. */
    }
  }, [baseUrl, commit]);
  const selectBranch = useCallback(
    async (id: string) => {
      if (!branches.some((x) => x.id === id)) return;
      await store.set(branchKey, id);
      setBranchId(id);
    },
    [branches],
  );
  const value = useMemo<AuthValue>(
    () => ({
      ready,
      session,
      branches,
      branchId,
      baseUrl,
      startupError,
      configure,
      login,
      logout,
      request,
      download,
      selectBranch,
      reconnect: loadBranches,
      can: (permission) =>
        !!session &&
        (session.user.isOwner || session.user.permissions.includes(permission)),
    }),
    [
      ready,
      session,
      branches,
      branchId,
      baseUrl,
      startupError,
      configure,
      login,
      logout,
      request,
      download,
      selectBranch,
      loadBranches,
    ],
  );
  return <Context.Provider value={value}>{children}</Context.Provider>;
}
export function useAuth() {
  const value = useContext(Context);
  if (!value) throw new Error("AuthProvider is missing.");
  return value;
}
