import React from "react";

/** The macOS arrow pointer, its tip at (x, y), in whatever units the parent uses. */
export const Cursor: React.FC<{
  x: number;
  y: number;
  size?: number;
  opacity?: number;
}> = ({ x, y, size = 24, opacity = 1 }) => (
  <svg
    width={size * 0.72}
    height={size}
    viewBox="0 0 18 25"
    style={{
      position: "absolute",
      left: x - (size / 25) * 1.5,
      top: y - (size / 25) * 1.5,
      opacity,
      overflow: "visible",
      filter: "drop-shadow(0 1.5px 2px rgba(0,0,0,0.45))",
    }}
  >
    <path
      d="M1.5 1.5 L1.5 19.6 L6.1 15.4 L9.1 22.4 L12.3 21 L9.4 14.2 L15.6 14.2 Z"
      fill="#000"
      stroke="#fff"
      strokeWidth={1.6}
      strokeLinejoin="round"
    />
  </svg>
);
