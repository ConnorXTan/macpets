import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { display, ink, outlined, text } from "../world";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/**
 * The pack's name or headline in fat outlined lettering. It lands at `at`
 * the way a label is pressed on: slightly big, then home with a small
 * overshoot.
 */
export const Headline: React.FC<{
  at: number;
  size: number;
  stroke?: number;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ at, size, stroke, style, children }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  const land = interpolate(t, [0, 16], [0, 1], { ...clamp, easing: Easing.bezier(0.2, 1.4, 0.4, 1) });
  return (
    <div
      style={{
        position: "absolute",
        fontFamily: display,
        fontSize: size,
        lineHeight: 0.92,
        letterSpacing: "0.005em",
        textTransform: "uppercase",
        ...outlined(stroke ?? Math.round(size * 0.065)),
        opacity: interpolate(t, [0, 4], [0, 1], clamp),
        scale: String(interpolate(land, [0, 1], [1.22, 1])),
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** A line of navy panel text that slides up into place at `at`. */
export const Line: React.FC<{
  at: number;
  size: number;
  weight?: number;
  color?: string;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ at, size, weight = 700, color = ink.navy, style, children }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  return (
    <div
      style={{
        position: "absolute",
        fontFamily: text,
        fontWeight: weight,
        fontSize: size,
        lineHeight: 1.12,
        color,
        opacity: interpolate(t, [0, 10], [0, 1], clamp),
        translate: `0px ${interpolate(t, [0, 18], [24, 0], { ...clamp, easing: Easing.bezier(0.16, 1, 0.3, 1) })}px`,
        ...style,
      }}
    >
      {children}
    </div>
  );
};
