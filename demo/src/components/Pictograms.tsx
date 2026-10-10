import React from "react";
import { ink } from "../world";

/**
 * The bag's line-art pictograms: navy strokes of one weight on a 64-unit
 * grid, like the serving icons on a pack.
 */
const Glyph: React.FC<{ size: number; children: React.ReactNode }> = ({ size, children }) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 64 64"
    fill="none"
    stroke={ink.navy}
    strokeWidth={4.5}
    strokeLinecap="round"
    strokeLinejoin="round"
    style={{ display: "block", flexShrink: 0 }}
  >
    {children}
  </svg>
);

/** A hand coming down over the light sensor beside the camera. */
export const SensorGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <path d="M6 62 V31 Q6 27 10 27 H54 Q58 27 58 31 V62" />
    <path d="M6 35 H58" />
    <circle cx={26} cy={31} r={1.6} fill={ink.navy} stroke="none" />
    <circle cx={36} cy={31} r={1.6} fill={ink.navy} stroke="none" />
    <path d="M27 2 V13 Q27 23 35.5 23 Q44 23 44 13 V2" />
    <path d="M33 13 V19 M38.5 13 V19" />
  </Glyph>
);

/** Mochi's face, eyes shut, with a heart: the purr. */
export const PurrGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <path d="M10 58 Q8 45 12 37 L10 19 L22 28 Q28 26 34 28 L46 19 L44 37 Q48 45 46 58 Z" />
    <path d="M18 44 Q21 41 24 44 M32 44 Q35 41 38 44 M25 50 Q28 53 31 50" />
    <path d="M54 22 C47.5 17.5 47.5 10 51.5 10 C53 10 54 11.5 54 12.5 C54 11.5 55 10 56.5 10 C60.5 10 60.5 17.5 54 22 Z" />
  </Glyph>
);

/** A level bar filling, an arrow climbing: XP. */
export const XPGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <rect x={6} y={40} width={52} height={14} rx={3} />
    <path d="M9 43 H34 V51 H9 Z" fill={ink.navy} />
    <path d="M46 32 V8 M38 16 L46 8 L54 16" />
  </Glyph>
);

/** Happy: a heart. */
export const HeartGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <path d="M32 54 C14 42 8 32 8 23 C8 15 14 10 21 10 C26 10 30 13 32 17 C34 13 38 10 43 10 C50 10 56 15 56 23 C56 32 50 42 32 54 Z" />
  </Glyph>
);

/** Gloomy: a rain cloud. */
export const CloudGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <path d="M18 40 Q8 40 8 31 Q8 22 18 22 Q20 12 31 12 Q42 12 45 21 Q56 21 56 31 Q56 40 46 40 Z" />
    <path d="M21 48 L18 56 M33 48 L30 56 M45 48 L42 56" />
  </Glyph>
);

/** Asleep: a crescent moon and a z. */
export const MoonGlyph: React.FC<{ size: number }> = ({ size }) => (
  <Glyph size={size}>
    <path d="M34 12 A22 22 0 1 0 54 44 A18 18 0 0 1 34 12 Z" />
    <path d="M42 8 H54 L42 20 H54" />
  </Glyph>
);
