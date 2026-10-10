import React from "react";
import { CANVAS_H, CANVAS_W, ClipName, useClip } from "./manifest";

/**
 * Where a clip goes so its pet stands with its feet at (cx, feetY) and is
 * `height` px tall. The clip's canvas is larger than the pet; hearts, the
 * app's little hand and "+1"s use the room above it.
 */
export const usePetFrame = (clip: ClipName, cx: number, feetY: number, height: number) => {
  const { petBox } = useClip(clip);
  const s = height / petBox.h;
  return {
    left: cx - (petBox.x + petBox.w / 2) * s,
    top: feetY - (petBox.y + petBox.h) * s,
    width: CANVAS_W * s,
    height: CANVAS_H * s,
  };
};

/** A clip placed by `usePetFrame`; the children are the clip itself, sized to fill. */
export const PetAt: React.FC<{
  clip: ClipName;
  cx: number;
  feetY: number;
  height: number;
  children: (width: number) => React.ReactNode;
}> = ({ clip, cx, feetY, height, children }) => {
  const box = usePetFrame(clip, cx, feetY, height);
  return <div style={{ position: "absolute", ...box }}>{children(box.width)}</div>;
};
