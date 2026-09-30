import React from "react";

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
    {/* thumb, wrapping round the side of the lid */}
    <Finger cx={300} top={140} bottom={262} width={50} angle={-24} />
    {/* back of the hand and wrist */}
    <path
      d="M 112 -60 L 262 -60 C 266 40 296 110 306 168 C 312 200 306 222 298 236 L 64 236 C 56 208 56 172 68 140 C 88 96 106 40 112 -60 Z"
      fill="url(#skin)"
    />
    <ellipse cx={186} cy={170} rx={120} ry={80} fill="url(#sheen)" />
    {/* pinky, ring, middle, index (left to right, seen from the back) */}
    <Finger cx={88} top={196} bottom={292} width={40} angle={7} />
    <Finger cx={137} top={200} bottom={322} width={46} angle={2} />
    <Finger cx={186} top={200} bottom={332} width={48} />
    <Finger cx={236} top={196} bottom={318} width={46} angle={-3} />
    {/* knuckles */}
    {[88, 137, 186, 236].map((k) => (
      <ellipse key={k} cx={k} cy={206} rx={15} ry={8} fill="rgba(255, 232, 214, 0.28)" />
    ))}
  </svg>
);
