import React from "react";
import { ink, lift, text } from "../world";

/**
 * A white information panel printed on the bag, ruled like a
 * nutrition-facts table: a navy header band, a heavy rule under it, and
 * hairline rules between rows (Row).
 */
export const Panel: React.FC<{
  title: string;
  aside?: string;
  titleSize: number;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ title, aside, titleSize, style, children }) => (
  <div
    style={{
      position: "absolute",
      background: ink.white,
      border: `6px solid ${ink.navy}`,
      boxShadow: lift,
      boxSizing: "border-box",
      ...style,
    }}
  >
    <div
      style={{
        display: "flex",
        alignItems: "baseline",
        justifyContent: "space-between",
        padding: `${titleSize * 0.38}px ${titleSize * 0.5}px ${titleSize * 0.3}px`,
        background: ink.navy,
        color: ink.white,
        fontFamily: text,
        fontWeight: 700,
        fontSize: titleSize,
        letterSpacing: "0.03em",
        textTransform: "uppercase",
        lineHeight: 1,
      }}
    >
      <span>{title}</span>
      {aside ? <span style={{ fontSize: titleSize * 0.55, opacity: 0.85 }}>{aside}</span> : null}
    </div>
    <div style={{ height: 10, background: ink.navy, marginTop: 6 }} />
    {children}
  </div>
);

/** One row of a panel, with the hairline rule under it. */
export const Row: React.FC<{ style?: React.CSSProperties; last?: boolean; children: React.ReactNode }> = ({
  style,
  last,
  children,
}) => (
  <div
    style={{
      borderBottom: last ? undefined : `3px solid ${ink.navy}`,
      ...style,
    }}
  >
    {children}
  </div>
);
