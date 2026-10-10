import React from "react";
import { ink, text } from "../world";

/** Small print on the bag: the lines stack upwards from the bottom corner unless `style` moves them. */
export const Credits: React.FC<{ lines: string[]; style?: React.CSSProperties }> = ({ lines, style }) => (
  <div
    style={{
      position: "absolute",
      right: 32,
      bottom: 26,
      fontFamily: text,
      fontWeight: 600,
      fontSize: 17,
      lineHeight: 1.45,
      textAlign: "right",
      color: ink.navy,
      ...style,
    }}
  >
    {lines.map((line) => (
      <div key={line}>{line}</div>
    ))}
  </div>
);
