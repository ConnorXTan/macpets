import React from "react";
import { interpolate, random, useCurrentFrame } from "remotion";
import { clamp, door } from "../world";
import { Heart } from "./Objects";

/** How long a heart takes to rise and fade (about 1.6 s, as on the website). */
const LIFE = 96;

/**
 * Drawn berry hearts rising from (x, y), one every `every` frames from
 * `from` until `until`, each drifting up and to one side and fading.
 */
export const Hearts: React.FC<{
  x: number;
  y: number;
  from: number;
  until: number;
  every: number;
  size: number;
  spread?: number;
  rise?: number;
  seed: string;
}> = ({ x, y, from, until, every, size, spread = size * 1.6, rise = size * 4.5, seed }) => {
  const frame = useCurrentFrame();
  const births: number[] = [];
  for (let b = from; b < until; b += every) births.push(b);
  return (
    <>
      {births.map((b) => {
        const age = frame - b;
        if (age < 0 || age > LIFE) return null;
        const k = age / LIFE;
        const drift = (random(`${seed}-${b}`) - 0.5) * 2 * spread;
        const s = 0.75 + 0.5 * random(`${seed}-size-${b}`);
        return (
          <Heart
            key={b}
            size={size * s}
            color={door.berry}
            style={{
              position: "absolute",
              left: x + drift * k + Math.sin(age / 9) * size * 0.15 - (size * s) / 2,
              top: y - rise * (1 - (1 - k) ** 2) - (size * s) / 2,
              opacity: interpolate(age, [0, 10, LIFE * 0.6, LIFE], [0, 1, 1, 0], clamp),
              scale: String(interpolate(age, [0, 14], [0.4, 1], clamp)),
            }}
          />
        );
      })}
    </>
  );
};
