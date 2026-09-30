import { Easing, interpolate } from "remotion";
import { PET_X, PET_Y } from "./NotchStage";

const ease = Easing.bezier(0.45, 0, 0.2, 1);

/**
 * Where the pointer is while it strokes a pet: glides in, runs back and forth
 * along the pet's back between `start` and `end`, then glides away. Returns
 * stage points.
 */
export const strokePath = (
  frame: number,
  petBox: { x: number; y: number; w: number; h: number },
  start: number,
  end: number,
  /** Where along the pet's height to stroke: the head of a sitting cat, a dog's back. */
  along = 0.13,
) => {
  const left = PET_X + petBox.x + petBox.w * 0.3;
  const right = PET_X + petBox.x + petBox.w * 0.72;
  const mid = (left + right) / 2;
  const half = (right - left) / 2;
  const backY = PET_Y + petBox.y + petBox.h * along;
  const parkX = PET_X + petBox.x + petBox.w * 1.9;
  const parkY = PET_Y + petBox.y + petBox.h * 1.25;
  const period = 62;

  if (frame < start) {
    const p = interpolate(frame, [start - 34, start], [0, 1], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
      easing: ease,
    });
    return {
      x: interpolate(p, [0, 1], [parkX, right]),
      y: interpolate(p, [0, 1], [parkY, backY]),
      opacity: interpolate(frame, [start - 34, start - 24], [0, 1], {
        extrapolateLeft: "clamp",
        extrapolateRight: "clamp",
      }),
    };
  }
  // Starts at the right end and sweeps left first.
  const phase = (Math.min(frame, end) - start) / period;
  const x = mid + half * Math.cos(phase * Math.PI * 2);
  const u = (x - mid) / half;
  // The pet's back is a gentle hump.
  const y = backY + u * u * petBox.h * 0.06;
  if (frame <= end) {
    return { x, y, opacity: 1 };
  }
  const p = interpolate(frame, [end, end + 30], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: ease,
  });
  return {
    x: interpolate(p, [0, 1], [x, parkX]),
    y: interpolate(p, [0, 1], [y, parkY]),
    opacity: interpolate(frame, [end + 16, end + 30], [1, 0], {
      extrapolateLeft: "clamp",
      extrapolateRight: "clamp",
    }),
  };
};
