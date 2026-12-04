import {
  createContext,
  PropsWithChildren,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
} from "react";
import { useAuth } from "./auth";
import { addDraftItem } from "./rules";
import { Customer, SaleDraftItem } from "./types";
type Draft = {
  items: SaleDraftItem[];
  customer: Customer | null;
  add: (item: SaleDraftItem) => void;
  remove: (key: string) => void;
  setQuantity: (key: string, qty: number) => void;
  setPrice: (key: string, price: number) => void;
  setCustomer: (value: Customer | null) => void;
  clear: () => void;
};
const Context = createContext<Draft | null>(null);
export function SaleDraftProvider({ children }: PropsWithChildren) {
  const { branchId, session } = useAuth();
  const [items, setItems] = useState<SaleDraftItem[]>([]);
  const [customer, setCustomer] = useState<Customer | null>(null);
  const scope = branchId + session?.user.id;
  const lastScope = useRef(scope);
  useEffect(() => {
    if (lastScope.current !== scope) {
      setItems([]);
      setCustomer(null);
      lastScope.current = scope;
    }
  }, [scope]);
  const value = useMemo<Draft>(
    () => ({
      items,
      customer,
      add: (item) => setItems((current) => addDraftItem(current, item)),
      remove: (key) =>
        setItems((current) => current.filter((x) => x.key !== key)),
      setQuantity: (key, qty) =>
        setItems((current) =>
          current.map((x) =>
            x.key === key
              ? {
                  ...x,
                  quantity: Math.max(
                    1,
                    Math.min(x.available, Math.floor(qty) || 1),
                  ),
                }
              : x,
          ),
        ),
      setPrice: (key, price) =>
        setItems((current) =>
          current.map((x) =>
            x.key === key ? { ...x, sellingPrice: price } : x,
          ),
        ),
      setCustomer,
      clear: () => {
        setItems([]);
        setCustomer(null);
      },
    }),
    [items, customer],
  );
  return <Context.Provider value={value}>{children}</Context.Provider>;
}
export function useSaleDraft() {
  const value = useContext(Context);
  if (!value) throw new Error("SaleDraftProvider missing.");
  return value;
}
