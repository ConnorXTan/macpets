import React from "react";
import { Easing, Img, interpolate, staticFile } from "remotion";

/**
 * The app's painted petting hand in its standard tone (stills/hand-standard.png,
 * rendered by the app), the same paint as the hand petting Mochi in the clips.
 */
const SRC = "stills/hand-standard.png";
const ASPECT = 651 / 1024;
/** The middle fingertip, as a share of the picture's width and height. */
const TIP = { x: 0.39, y: 0.985 };

/** When a hand comes down over the sensor and lifts again, in scene frames. */
export type HandBeats = { handIn: number; dark: number; handOut?: number };

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
const smooth = (x: number) => x * x * (3 - 2 * x);
/** One stroke of the app's petting hand (PetAnimator.strokePeriod). */
const STROKE = 1.3 * 60;

/** 0 = hand away above the frame, 1 = resting over the sensor. */
export const handCover = (frame: number, b: HandBeats) =>
  b.handOut === undefined
    ? interpolate(frame, [b.handIn, b.handIn + 26], [0, 1], { ...clamp, easing: easeOut })
    : interpolate(frame, [b.handIn, b.handIn + 26, b.handOut, b.handOut + 30], [0, 1, 1, 0], {
        ...clamp,
        easing: [easeOut, Easing.linear, Easing.bezier(0.65, 0, 0.35, 1)],
      });

/**
 * How far the hand has slid along the lid, -1..1: it strokes in step with
 * the app's hand on the pet (press and glide forward for 60% of a stroke,
 * lift and slide back) from when petting starts.
 */
export const handGlide = (frame: number, dark: number) => {
  const age = frame - dark;
  if (age < 0) return -1;
  const p = (age / STROKE) % 1;
  return p < 0.6 ? -1 + 2 * smooth(p / 0.6) : 1 - 2 * smooth((p - 0.6) / 0.4);
};

/** Where the painted wrist stops fading in, as a share of the picture's height. */
export const WRIST = 0.22;

/**
 * The hand placed by its middle fingertip at (tipX, tipY), `height` px
 * tall; `cover` slides it in from above the frame. Callers make it tall
 * enough that the faded wrist stays above the frame (see handHeightFor).
 */
/** The smallest height that keeps the hand's faded wrist off the top of the frame for a fingertip at tipY. */
export const handHeightFor = (tipY: number) => Math.ceil(tipY / (TIP.y - WRIST));

export const PaintedHand: React.FC<{
  tipX: number;
  tipY: number;
  height: number;
  cover: number;
  glide?: number;
  /** How far one stroke slides it, in px (default 7% of its height). */
  reach?: number;
}> = ({ tipX, tipY, height, cover, glide = 0, reach: reachPx }) => {
  const width = height * ASPECT;
  const reach = reachPx ?? height * 0.07;
  const y = interpolate(cover, [0, 1], [-height - tipY, 0]);
  return (
    <Img
      src={staticFile(SRC)}
      style={{
        position: "absolute",
        left: tipX - TIP.x * width + glide * reach,
        top: tipY - TIP.y * height + y,
        width,
        height,
        filter: "drop-shadow(0 14px 18px rgba(29, 53, 87, 0.45))",
      }}
    />
  );
};
