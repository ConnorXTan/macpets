import React from "react";
import { AbsoluteFill } from "remotion";
import { Hand } from "../components/Hand";

/** Dev only: the big hand on its own, to check its shape. */
export const HandPreview: React.FC = () => (
  <AbsoluteFill style={{ background: "#2a2438" }}>
    <Hand x={480} y={620} scale={1.6} />
  </AbsoluteFill>
);
