import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { clamp, door, marker, sans, serif, settle } from "../world";

/** A serif heading that rises a little into place at `at`. */
export const Heading: React.FC<{
  at: number;
  size: number;
  color?: string;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ at, size, color = door.onEnamel, style, children }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  return (
    <div
      style={{
        position: "absolute",
        fontFamily: serif,
        fontWeight: 400,
        fontSize: size,
        lineHeight: 1.06,
        letterSpacing: "-0.01em",
        color,
        opacity: interpolate(t, [0, 12], [0, 1], clamp),
        translate: `0px ${interpolate(t, [0, 24], [size * 0.28, 0], { ...clamp, easing: Easing.bezier(...settle) })}px`,
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** A line of explaining text that follows a heading in. */
export const Lead: React.FC<{
  at: number;
  size: number;
  color?: string;
  style?: React.CSSProperties;
  children: React.ReactNode;
}> = ({ at, size, color = door.onEnamelSoft, style, children }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  return (
    <div
      style={{
        position: "absolute",
        fontFamily: sans,
        fontWeight: 600,
        fontSize: size,
        lineHeight: 1.3,
        color,
        opacity: interpolate(t, [0, 12], [0, 1], clamp),
        translate: `0px ${interpolate(t, [0, 22], [18, 0], { ...clamp, easing: Easing.bezier(...settle) })}px`,
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** A marker note written onto a print, left to right, from `at`. */
export const Note: React.FC<{ at: number; size: number; color?: string; style?: React.CSSProperties; children: React.ReactNode }> = ({
  at,
  size,
  color = door.berry,
  style,
  children,
}) => {
  const frame = useCurrentFrame();
  const written = interpolate(frame - at, [0, 22], [0, 1], { ...clamp, easing: Easing.bezier(0.45, 0, 0.55, 1) });
  return (
    <div
      style={{
        position: "absolute",
        fontFamily: marker,
        fontWeight: 500,
        fontSize: size,
        lineHeight: 1,
        color,
        whiteSpace: "nowrap",
        clipPath: `inset(-30% ${(1 - written) * 100}% -30% 0)`,
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** A marker arrow drawn on along `d` (in a box `width` x `height`) from `at`, its head last. */
export const MarkerArrow: React.FC<{
  at: number;
  width: number;
  height: number;
  d: string;
  head: string;
  stroke: number;
  color?: string;
  style?: React.CSSProperties;
}> = ({ at, width, height, d, head, stroke, color = door.berry, style }) => {
  const frame = useCurrentFrame();
  const line = interpolate(frame - at, [0, 22], [0, 1], { ...clamp, easing: Easing.bezier(0.45, 0, 0.55, 1) });
  const tip = interpolate(frame - at, [20, 30], [0, 1], { ...clamp, easing: Easing.bezier(0.45, 0, 0.55, 1) });
  return (
    <svg
      width={width}
      height={height}
      viewBox={`0 0 ${width} ${height}`}
      fill="none"
      stroke={color}
      strokeWidth={stroke}
      strokeLinecap="round"
      strokeLinejoin="round"
      style={{ position: "absolute", overflow: "visible", ...style }}
    >
      <path d={d} pathLength={1} strokeDasharray={1} strokeDashoffset={1 - line} />
      <path d={head} pathLength={1} strokeDasharray={1} strokeDashoffset={1 - tip} />
    </svg>
  );
};

type Point = { x: number; y: number };

/** An arrowhead for a MarkerArrow: two strokes `length` long either side of the tip, opening back toward `from` (the curve's last control point). */
export const headAt = (tip: Point, from: Point, length: number, spread = 35) => {
  const back = Math.atan2(from.y - tip.y, from.x - tip.x);
  const arm = (turn: number) => {
    const a = back + (turn * Math.PI) / 180;
    return `${tip.x + Math.cos(a) * length} ${tip.y + Math.sin(a) * length}`;
  };
  return `M ${arm(spread)} L ${tip.x} ${tip.y} L ${arm(-spread)}`;
};
