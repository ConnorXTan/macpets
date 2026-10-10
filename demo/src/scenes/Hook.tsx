import React from "react";
import {
  Easing,
  Interactive,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { Camera, MacStage } from "../components/MacStage";
import { PetClip } from "../components/PetClip";
import { useLayout } from "../layout";
import { colors, fontFamily } from "../theme";
import { BEATS } from "../timings";

const ease = Easing.bezier(0.16, 1, 0.3, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const b = BEATS.hook;

/** Framing the hook ends on; the next scene starts from it. */
export const hookCamera = (portrait: boolean): Camera =>
  portrait ? { zoom: 2.2, cy: 334 } : { zoom: 1.6, cy: 245 };

export const Hook: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();

  const end = hookCamera(portrait);
  const zoom = interpolate(frame, [10, 100], [0.62, end.zoom], { ...clamp, easing: ease });
  const cy = interpolate(frame, [10, 100], [545, end.cy], { ...clamp, easing: ease });
  // The pet pops onto the desktop, springing up from its feet.
  const pop = interpolate(frame, [b.pop, b.pop + 30], [0, 1], {
    ...clamp,
    easing: Easing.spring({ damping: 11 }),
  });

  return (
    <>
      <MacStage
        camera={{ zoom, cy }}
        pet={
          <div
            style={{
              width: "100%",
              height: "100%",
              transformOrigin: "50% 95%",
              scale: String(Math.max(0, pop)),
              opacity: interpolate(frame, [b.pop, b.pop + 6], [0, 1], clamp),
            }}
          >
            <PetClip clip="idle" />
          </div>
        }
      />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          // Clear of the buttons and captions Reels and TikTok lay over the bottom.
          bottom: portrait ? 480 : 120,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          textAlign: "center",
          fontFamily,
          color: colors.ink,
        }}
      >
        <Interactive.Div
          name="Title"
          style={{
            fontSize: portrait ? 150 : 168,
            fontWeight: 800,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            opacity: interpolate(frame, [b.title, b.title + 20], [0, 1], clamp),
            translate: interpolate(frame, [b.title, b.title + 36], ["0px 50px", "0px 0px"], { ...clamp, easing: ease }),
            textShadow: "0 6px 40px rgba(0,0,0,0.5)",
          }}
        >
          Mac Pets
        </Interactive.Div>
        <Interactive.Div
          name="Tagline"
          style={{
            marginTop: 22,
            fontSize: portrait ? 52 : 56,
            fontWeight: 500,
            letterSpacing: "-0.02em",
            color: colors.inkSoft,
            opacity: interpolate(frame, [b.title + 14, b.title + 34], [0, 1], clamp),
            translate: interpolate(frame, [b.title + 14, b.title + 50], ["0px 36px", "0px 0px"], {
              ...clamp,
              easing: ease,
            }),
            textShadow: "0 4px 30px rgba(0,0,0,0.6)",
          }}
        >
          A pet that lives on your Mac
        </Interactive.Div>
      </div>
    </>
  );
};
