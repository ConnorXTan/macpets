import React from "react";
import { Activity, CANVAS_H, CANVAS_W } from "./manifest";
import { HeartShape } from "./Icons";

/**
 * A stand-in for the app's real frames, drawn on the same 400x240 pt canvas
 * with the feet near the bottom centre. Only used while
 * public/frames/manifest.json is missing, so the project always renders.
 */
export const PlaceholderPet: React.FC<{
  activity: Activity;
  /** Seconds into the clip; drives breathing, hearts and z's. */
  t: number;
  species: string;
  gloomy?: boolean;
}> = ({ activity, t, species, gloomy }) => {
  const dog = species === "dog";
  const fur = dog ? "#C8924F" : "#F2994A";
  const furDark = dog ? "#A8733A" : "#E07A2E";
  const cream = "#FFE6C7";
  const ink = "#2E1F18";
  const sleepy = activity === "sleepy";
  const happy = activity === "petted" || activity === "glowing";
  const bounce =
    activity === "glowing" ? Math.abs(Math.sin(t * Math.PI * 2.2)) * 14 : 0;
  const breathe = 1 + Math.sin(t * Math.PI * 1.1) * 0.02;
  const blink = !happy && !sleepy && t % 3.2 > 3.05;
  const headY = sleepy ? 176 : gloomy ? 152 : 146;

  return (
    <svg
      width="100%"
      height="100%"
      viewBox={`0 0 ${CANVAS_W} ${CANVAS_H}`}
      style={{ overflow: "visible", filter: gloomy ? "saturate(0.3) brightness(0.8)" : undefined }}
    >
      {activity === "glowing" ? (
        <ellipse cx={200} cy={170} rx={110} ry={70} fill="rgba(255, 190, 120, 0.25)" />
      ) : null}
      <ellipse cx={200} cy={216} rx={70} ry={7} fill="rgba(0,0,0,0.25)" />
      <g transform={`translate(0 ${-bounce}) translate(200 214) scale(1 ${breathe}) translate(-200 -214)`}>
        {/* tail */}
        <path
          d={sleepy ? "M 250 206 C 285 210 280 180 262 186" : "M 252 196 C 300 190 290 140 270 150"}
          stroke={furDark}
          strokeWidth={14}
          strokeLinecap="round"
          fill="none"
        />
        {/* body */}
        <ellipse cx={200} cy={sleepy ? 196 : 186} rx={sleepy ? 70 : 58} ry={sleepy ? 22 : 30} fill={fur} />
        <ellipse cx={200} cy={sleepy ? 200 : 194} rx={30} ry={sleepy ? 12 : 18} fill={cream} />
        {/* ears */}
        {dog ? (
          <>
            <ellipse cx={166} cy={headY + 4} rx={13} ry={26} fill={furDark} transform={`rotate(20 166 ${headY})`} />
            <ellipse cx={234} cy={headY + 4} rx={13} ry={26} fill={furDark} transform={`rotate(-20 234 ${headY})`} />
          </>
        ) : (
          <>
            <path d={`M 170 ${headY - 16} L 172 ${headY - 52} L 196 ${headY - 30} Z`} fill={fur} />
            <path d={`M 230 ${headY - 16} L 228 ${headY - 52} L 204 ${headY - 30} Z`} fill={fur} />
            <path d={`M 176 ${headY - 22} L 177 ${headY - 42} L 190 ${headY - 30} Z`} fill="#F7A1A8" />
            <path d={`M 224 ${headY - 22} L 223 ${headY - 42} L 210 ${headY - 30} Z`} fill="#F7A1A8" />
          </>
        )}
        {/* head */}
        <circle cx={200} cy={headY} r={36} fill={fur} />
        <ellipse cx={200} cy={headY + 14} rx={16} ry={11} fill={cream} />
        {/* eyes */}
        {happy || sleepy || blink ? (
          <>
            <path
              d={sleepy || blink ? `M 180 ${headY - 2} L 192 ${headY - 2}` : `M 179 ${headY} Q 186 ${headY - 9} 193 ${headY}`}
              stroke={ink}
              strokeWidth={3.5}
              strokeLinecap="round"
              fill="none"
            />
            <path
              d={sleepy || blink ? `M 208 ${headY - 2} L 220 ${headY - 2}` : `M 207 ${headY} Q 214 ${headY - 9} 221 ${headY}`}
              stroke={ink}
              strokeWidth={3.5}
              strokeLinecap="round"
              fill="none"
            />
          </>
        ) : (
          <>
            <ellipse cx={186} cy={headY - 3} rx={4.5} ry={gloomy ? 3.5 : 6} fill={ink} />
            <ellipse cx={214} cy={headY - 3} rx={4.5} ry={gloomy ? 3.5 : 6} fill={ink} />
          </>
        )}
        <path d={`M 195 ${headY + 8} L 205 ${headY + 8} L 200 ${headY + 13} Z`} fill="#E8637D" />
        {happy ? (
          <>
            <ellipse cx={176} cy={headY + 10} rx={7} ry={4} fill="rgba(255,110,120,0.45)" />
            <ellipse cx={224} cy={headY + 10} rx={7} ry={4} fill="rgba(255,110,120,0.45)" />
          </>
        ) : null}
      </g>
      {gloomy
        ? [0, 1, 2, 3, 4].map((i) => (
            <line
              key={i}
              x1={172 + i * 14}
              x2={172 + i * 14}
              y1={96 + (i % 2) * 6}
              y2={124 + (i % 2) * 6}
              stroke="rgba(120,130,170,0.8)"
              strokeWidth={2.5}
              strokeLinecap="round"
            />
          ))
        : null}
      {activity === "petted"
        ? [0, 1, 2, 3, 4].map((i) => {
            const phase = (t * 0.55 + i / 5) % 1;
            const x = 200 + Math.sin(i * 2.4 + phase * 3) * 70;
            const y = 150 - phase * 150;
            return (
              <g
                key={i}
                transform={`translate(${x} ${y}) scale(${0.7 + phase * 0.5})`}
                opacity={Math.min(1, phase * 5) * (1 - phase)}
              >
                <HeartShape size={22} color="#FF6B8B" />
              </g>
            );
          })
        : null}
      {sleepy
        ? [0, 1, 2].map((i) => {
            const phase = (t * 0.35 + i / 3) % 1;
            return (
              <text
                key={i}
                x={236 + phase * 50}
                y={150 - phase * 100}
                fontSize={16 + phase * 16}
                fontWeight={700}
                fill="#CFD6FF"
                opacity={Math.min(1, phase * 4) * (1 - phase)}
                fontFamily="system-ui"
              >
                z
              </text>
            );
          })
        : null}
    </svg>
  );
};
