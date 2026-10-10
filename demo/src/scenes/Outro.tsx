import React from "react";
import {
  AbsoluteFill,
  Easing,
  Interactive,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { AppIcon } from "../components/AppIcon";
import { Credits } from "../components/Credits";
import { PetClip } from "../components/PetClip";
import { useLayout } from "../layout";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";
import { MUSIC, hasMusic } from "../audio";

const b = BEATS.outro;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** The app icon, the name, where to get it, and Mochi bouncing under it. */
export const Outro: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  return (
    <AbsoluteFill
      style={{
        background: sceneBackground,
        fontFamily,
        color: colors.ink,
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      <div
        style={{
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          // In portrait, lifted clear of what Reels and TikTok lay over the bottom.
          marginTop: portrait ? -240 : -20,
        }}
      >
        <div
          style={{
            scale: interpolate(frame, [b.icon, b.icon + 36], [0.4, 1], {
              ...clamp,
              easing: Easing.spring({ damping: 12 }),
              output: "perceptual-scale",
            }),
            opacity: interpolate(frame, [b.icon, b.icon + 12], [0, 1], clamp),
            filter: "drop-shadow(0 24px 50px rgba(0,0,0,0.5))",
          }}
        >
          <AppIcon size={portrait ? 240 : 200} />
        </div>
        <Interactive.Div
          name="Outro title"
          style={{
            marginTop: 32,
            fontSize: 150,
            fontWeight: 800,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            opacity: interpolate(frame, [b.title, b.title + 18], [0, 1], clamp),
            translate: interpolate(frame, [b.title, b.title + 36], ["0px 40px", "0px 0px"], { ...clamp, easing: ease }),
          }}
        >
          Mac Pets
        </Interactive.Div>
        <Interactive.Div
          name="Outro download"
          style={{
            marginTop: 34,
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            gap: 14,
            opacity: interpolate(frame, [b.sub, b.sub + 18], [0, 1], clamp),
            translate: interpolate(frame, [b.sub, b.sub + 36], ["0px 30px", "0px 0px"], { ...clamp, easing: ease }),
          }}
        >
          <div
            style={{
              padding: "16px 40px",
              borderRadius: 999,
              background: colors.berry,
              color: "#fff",
              fontSize: portrait ? 50 : 48,
              fontWeight: 700,
              letterSpacing: "-0.01em",
              boxShadow: "0 18px 50px rgba(232, 99, 125, 0.35)",
            }}
          >
            macpets-site.vercel.app
          </div>
          <div style={{ fontSize: portrait ? 34 : 32, fontWeight: 500, color: colors.inkSoft }}>
            For Apple silicon MacBooks
          </div>
        </Interactive.Div>
      </div>
      {/* Mochi, happy, bouncing under it all */}
      <div
        style={{
          position: "absolute",
          left: "50%",
          bottom: portrait ? 300 : 24,
          translate: interpolate(frame, [b.mochi, b.mochi + 30], ["-50% 120px", "-50% 0px"], {
            ...clamp,
            easing: Easing.spring({ damping: 12 }),
          }),
          opacity: interpolate(frame, [b.mochi, b.mochi + 10], [0, 1], clamp),
        }}
      >
        <PetClip clip="happy" loop width={portrait ? 640 : 440} />
      </div>
      {/* The music is CC BY 4.0 (see CREDITS.md). */}
      {hasMusic() ? <Credits lines={[MUSIC.credit]} /> : null}
    </AbsoluteFill>
  );
};
