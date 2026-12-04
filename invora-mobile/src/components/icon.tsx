import Svg, { Path, Rect, Circle } from "react-native-svg";
export type IconName =
  | "home"
  | "sell"
  | "stock"
  | "ledger"
  | "more"
  | "scan"
  | "back"
  | "plus"
  | "arrow"
  | "receipt"
  | "truck"
  | "chart"
  | "people"
  | "settings";
const paths: Record<string, string> = {
  home: "M3 10 12 3l9 7v11h-6v-7H9v7H3Z",
  sell: "M3 3h2l3 13h11l2-9H6M9 21h.01M18 21h.01",
  stock: "m3 7 9-4 9 4v10l-9 4-9-4ZM3 7l9 4 9-4M12 11v10",
  ledger: "M5 3h14v18H5ZM9 7h6M9 11h6M9 15h3",
  scan: "M8 3H3v5M16 3h5v5M21 16v5h-5M8 21H3v-5M7 7v10M10 7v10M14 7v10M17 7v10",
  back: "m15 5-7 7 7 7",
  plus: "M12 5v14M5 12h14",
  arrow: "M5 12h14m-6-6 6 6-6 6",
  receipt: "M5 3h14v18l-3-2-4 2-4-2-3 2ZM8 7h8M8 11h8M8 15h4",
  truck: "M2 6h12v12H2ZM14 10h4l4 4v4h-8M5 20h.01M18 20h.01",
  chart: "M4 3v18h17M8 17v-5M13 17V8M18 17V4",
  people:
    "M3 21v-3c0-4 10-4 10 0v3M15 14c4-1 6 1 6 4v3M12 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0M17 3a4 4 0 0 1 0 8",
  settings: "M4 7h16M4 17h16M8 4v6M16 14v6",
};
export function Icon({
  name,
  color = "#123F31",
  size = 22,
}: {
  name: IconName;
  color?: string;
  size?: number;
}) {
  return (
    <Svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke={color}
      strokeWidth={1.8}
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {name === "more" ? (
        <>
          <Rect x={3} y={3} width={6} height={6} rx={1.5} />
          <Rect x={15} y={3} width={6} height={6} rx={1.5} />
          <Rect x={3} y={15} width={6} height={6} rx={1.5} />
          <Circle cx={18} cy={18} r={3} />
        </>
      ) : (
        <Path d={paths[name]} />
      )}
    </Svg>
  );
}
