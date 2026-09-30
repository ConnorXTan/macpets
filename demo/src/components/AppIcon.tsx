import React from "react";
import { HeartShape } from "./Icons";

/** The app icon, ported from tools/mkicon.swift (1024 grid, flipped to y-down). */
export const AppIcon: React.FC<{ size: number }> = ({ size }) => {
  const fur = "#F29E4D";
  const pink = "#F58C99";
  const cream = "#FFE6C7";
  const ink = "#2E1F18";
  return (
    <svg width={size} height={size} viewBox="100 100 824 824" style={{ display: "block", overflow: "visible" }}>
      <defs>
        <linearGradient id="icon-wall" x1="0" y1="100" x2="0" y2="924" gradientUnits="userSpaceOnUse">
          <stop offset="0" stopColor="#212133" />
          <stop offset="1" stopColor="#544585" />
        </linearGradient>
        <clipPath id="icon-tile">
          <rect x={100} y={100} width={824} height={824} rx={185} />
        </clipPath>
      </defs>
      <g clipPath="url(#icon-tile)">
        <rect x={100} y={100} width={824} height={824} fill="url(#icon-wall)" />
        <rect x={312} y={44} width={400} height={220} rx={60} fill="#000" />
        <path d="M 300 504 L 345 324 L 460 454 Z" fill={fur} />
        <path d="M 724 504 L 679 324 L 564 454 Z" fill={fur} />
        <path d="M 335 479 L 360 384 L 420 449 Z" fill={pink} />
        <path d="M 689 479 L 664 384 L 604 449 Z" fill={pink} />
        <ellipse cx={512} cy={644} rx={250} ry={220} fill={fur} />
        <ellipse cx={512} cy={724} rx={110} ry={75} fill={cream} />
        <path d="M 438 591.6 A 40 40 0 0 0 362 591.6" stroke={ink} strokeWidth={22} strokeLinecap="round" fill="none" />
        <path d="M 662 591.6 A 40 40 0 0 0 586 591.6" stroke={ink} strokeWidth={22} strokeLinecap="round" fill="none" />
        <path d="M 487 669 L 537 669 L 512 699 Z" fill={pink} />
        <path d="M 468 714 A 22 22 0 0 0 512 714" stroke={ink} strokeWidth={12} strokeLinecap="round" fill="none" />
        <path d="M 512 714 A 22 22 0 0 0 556 714" stroke={ink} strokeWidth={12} strokeLinecap="round" fill="none" />
        <ellipse cx={335} cy={683} rx={35} ry={21} fill="rgba(250,128,128,0.4)" />
        <ellipse cx={689} cy={683} rx={35} ry={21} fill="rgba(250,128,128,0.4)" />
        <g transform="translate(790 372)">
          <HeartShape size={160} color="#FF6B8C" />
        </g>
      </g>
    </svg>
  );
};
