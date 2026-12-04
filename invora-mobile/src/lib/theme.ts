import { Platform } from "react-native";

export const palette = {
  pine: "#123F31",
  pineSoft: "#E6F0E9",
  lime: "#C9DC54",
  canvas: "#F5F6F1",
  paper: "#FFFFFF",
  ink: "#17281F",
  muted: "#65746A",
  line: "#DCE4DD",
  danger: "#A3332A",
  dangerSoft: "#FBE9E6",
  warning: "#865C17",
  warningSoft: "#FFF4D9",
};
export const type = Platform.select({
  ios: "Avenir Next",
  android: "sans-serif",
  default: "system-ui",
});
export const shadow = Platform.select({
  ios: {
    shadowColor: "#102D22",
    shadowOpacity: 0.08,
    shadowRadius: 18,
    shadowOffset: { width: 0, height: 8 },
  },
  android: { elevation: 3 },
  default: { boxShadow: "0 8px 18px rgba(16,45,34,.08)" },
});
