import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Caption } from "../components/Caption";
import { Cursor } from "../components/Cursor";
import { useClip } from "../components/manifest";
import { NotchStage } from "../components/NotchStage";
import { PettedPet } from "../components/PettedPet";
import { strokePath } from "../components/stroke";
import { BEATS } from "../timings";
import { HOOK_CAMERA } from "./Hook";

const b = BEATS.stroke;
const ease = Easing.bezier(0.65, 0, 0.35, 1);

/** The close-up framing scenes 2, 3 and the end of 5 share. */
export const CLOSE_CAMERA = { zoom: 2.4, cy: 182 };

export const Stroke: React.FC = () => {
  const frame = useCurrentFrame();
  const clip = useClip("petted");
  const pointer = strokePath(frame, clip.petBox, b.strokeStart, b.strokeEnd);

  return (
    <>
      <NotchStage
        camera={{
          zoom: interpolate(frame, [0, b.zoomEnd], [HOOK_CAMERA.zoom, CLOSE_CAMERA.zoom], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: ease,
          }),
          cy: interpolate(frame, [0, b.zoomEnd], [HOOK_CAMERA.cy, CLOSE_CAMERA.cy], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: ease,
          }),
        }}
        pet={<PettedPet clip="petted" pettedAt={b.strokeStart} glowAt={b.glow} />}
        overlay={<Cursor x={pointer.x} y={pointer.y} size={26} opacity={pointer.opacity} />}
      />
      <Caption title="Stroke it" sub="with your pointer" enterAt={40} />
    </>
  );
};
