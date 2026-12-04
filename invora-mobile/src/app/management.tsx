import { useEffect, useState } from "react";
import { Alert, Text, View } from "react-native";
import {
  Busy,
  Caption,
  Card,
  Chips,
  ErrorNotice,
  Field,
  Header,
  PrimaryButton,
  Screen,
  SecondaryButton,
  Section,
  common,
} from "@/components/ui";
import { useAuth } from "@/lib/auth";
import { useData } from "@/lib/use-data";
import { errorText } from "@/lib/format";
import { MobileUser, Page, Row } from "@/lib/types";
export default function Management() {
  const { request, branches, can } = useAuth();
  const [tab, setTab] = useState("shop");
  const settings = useData<Row>(tab === "shop" ? "/settings" : null);
  const [form, setForm] = useState<Row | null>(null);
  const users = useData<Page<MobileUser>>(
    tab === "team" && can("users.manage") ? "/users?pageSize=100" : null,
  );
  const roles = useData<{ name: string; permissions: string[] }[]>(
    tab === "team" && can("users.manage") ? "/role-templates" : null,
  );
  const audit = useData<Page<Row>>(
    tab === "audit" && can("audit.view") ? "/audit-logs?pageSize=30" : null,
  );
  const [role, setRole] = useState("Trusted counter staff");
  const [name, setName] = useState("");
  const [login, setLogin] = useState("");
  const [password, setPassword] = useState("");
  const [assigned, setAssigned] = useState<string[]>([]);
  const [branchName, setBranchName] = useState("");
  const [code, setCode] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    if (settings.data) queueMicrotask(() => setForm(settings.data));
  }, [settings.data]);
  const run = async (fn: () => Promise<unknown>) => {
    setBusy(true);
    setError("");
    try {
      await fn();
      Alert.alert("Saved", "Shop management changes were saved.");
    } catch (e) {
      setError(errorText(e));
    } finally {
      setBusy(false);
    }
  };
  return (
    <Screen>
      <Header title="Shop management." />
      <Chips
        value={tab}
        onChange={setTab}
        options={[
          { label: "Shop & GST", value: "shop" },
          ...(can("users.manage") ? [{ label: "Team", value: "team" }] : []),
          ...(can("branches.manage")
            ? [{ label: "Branches", value: "branches" }]
            : []),
          ...(can("audit.view")
            ? [{ label: "Audit trail", value: "audit" }]
            : []),
        ]}
      />
      <ErrorNotice
        error={error || settings.error || users.error || audit.error}
      />
      {tab === "shop" &&
        (!form ? (
          <Busy />
        ) : (
          <Card>
            {[
              "legalName",
              "address",
              "phone",
              "email",
              "gstin",
              "stateCode",
              "bankName",
              "accountHolder",
              "accountNumber",
              "ifsc",
              "bankBranch",
              "upiId",
              "declaration",
              "returnPolicy",
            ].map((key) => (
              <Field
                key={key}
                label={key
                  .replace(/([A-Z])/g, " $1")
                  .replace(/^./, (c) => c.toUpperCase())}
                value={String(form[key] ?? "")}
                onChangeText={(value) => setForm({ ...form, [key]: value })}
                multiline={["address", "declaration", "returnPolicy"].includes(
                  key,
                )}
              />
            ))}
            <Caption>GST registration</Caption>
            <Chips
              value={form.gstRegistered ? "yes" : "no"}
              onChange={(v) =>
                setForm({
                  ...form,
                  gstRegistered: v === "yes",
                  compositionDealer:
                    v === "no" ? false : form.compositionDealer,
                })
              }
              options={[
                { label: "GST registered", value: "yes" },
                { label: "Not registered", value: "no" },
              ]}
            />
            <PrimaryButton
              label="Save shop settings"
              loading={busy}
              onPress={() =>
                void run(() =>
                  request("/settings", {
                    method: "PUT",
                    idempotent: true,
                    body: form,
                  }),
                )
              }
            />
          </Card>
        ))}
      {tab === "team" && (
        <>
          <Section title="New staff account">
            <Card>
              <Field label="Full name" value={name} onChangeText={setName} />
              <Field
                label="Login"
                value={login}
                onChangeText={setLogin}
                autoCapitalize="none"
              />
              <Field
                label="Initial password (12+ characters)"
                value={password}
                onChangeText={setPassword}
                secureTextEntry
              />
              <Chips
                value={role}
                onChange={setRole}
                options={(roles.data ?? []).map((x) => ({
                  label: x.name,
                  value: x.name,
                }))}
              />
              <Caption>Allowed branches</Caption>
              <View style={common.wrap}>
                {branches.map((branch) => (
                  <SecondaryButton
                    key={branch.id}
                    label={
                      (assigned.includes(branch.id) ? "✓ " : "") + branch.name
                    }
                    onPress={() =>
                      setAssigned((current) =>
                        current.includes(branch.id)
                          ? current.filter((x) => x !== branch.id)
                          : [...current, branch.id],
                      )
                    }
                  />
                ))}
              </View>
              <PrimaryButton
                label="Create staff account"
                loading={busy}
                disabled={
                  !name || !login || password.length < 12 || !assigned.length
                }
                onPress={() =>
                  void run(async () => {
                    await request("/users", {
                      method: "POST",
                      body: {
                        login,
                        displayName: name,
                        password,
                        permissions:
                          roles.data?.find((x) => x.name === role)
                            ?.permissions ?? [],
                        branchIds: assigned,
                      },
                    });
                    setPassword("");
                    setName("");
                    setLogin("");
                    await users.reload();
                  })
                }
              />
            </Card>
          </Section>
          <Section title="Current team">
            <Card>
              {users.data?.items.map((user) => (
                <View key={user.id} style={common.item}>
                  <Text style={common.name}>{user.displayName}</Text>
                  <Caption>
                    {user.login} ·{" "}
                    {user.isOwner
                      ? "Owner"
                      : user.isActive
                        ? "Active"
                        : "Disabled"}
                  </Caption>
                  {!user.isOwner && (
                    <SecondaryButton
                      danger={user.isActive}
                      label={
                        user.isActive ? "Disable account" : "Enable account"
                      }
                      onPress={() =>
                        void run(async () => {
                          await request("/users/" + user.id + "/access", {
                            method: "PUT",
                            body: {
                              permissions: user.permissions,
                              branchIds: user.branchIds,
                              isActive: !user.isActive,
                            },
                          });
                          await users.reload();
                        })
                      }
                    />
                  )}
                </View>
              ))}
            </Card>
          </Section>
        </>
      )}
      {tab === "branches" && (
        <>
          <Card>
            {branches.map((branch) => (
              <View key={branch.id} style={common.item}>
                <Text style={common.name}>{branch.name}</Text>
                <Caption>{branch.code}</Caption>
              </View>
            ))}
          </Card>
          <Field
            label="New branch name"
            value={branchName}
            onChangeText={setBranchName}
          />
          <Field
            label="Branch code"
            value={code}
            onChangeText={setCode}
            autoCapitalize="characters"
          />
          <PrimaryButton
            label="Create branch"
            loading={busy}
            disabled={!branchName || !code}
            onPress={() =>
              void run(() =>
                request("/branches", {
                  method: "POST",
                  body: { code, name: branchName },
                }),
              )
            }
          />
          <Caption>
            Sign out and back in after creating a branch to refresh your
            authorized branch list.
          </Caption>
        </>
      )}
      {tab === "audit" && (
        <Card>
          {audit.data?.items.map((entry) => (
            <View key={String(entry.id)} style={common.item}>
              <Text style={common.name}>{String(entry.action)}</Text>
              <Caption>{String(entry.createdAtUtc)}</Caption>
              <Caption>Resource · {String(entry.resourceId)}</Caption>
            </View>
          ))}
        </Card>
      )}
    </Screen>
  );
}
