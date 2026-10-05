import React from "react";
import {
  Easing,
  Interactive,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { NotchStage } from "../components/NotchStage";
import { PetClip } from "../components/PetClip";
import { colors, fontFamily } from "../theme";
import { BEATS } from "../timings";

const ease = Easing.bezier(0.16, 1, 0.3, 1);
const b = BEATS.hook;

/** Framing the hook ends on; the next scene starts from it. */
export const HOOK_CAMERA = { zoom: 1.6, cy: 245 };

export const Hook: React.FC = () => {
  const frame = useCurrentFrame();

  const zoom = interpolate(frame, [10, 100], [0.62, HOOK_CAMERA.zoom], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: ease,
  });
  const cy = interpolate(frame, [10, 100], [545, HOOK_CAMERA.cy], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: ease,
  });
  // The pet slides down out from behind the notch.
  const peek = interpolate(frame, [b.peek, b.peek + 40], [-260, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
    easing: Easing.spring({ damping: 14 }),
  });

  return (
    <>
      <NotchStage
        camera={{ zoom, cy }}
        pet={
          <div style={{ translate: `0px ${peek}px` }}>
            <PetClip clip="idle" />
          </div>
        }
      />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          bottom: 120,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          fontFamily,
          color: colors.ink,
        }}
      >
        <Interactive.Div
          name="Title"
          style={{
            fontSize: 168,
            fontWeight: 800,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            opacity: interpolate(frame, [b.title, b.title + 20], [0, 1], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
            }),
            translate: interpolate(frame, [b.title, b.title + 36], ["0px 50px", "0px 0px"], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
              easing: ease,
            }),
            textShadow: "0 6px 40px rgba(0,0,0,0.5)",
          }}
        >
          mac pets
        </Interactive.Div>
        <Interactive.Div
          name="Tagline"
          style={{
            marginTop: 22,
            fontSize: 56,
            fontWeight: 500,
            letterSpacing: "-0.02em",
            color: colors.inkSoft,
            opacity: interpolate(frame, [b.title + 14, b.title + 34], [0, 1], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
            }),
            translate: interpolate(frame, [b.title + 14, b.title + 50], ["0px 36px", "0px 0px"], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
              easing: ease,
            }),
            textShadow: "0 4px 30px rgba(0,0,0,0.6)",
          }}
        >
          a pet that lives under your notch
        </Interactive.Div>
      </div>
    </>
  );
};
