import { useFocusEffect } from "expo-router";
import { useCallback, useEffect, useRef, useState } from "react";
import { useAuth } from "./auth";
import { errorText } from "./format";
export function useData<T>(path: string | null) {
  const { request } = useAuth();
  const [data, setData] = useState<T | null>(null);
  const [loading, setLoading] = useState(!!path);
  const [error, setError] = useState("");
  const revision = useRef(0);
  const reload = useCallback(async () => {
    const turn = ++revision.current;
    if (!path) {
      setLoading(false);
      setData(null);
      return;
    }
    setLoading(true);
    setError("");
    try {
      const result = await request<T>(path);
      if (turn === revision.current) setData(result);
    } catch (e) {
      if (turn === revision.current) setError(errorText(e));
    } finally {
      if (turn === revision.current) setLoading(false);
    }
  }, [path, request]);
  useFocusEffect(
    useCallback(() => {
      void reload();
      return () => {
        revision.current++;
      };
    }, [reload]),
  );
  return { data, loading, error, reload };
}
export function useDebounced<T>(value: T, delay = 300) {
  const [result, setResult] = useState(value);
  useEffect(() => {
    const timer = setTimeout(() => setResult(value), delay);
    return () => clearTimeout(timer);
  }, [value, delay]);
  return result;
}
export function query(values: Record<string, unknown>) {
  return Object.entries(values)
    .filter(([, v]) => v !== undefined && v !== null && v !== "")
    .map(
      ([k, v]) => encodeURIComponent(k) + "=" + encodeURIComponent(String(v)),
    )
    .join("&");
}
