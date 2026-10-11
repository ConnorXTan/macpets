import React from "react";
import { AbsoluteFill, Easing, interpolate } from "remotion";
import type { TransitionPresentation, TransitionPresentationComponentProps } from "@remotion/transitions";
import { PAW_PAD, PAW_TOES } from "./components/Objects";
import { clamp } from "./world";

type PawIrisProps = { width: number; height: number };

/** Scales every number in a relative path, so it can be drawn at any size from its start point. */
const scaleRelative = (d: string, s: number) => d.replace(/-?\d*\.?\d+/g, (n) => String(Number(n) * s));

/** The paw (24-unit grid, toes up) with its grid origin at (ox, oy), `s` px per unit, as one path. */
const pawPath = (ox: number, oy: number, s: number) => {
  const toes = PAW_TOES.map((t) => {
    const rx = t.rx * s;
    const ry = t.ry * s;
    return `M ${ox + (t.cx - t.rx) * s} ${oy + t.cy * s} a ${rx} ${ry} 0 1 0 ${2 * rx} 0 a ${rx} ${ry} 0 1 0 ${-2 * rx} 0 Z`;
  });
  return `${toes.join(" ")} M ${ox + 12 * s} ${oy + 11.5 * s} ${scaleRelative(PAW_PAD, s)}`;
};

/**
 * The next scene shows through a paw print: it stamps down in the middle of
 * the frame with a little overshoot, holds a beat, then grows until its pad
 * covers the whole frame.
 */
const PawIris: React.FC<TransitionPresentationComponentProps<PawIrisProps>> = ({
  children,
  presentationDirection,
  presentationProgress: p,
  passedProps: { width, height },
}) => {
  if (presentationDirection === "exiting") {
    return <AbsoluteFill>{children}</AbsoluteFill>;
  }
  // Stamped: the whole paw 40% of the short side tall (it spans 18 units).
  const stamped = (Math.min(width, height) * 0.4) / 18;
  // Grown: the pad (about 12.4 by 9.3 units round its centre) past every corner.
  const grown = 1.3 * Math.hypot(width / 2 / 6.2, height / 2 / 4.65);
  const s = interpolate(p, [0, 0.36, 0.5, 1], [0, stamped, stamped, grown], {
    ...clamp,
    easing: [Easing.bezier(0.34, 1.7, 0.64, 1), Easing.linear, Easing.bezier(0.6, 0, 0.85, 0.5)],
  });
  // Centred on the whole paw while stamped, on the pad as it grows.
  const anchorY = interpolate(p, [0.5, 1], [12.4, 16.2], { ...clamp, easing: Easing.bezier(0.45, 0, 0.55, 1) });
  const path = pawPath(width / 2 - 12 * s, height / 2 - anchorY * s, s);
  return <AbsoluteFill style={{ clipPath: `path("${path}")` }}>{children}</AbsoluteFill>;
};

export const pawIris = (props: PawIrisProps): TransitionPresentation<PawIrisProps> => ({ component: PawIris, props });
