import React from "react";
import { interpolate, useCurrentFrame } from "remotion";
import { colors, fontFamily } from "../theme";
import { FPS } from "../timings";

/** The "+1" pastels (PetView.burstTints). */
const TINTS = ["#FF73AD", "#FF9959", "#FAC233", "#40CC8C", "#4D9EFA", "#9E73FA"];
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/**
 * The pet's level as it earns XP: a point for each second of petting
 * (XPReporter's rate, the same "+1"s the app draws around the pet), the bar
 * filling and a "+1" popping off it each time. `from` and `to` are the
 * petted stretch in scene frames; the first point lands a second in.
 */
export const XPCard: React.FC<{
  name: string;
  level: number;
  startXP: number;
  levelXP: number;
  from: number;
  to: number;
  style?: React.CSSProperties;
}> = ({ name, level, startXP, levelXP, from, to, style }) => {
  const frame = useCurrentFrame();
  const points = Math.max(0, Math.floor((Math.min(frame, to) - from) / FPS));
  const xp = startXP + points;
  const pops = Array.from({ length: Math.max(0, Math.floor((to - from) / FPS)) }, (_, i) => from + (i + 1) * FPS);
  return (
    <div
      style={{
        position: "relative",
        width: 300,
        padding: "30px 32px",
        borderRadius: 36,
        background: "rgba(28, 22, 30, 0.72)",
        border: "1px solid rgba(255,255,255,0.1)",
        boxShadow: "0 30px 80px rgba(0,0,0,0.5)",
        fontFamily,
        color: colors.ink,
        boxSizing: "border-box",
        ...style,
      }}
    >
      <div style={{ fontSize: 26, fontWeight: 600, color: colors.inkSoft }}>{name}</div>
      <div style={{ fontSize: 52, fontWeight: 700, letterSpacing: "-0.03em", marginTop: 4, color: colors.berry }}>
        Level {level}
      </div>
      <div
        style={{
          position: "relative",
          marginTop: 20,
          height: 18,
          borderRadius: 9,
          background: "rgba(255,255,255,0.08)",
          overflow: "hidden",
        }}
      >
        <div
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            bottom: 0,
            width: `${(100 * xp) / levelXP}%`,
            borderRadius: 9,
            background: `linear-gradient(to right, ${colors.berry}, ${colors.heart})`,
          }}
        />
      </div>
      <div style={{ marginTop: 14, fontSize: 26, fontWeight: 600, color: colors.inkSoft, fontVariantNumeric: "tabular-nums" }}>
        {xp} / {levelXP} XP
      </div>
      {pops.map((at, i) => {
        const age = frame - at;
        if (age < 0 || age > 50) return null;
        const k = age / 50;
        return (
          <div
            key={at}
            style={{
              position: "absolute",
              // Off the card's outer edge, clear of the level.
              right: -78 - ((i * 23) % 40),
              top: 120 - 80 * k,
              fontSize: 40,
              fontWeight: 800,
              color: TINTS[i % TINTS.length],
              WebkitTextStroke: "7px #fff",
              paintOrder: "stroke fill",
              opacity: interpolate(age, [0, 6, 50], [0, 1, 0], clamp),
              scale: String(interpolate(age, [0, 10], [0.6, 1], clamp)),
            }}
          >
            +1
          </div>
        );
      })}
    </div>
  );
};
