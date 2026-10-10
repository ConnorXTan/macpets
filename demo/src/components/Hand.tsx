import React from "react";
import { Easing, interpolate } from "remotion";
import { SENSOR } from "./MacStage";

const W = 360;
const H = 336;

const Finger: React.FC<{
  cx: number;
  top: number;
  bottom: number;
  width: number;
  angle?: number;
}> = ({ cx, top, bottom, width, angle = 0 }) => (
  <g transform={`rotate(${angle} ${cx} ${top})`}>
    <path
      d={`M ${cx - width / 2} ${top} L ${cx - width * 0.42} ${bottom - width * 0.42} A ${width * 0.42} ${width * 0.42} 0 0 0 ${cx + width * 0.42} ${bottom - width * 0.42} L ${cx + width / 2} ${top} Z`}
      fill="url(#skin)"
    />
    {/* nail */}
    <rect
      x={cx - width * 0.24}
      y={bottom - width * 0.66}
      width={width * 0.48}
      height={width * 0.5}
      rx={width * 0.2}
      fill="rgba(255, 236, 226, 0.55)"
    />
    {/* knuckle crease */}
    <path
      d={`M ${cx - width * 0.22} ${top + (bottom - top) * 0.55} q ${width * 0.22} 5 ${width * 0.44} 0`}
      stroke="rgba(150, 82, 60, 0.28)"
      strokeWidth={2}
      fill="none"
      strokeLinecap="round"
    />
  </g>
);

/**
 * The back of a right hand, fingers down, cupped over the top of the lid.
 * (x, y) is where the middle fingertip ends; `scale` is points per unit.
 */
export const Hand: React.FC<{
  x: number;
  y: number;
  scale?: number;
  opacity?: number;
}> = ({ x, y, scale = 1.05, opacity = 1 }) => (
  <svg
    width={W * scale}
    height={H * scale}
    viewBox={`0 0 ${W} ${H}`}
    style={{
      position: "absolute",
      left: x - 186 * scale,
      top: y - 332 * scale,
      opacity,
      overflow: "visible",
      filter: "drop-shadow(0 18px 22px rgba(0,0,0,0.55))",
    }}
  >
    <defs>
      <linearGradient id="skin" x1="0" y1="0" x2="0" y2={H} gradientUnits="userSpaceOnUse">
        <stop offset="0" stopColor="#B97F62" />
        <stop offset="0.45" stopColor="#E3AE8C" />
        <stop offset="0.8" stopColor="#EDBC9C" />
        <stop offset="1" stopColor="#E2A988" />
      </linearGradient>
      <radialGradient id="sheen" cx="0.5" cy="0.62" r="0.5">
        <stop offset="0" stopColor="rgba(255,240,228,0.35)" />
        <stop offset="1" stopColor="rgba(255,240,228,0)" />
      </radialGradient>
    </defs>
    {/* Thumb and fingers first: the back of the hand is drawn over their
        square bases, so only rounded shapes show. */}
    {/* thumb, wrapping round the side of the lid */}
    <Finger cx={268} top={134} bottom={262} width={50} angle={-24} />
    {/* pinky, ring, middle, index (left to right, seen from the back) */}
    <Finger cx={88} top={190} bottom={292} width={40} angle={7} />
    <Finger cx={137} top={190} bottom={322} width={46} angle={2} />
    <Finger cx={186} top={190} bottom={332} width={48} />
    <Finger cx={236} top={190} bottom={318} width={46} angle={-3} />
    {/* back of the hand and wrist; its lower edge bulges over each finger
        like a knuckle and rises into a web between them */}
    <path
      d="M 112 -60 L 262 -60 C 266 40 300 100 306 150 C 312 186 292 206 262 208 Q 238 240 211 212 Q 186 242 161 212 Q 137 240 112 212 Q 88 234 64 212 C 54 190 56 165 68 140 C 88 96 106 40 112 -60 Z"
      fill="url(#skin)"
    />
    <ellipse cx={186} cy={170} rx={120} ry={80} fill="url(#sheen)" />
    {/* knuckles */}
    {[88, 137, 186, 236].map((k) => (
      <ellipse key={k} cx={k} cy={214} rx={15} ry={8} fill="rgba(255, 232, 214, 0.28)" />
    ))}
  </svg>
);

/** When a hand comes down over the light sensor and lifts off again, in scene frames. */
export type HandBeats = { handIn: number; dark: number; handOut: number };

const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
const easeInOut = Easing.bezier(0.65, 0, 0.35, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** 0 = hand away, 1 = hand cupped over the sensor. */
export const handCover = (frame: number, b: HandBeats) =>
  interpolate(frame, [b.handIn, b.handIn + 42, b.handOut, b.handOut + 36], [0, 1, 1, 0], {
    ...clamp,
    easing: [easeOut, Easing.linear, easeInOut],
  });

/** The light sensor's reading, 0..1: it crosses the threshold around `dark`. */
export const lightLevel = (frame: number, b: HandBeats) =>
  interpolate(frame, [b.handIn + 8, b.dark + 10, b.handOut, b.handOut + 30], [0.8, 0.05, 0.05, 0.8], {
    ...clamp,
    easing: [easeInOut, Easing.linear, easeInOut],
  });

/** One stroke of the app's petting hand (PetAnimator.strokePeriod). */
const STROKE_FRAMES = 1.3 * 60;
const smooth = (x: number) => x * x * (3 - 2 * x);

/**
 * How far the hand over the sensor has slid sideways, in stage points: it
 * strokes back and forth across the top of the lid in step with the app's
 * hand on the pet (press and glide forward for 60% of a stroke, lift and
 * slide back), from when petting starts until the hand lifts.
 */
export const handStroke = (frame: number, b: HandBeats, reach = 46) => {
  const age = frame - b.dark;
  if (age < 0) return -reach;
  const p = (age / STROKE_FRAMES) % 1;
  const glide = p < 0.6 ? -1 + 2 * smooth(p / 0.6) : 1 - 2 * smooth((p - 0.6) / 0.4);
  // Ease out of the stroke as the hand lifts.
  const settle = interpolate(frame, [b.handOut - 10, b.handOut + 20], [1, 0], clamp);
  return reach * glide * settle;
};

/** The hand for a cover amount, over the sensor in stage points, slid `stroke` sideways. */
export const CuppedHand: React.FC<{ cover: number; stroke?: number }> = ({ cover, stroke = 0 }) => (
  <Hand x={SENSOR.x + stroke} y={interpolate(cover, [0, 1], [-380, 66])} />
);
