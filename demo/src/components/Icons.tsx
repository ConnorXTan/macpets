import React from "react";

/** A heart centred on (0, 0), `size` wide. For use inside an <svg>. */
export const HeartShape: React.FC<{ size: number; color: string }> = ({
  size,
  color,
}) => {
  const s = size / 24;
  return (
    <path
      transform={`scale(${s}) translate(-12 -11)`}
      d="M12 21s-7.5-4.6-10-9.3C0.3 8.4 2.1 4 6.2 4c2.4 0 4.1 1.4 5.8 3.4C13.7 5.4 15.4 4 17.8 4 21.9 4 23.7 8.4 22 11.7 19.5 16.4 12 21 12 21z"
      fill={color}
    />
  );
};

/** A paw print in a 24x24 box. */
export const Paw: React.FC<{ size: number; color: string }> = ({
  size,
  color,
}) => (
  <svg width={size} height={size} viewBox="0 0 24 24" style={{ display: "block" }}>
    <ellipse cx={12} cy={16.2} rx={5.4} ry={4.6} fill={color} />
    <ellipse cx={5.2} cy={10.4} rx={2.3} ry={2.9} fill={color} transform="rotate(-18 5.2 10.4)" />
    <ellipse cx={9.4} cy={6.2} rx={2.3} ry={3} fill={color} transform="rotate(-6 9.4 6.2)" />
    <ellipse cx={14.6} cy={6.2} rx={2.3} ry={3} fill={color} transform="rotate(6 14.6 6.2)" />
    <ellipse cx={18.8} cy={10.4} rx={2.3} ry={2.9} fill={color} transform="rotate(18 18.8 10.4)" />
  </svg>
);

export const Check: React.FC<{ size: number; color: string }> = ({
  size,
  color,
}) => (
  <svg width={size} height={size} viewBox="0 0 24 24" style={{ display: "block" }}>
    <circle cx={12} cy={12} r={11} fill={color} opacity={0.18} />
    <path
      d="M7 12.5l3.2 3.2L17 8.8"
      stroke={color}
      strokeWidth={2.4}
      strokeLinecap="round"
      strokeLinejoin="round"
      fill="none"
    />
  </svg>
);

export const Wifi: React.FC<{ size: number; color: string }> = ({
  size,
  color,
}) => (
  <svg width={size} height={size} viewBox="0 0 24 24" style={{ display: "block" }}>
    <path d="M2.5 9.2a13.5 13.5 0 0 1 19 0" stroke={color} strokeWidth={2.2} fill="none" strokeLinecap="round" />
    <path d="M6 12.8a8.5 8.5 0 0 1 12 0" stroke={color} strokeWidth={2.2} fill="none" strokeLinecap="round" />
    <path d="M9.4 16.3a3.6 3.6 0 0 1 5.2 0" stroke={color} strokeWidth={2.2} fill="none" strokeLinecap="round" />
    <circle cx={12} cy={19.3} r={1.4} fill={color} />
  </svg>
);

export const Battery: React.FC<{ size: number; color: string }> = ({
  size,
  color,
}) => (
  <svg width={size * 1.5} height={size} viewBox="0 0 36 24" style={{ display: "block" }}>
    <rect x={1} y={6} width={29} height={13} rx={3.5} stroke={color} strokeWidth={1.6} fill="none" opacity={0.7} />
    <rect x={3.2} y={8.2} width={20} height={8.6} rx={2} fill={color} />
    <path d="M32 10.2v4.6c1.2-.4 1.9-1.3 1.9-2.3s-.7-1.9-1.9-2.3z" fill={color} opacity={0.7} />
  </svg>
);
