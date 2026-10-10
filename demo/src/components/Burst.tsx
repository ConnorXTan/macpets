import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { display, ink } from "../world";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** A starburst's outline: `points` spikes round a circle of `r`, inner radius `ratio` of it. */
const starPath = (r: number, points = 22, ratio = 0.86) => {
  const pts: string[] = [];
  for (let i = 0; i < points * 2; i++) {
    const radius = i % 2 === 0 ? r : r * ratio;
    const a = (Math.PI * i) / points - Math.PI / 2;
    pts.push(`${(r + radius * Math.cos(a)).toFixed(2)},${(r + radius * Math.sin(a)).toFixed(2)}`);
  }
  return `M ${pts.join(" L ")} Z`;
};

/**
 * A yellow starburst sticker, the pack's loudest claim. It slaps on at
 * `at`: big and turned, then pressed flat with a little overshoot.
 */
export const Burst: React.FC<{
  at: number;
  size: number;
  angle?: number;
  fontSize: number;
  children: React.ReactNode;
  style?: React.CSSProperties;
}> = ({ at, size, angle = -8, fontSize, children, style }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  const slap = interpolate(t, [0, 14], [0, 1], { ...clamp, easing: Easing.bezier(0.2, 1.6, 0.4, 1) });
  return (
    <div
      style={{
        position: "absolute",
        width: size,
        height: size,
        opacity: interpolate(t, [0, 3], [0, 1], clamp),
        scale: String(interpolate(slap, [0, 1], [1.7, 1])),
        rotate: `${interpolate(slap, [0, 1], [angle - 16, angle])}deg`,
        filter: "drop-shadow(0 6px 7px rgba(29, 53, 87, 0.35))",
        ...style,
      }}
    >
      <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`} style={{ position: "absolute", inset: 0 }}>
        <path d={starPath(size / 2)} fill={ink.yellow} stroke={ink.navy} strokeWidth={6} strokeLinejoin="round" />
      </svg>
      <div
        style={{
          position: "absolute",
          inset: size * 0.16,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          textAlign: "center",
          fontFamily: display,
          fontSize,
          lineHeight: 0.95,
          color: ink.navy,
          textTransform: "uppercase",
        }}
      >
        {children}
      </div>
    </div>
  );
};
