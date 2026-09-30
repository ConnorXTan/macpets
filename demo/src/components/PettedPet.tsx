import React from "react";
import { Sequence, interpolate, useCurrentFrame } from "remotion";
import { ClipName, useClip } from "./manifest";
import { PetClip } from "./PetClip";

/**
 * A clip's petted segment lined up so petting starts at `pettedAt` (scene
 * frames), then a crossfade at `glowAt` into its glowing segment, the happy
 * bounce, so the payoff lands without waiting out the whole petted segment.
 */
export const PettedPet: React.FC<{
  clip: ClipName;
  pettedAt: number;
  glowAt?: number;
}> = ({ clip, pettedAt, glowAt }) => {
  const frame = useCurrentFrame();
  const info = useClip(clip);
  const fade = 14;
  return (
    <div style={{ position: "relative", width: "100%", height: "100%" }}>
      <div
        style={{
          position: "absolute",
          inset: 0,
          opacity:
            glowAt === undefined
              ? 1
              : interpolate(frame, [glowAt, glowAt + fade], [1, 0], {
                  extrapolateLeft: "clamp",
                  extrapolateRight: "clamp",
                }),
        }}
      >
        <PetClip clip={clip} startAt={info.segment("petted").from - pettedAt} />
      </div>
      {glowAt === undefined ? null : (
        <Sequence from={glowAt} layout="none">
          <div
            style={{
              position: "absolute",
              inset: 0,
              opacity: interpolate(frame, [glowAt, glowAt + fade], [0, 1], {
                extrapolateLeft: "clamp",
                extrapolateRight: "clamp",
              }),
            }}
          >
            <PetClip clip={clip} segment="glowing" />
          </div>
        </Sequence>
      )}
    </div>
  );
};
