import React from "react";
import { AbsoluteFill } from "remotion";
import { ink } from "../world";

/** The crimped heat seal across the top of a bag: pressed ridges in the bag's own colour. */
export const Crimp: React.FC<{ color: string; deep: string; height: number; width?: number | string }> = ({
  color,
  deep,
  height,
  width = "100%",
}) => (
  <div
    style={{
      width,
      height,
      background: `repeating-linear-gradient(90deg, ${deep} 0 5px, ${color} 5px 11px)`,
      borderBottom: `4px solid ${deep}`,
      boxSizing: "border-box",
    }}
  />
);

/**
 * The bag front: the printed orange field, the crimped seal along the top
 * and a tear notch either side of it. Everything in a scene sits on this.
 */
export const Bag: React.FC<{ children?: React.ReactNode; seal?: number }> = ({ children, seal = 56 }) => (
  <AbsoluteFill style={{ background: ink.orange, overflow: "hidden" }}>
    <div style={{ position: "absolute", left: 0, right: 0, top: 0 }}>
      <Crimp color={ink.orange} deep={ink.orangeDeep} height={seal} />
    </div>
    {/* tear notches, cut into the seal */}
    {[0, 1].map((side) => (
      <div
        key={side}
        style={{
          position: "absolute",
          top: seal - 18,
          [side ? "right" : "left"]: 0,
          width: 0,
          height: 0,
          borderTop: "14px solid transparent",
          borderBottom: "14px solid transparent",
          [side ? "borderRight" : "borderLeft"]: `20px solid ${ink.navy}`,
        }}
      />
    ))}
    {children}
  </AbsoluteFill>
);
