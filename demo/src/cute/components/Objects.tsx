import React from "react";
import { door, sans } from "../world";

/**
 * The things on the door, drawn the way the website draws them
 * (macpets-site/src/components/Objects.tsx): masking tape, magnets,
 * label-maker tape, paws and hearts. One stroke weight, no emoji.
 */

/** A strip of masking tape with torn ends. */
export const Tape: React.FC<{ width: number; height: number; style?: React.CSSProperties }> = ({ width, height, style }) => {
  const tooth = height * 0.11;
  const tear = (x: number, dir: 1 | -1) =>
    Array.from({ length: 7 }, (_, i) => `${x + dir * (i % 2 ? tooth : 0)},${(i * height) / 6}`);
  const points = [...tear(0, 1), ...tear(width, -1).reverse()].join(" ");
  return (
    <svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} style={{ position: "absolute", overflow: "visible", ...style }}>
      <polygon points={points} fill={door.tape} />
    </svg>
  );
};

/** A domed magnet: berry or mustard, nothing else. */
export const Magnet: React.FC<{ size: number; color: "berry" | "mustard"; style?: React.CSSProperties }> = ({ size, color, style }) => (
  <div
    style={{
      position: "absolute",
      width: size,
      height: size,
      borderRadius: "50%",
      background: door[color],
      boxShadow: `inset 0 ${-size * 0.12}px 0 rgba(0, 0, 0, 0.14), 0 ${size * 0.08}px ${size * 0.12}px rgba(0, 0, 0, 0.3)`,
      ...style,
    }}
  />
);

/** Raised white capitals on dark tape, ends cut at an angle. */
export const LabelTape: React.FC<{ size: number; children: React.ReactNode; style?: React.CSSProperties }> = ({ size, children, style }) => (
  <div
    style={{
      position: "absolute",
      padding: `${size * 0.42}px ${size * 0.9}px`,
      background: door.bezel,
      color: "#f6f3ec",
      fontFamily: sans,
      fontWeight: 800,
      fontSize: size,
      lineHeight: 1,
      letterSpacing: "0.16em",
      textTransform: "uppercase",
      whiteSpace: "nowrap",
      clipPath: `polygon(${size * 0.3}px 0, 100% 0, calc(100% - ${size * 0.3}px) 100%, 0 100%)`,
      ...style,
    }}
  >
    {children}
  </div>
);

/** The paw: four toes over a pad, on a 24-unit grid with the toes up. */
export const PAW_TOES = [
  { cx: 6.2, cy: 10, rx: 2.3, ry: 2.9 },
  { cx: 17.8, cy: 10, rx: 2.3, ry: 2.9 },
  { cx: 9.6, cy: 5.6, rx: 2.2, ry: 2.8 },
  { cx: 14.4, cy: 5.6, rx: 2.2, ry: 2.8 },
];
/** The pad, drawn from its top centre (12, 11.5) with relative commands. */
export const PAW_PAD =
  "c-3.4 0-6.2 3.4-6.2 6.2 0 2 1.5 3.1 3.4 3.1 1.2 0 1.9-.6 2.8-.6s1.6.6 2.8.6c1.9 0 3.4-1.1 3.4-3.1 0-2.8-2.8-6.2-6.2-6.2Z";

export const Paw: React.FC<{ size: number; color: string; style?: React.CSSProperties }> = ({ size, color, style }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill={color} style={{ display: "block", ...style }}>
    {PAW_TOES.map((t) => (
      <ellipse key={`${t.cx}-${t.cy}`} cx={t.cx} cy={t.cy} rx={t.rx} ry={t.ry} />
    ))}
    <path d={`M12 11.5${PAW_PAD}`} />
  </svg>
);

export const Heart: React.FC<{ size: number; color?: string; style?: React.CSSProperties }> = ({ size, color = door.berry, style }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" style={{ display: "block", ...style }}>
    <path d="M12 20s-7.5-4.6-7.5-10.1A4.3 4.3 0 0 1 12 7.4a4.3 4.3 0 0 1 7.5 2.5C19.5 15.4 12 20 12 20Z" fill={color} />
  </svg>
);

export const DownloadIcon: React.FC<{ size: number }> = ({ size }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2.4} strokeLinecap="round" strokeLinejoin="round">
    <path d="M12 4v10.5M7.5 10.5 12 15l4.5-4.5M5 19.5h14" />
  </svg>
);
