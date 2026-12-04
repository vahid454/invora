const fs = require("node:fs");
const path = require("node:path");
const root = path.resolve(__dirname, "..");
const config = JSON.parse(
  fs.readFileSync(path.join(root, "app.json"), "utf8"),
).expo;
for (const file of [
  "src/app/login.tsx",
  "src/app/(tabs)/lenden.tsx",
  "src/app/checkout.tsx",
]) {
  if (!fs.existsSync(path.join(root, file)))
    throw new Error(`Invora application screen missing: ${file}`);
}
const index = fs.readFileSync(path.join(root, "src/app/index.tsx"), "utf8");
if (index.includes("Welcome to Expo") || !index.includes("Redirect"))
  throw new Error("Starter screen detected. Build from invora-mobile.");
if (config.android.package !== "com.vahidmansuri702.invora")
  throw new Error("Android application identity changed.");
console.log(
  `Invora ${config.version}: real application verified; Android identity preserved.`,
);
