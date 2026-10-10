import React from "react";
import { colors, fontFamily } from "../theme";

/** Small print in the corner: the lines stack upwards from the bottom. */
export const Credits: React.FC<{ lines: string[] }> = ({ lines }) => (
  <div
    style={{
      position: "absolute",
      right: 32,
      bottom: 24,
      fontFamily,
      fontSize: 18,
      lineHeight: 1.45,
      textAlign: "right",
      color: colors.inkSoft,
      opacity: 0.7,
    }}
  >
    {lines.map((line) => (
      <div key={line}>{line}</div>
    ))}
  </div>
);
