import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { clamp, settle } from "../world";
import { Paw } from "./Objects";

type Point = { x: number; y: number };

/**
 * A cat's footprints walking from `from` to `to`: left and right feet either
 * side of a path that wanders on a gentle sine, each print turned the way
 * it walks. Prints stamp in one after another from `at` (every `every`
 * frames), from 1.45 times their size, the way they do on the website.
 */
export const PawTrail: React.FC<{
  from: Point;
  to: Point;
  steps: number;
  at: number;
  every: number;
  size: number;
  color: string;
  wander?: number;
}> = ({ from, to, steps, at, every, size, color, wander = size * 0.45 }) => {
  const frame = useCurrentFrame();
  const dx = to.x - from.x;
  const dy = to.y - from.y;
  const length = Math.hypot(dx, dy);
  const normal = { x: -dy / length, y: dx / length };
  const heading = (Math.atan2(dy, dx) * 180) / Math.PI + 90;
  const gait = size * 0.42;

  return (
    <>
      {Array.from({ length: steps }, (_, i) => {
        const k = steps === 1 ? 1 : i / (steps - 1);
        const side = (i % 2 === 0 ? -1 : 1) * gait + Math.sin(k * Math.PI * 2) * wander;
        const x = from.x + dx * k + normal.x * side;
        const y = from.y + dy * k + normal.y * side;
        const t = frame - (at + i * every);
        const stamp = interpolate(t, [0, 25], [0, 1], { ...clamp, easing: Easing.bezier(...settle) });
        return (
          <Paw
            key={i}
            size={size}
            color={color}
            style={{
              position: "absolute",
              left: x - size / 2,
              top: y - size / 2,
              rotate: `${heading + (i % 2 === 0 ? -8 : 8)}deg`,
              scale: String(interpolate(stamp, [0, 1], [1.45, 1])),
              opacity: interpolate(t, [0, 6], [0, 1], clamp),
            }}
          />
        );
      })}
    </>
  );
};

/** The frames, from `at`, on which each print of a trail of `steps` lands (for its sound). */
export const stampFrames = (at: number, steps: number, every: number) => Array.from({ length: steps }, (_, i) => at + i * every);
