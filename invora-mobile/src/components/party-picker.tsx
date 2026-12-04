import { useState } from "react";
import { Modal, Pressable, Text, View } from "react-native";
import {
  Caption,
  Card,
  Empty,
  ErrorNotice,
  Field,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
  common,
} from "./ui";
import { useAuth } from "@/lib/auth";
import { useData, useDebounced, query } from "@/lib/use-data";
import { Customer, Page } from "@/lib/types";
import { errorText } from "@/lib/format";
export function PartyPicker({
  selected,
  onSelect,
  kind = "customers",
}: {
  selected: Customer | null;
  onSelect: (party: Customer | null) => void;
  kind?: "customers" | "suppliers";
}) {
  const { request, can } = useAuth();
  const [search, setSearch] = useState("");
  const term = useDebounced(search);
  const [show, setShow] = useState(false);
  const [name, setName] = useState("");
  const [phone, setPhone] = useState("");
  const [alt, setAlt] = useState("");
  const [address, setAddress] = useState("");
  const [gstin, setGstin] = useState("");
  const [state, setState] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const { data, error: searchError } = useData<Page<Customer>>(
    !selected && term.length >= 2
      ? "/" + kind + "?" + query({ search: term, pageSize: 8 })
      : null,
  );
  const create = async () => {
    setBusy(true);
    setError("");
    try {
      const body = {
        name: name.trim(),
        phone,
        alternatePhone: alt,
        address,
        email: "",
        stateCode: state,
        gstin,
        creditLimit: null,
      };
      const id = await request<string>("/" + kind, {
        method: "POST",
        idempotent: true,
        body,
      });
      onSelect({ id, ...body });
      setShow(false);
      setSearch("");
      setName("");
      setPhone("");
      setAlt("");
      setAddress("");
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <View style={{ gap: 10 }}>
      {selected ? (
        <Card>
          <View style={common.between}>
            <View style={common.grow}>
              <Text style={common.name}>{selected.name}</Text>
              <Caption>
                {selected.phone}
                {selected.alternatePhone ? " / " + selected.alternatePhone : ""}
              </Caption>
            </View>
            <SecondaryButton label="Change" onPress={() => onSelect(null)} />
          </View>
          {selected.safetyStatus && selected.safetyStatus !== "Clear" && (
            <ErrorNotice error="Internally flagged. New dealings and reminders are blocked." />
          )}
        </Card>
      ) : (
        <>
          <Field
            label={kind === "customers" ? "Find customer" : "Find supplier"}
            value={search}
            onChangeText={setSearch}
            placeholder="Name or either mobile number"
          />
          <ErrorNotice error={searchError} />
          {data?.items.map((party) => (
            <Pressable
              accessibilityRole="button"
              key={party.id}
              style={common.item}
              onPress={() => {
                onSelect(party);
                setSearch("");
              }}
            >
              <View style={common.between}>
                <View style={common.grow}>
                  <Text style={common.name}>{party.name}</Text>
                  <Caption>{party.phone}</Caption>
                </View>
                <Text style={common.link}>Select</Text>
              </View>
            </Pressable>
          ))}
          {term.length >= 2 && data?.items.length === 0 && (
            <Empty
              title="No matching contact"
              detail="Add the contact here and keep going."
            />
          )}
          {can(
            kind === "customers" ? "customers.manage" : "supplier.manage",
          ) && (
            <SecondaryButton
              label={kind === "customers" ? "+ Add customer" : "+ Add supplier"}
              onPress={() => {
                setName(search);
                setShow(true);
              }}
            />
          )}
        </>
      )}
      <Modal
        visible={show}
        animationType="slide"
        presentationStyle="pageSheet"
        onRequestClose={() => setShow(false)}
      >
        <Screen>
          <Header
            title={kind === "customers" ? "New customer" : "New supplier"}
            back={false}
          />
          <SecondaryButton label="Close" onPress={() => setShow(false)} />
          <ErrorNotice error={error} />
          <Field label="Full name" value={name} onChangeText={setName} />
          <Field
            label="Primary mobile"
            value={phone}
            onChangeText={setPhone}
            keyboardType="phone-pad"
          />
          <Field
            label="Second mobile (optional)"
            value={alt}
            onChangeText={setAlt}
            keyboardType="phone-pad"
          />
          <Field
            label="Address"
            value={address}
            onChangeText={setAddress}
            multiline
          />
          <Field
            label="GSTIN (optional)"
            value={gstin}
            onChangeText={setGstin}
            autoCapitalize="characters"
          />
          <Field
            label="State code (optional)"
            value={state}
            onChangeText={setState}
            placeholder="e.g. 23 for Madhya Pradesh"
            keyboardType="number-pad"
          />
          <PrimaryButton
            label="Save and select"
            loading={busy}
            disabled={!name.trim() || phone.replace(/\D/g, "").length < 7}
            onPress={() => void create()}
          />
        </Screen>
      </Modal>
    </View>
  );
}
