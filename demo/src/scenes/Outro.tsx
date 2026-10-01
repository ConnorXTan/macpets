import React from "react";
import {
  AbsoluteFill,
  Easing,
  Img,
  Interactive,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { AppIcon } from "../components/AppIcon";
import { useStaticImage } from "../components/manifest";
import { PlaceholderPet } from "../components/PlaceholderPet";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";
import { MUSIC, hasMusic } from "../audio";
import { Credits, PHOTO_CREDIT } from "./OwnPet";

const b = BEATS.outro;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const PET_H = 150;

/** One of the pets in the closing line-up, popping up in turn. */
const LineupPet: React.FC<{ still: string; species: string; delay: number }> = ({
  still,
  species,
  delay,
}) => {
  const frame = useCurrentFrame();
  const src = useStaticImage(still);
  const t = b.pets + delay;
  return (
    <div
      style={{
        height: PET_H,
        width: PET_H * 1.4,
        display: "flex",
        alignItems: "flex-end",
        justifyContent: "center",
        opacity: interpolate(frame, [t, t + 12], [0, 1], clamp),
        translate: interpolate(frame, [t, t + 30], ["0px 50px", "0px 0px"], {
          ...clamp,
          easing: Easing.spring({ damping: 12 }),
        }),
      }}
    >
      {src ? (
        <Img
          src={src}
          style={{
            maxHeight: PET_H,
            maxWidth: PET_H * 1.4,
            objectFit: "contain",
            filter: "drop-shadow(0 14px 18px rgba(0,0,0,0.45))",
          }}
        />
      ) : (
        <div style={{ width: PET_H * 1.4 * 1.6, height: PET_H * 1.4 * 0.96, marginBottom: -30 }}>
          <PlaceholderPet activity="awake" t={0} species={species} />
        </div>
      )}
    </div>
  );
};

export const Outro: React.FC = () => {
  const frame = useCurrentFrame();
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
          marginTop: -20,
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
          <AppIcon size={220} />
        </div>
        <Interactive.Div
          name="Outro title"
          style={{
            marginTop: 36,
            fontSize: 150,
            fontWeight: 800,
            letterSpacing: "-0.05em",
            lineHeight: 1,
            opacity: interpolate(frame, [b.title, b.title + 18], [0, 1], clamp),
            translate: interpolate(frame, [b.title, b.title + 36], ["0px 40px", "0px 0px"], {
              ...clamp,
              easing: ease,
            }),
          }}
        >
          notchpet
        </Interactive.Div>
        <Interactive.Div
          name="Outro sub"
          style={{
            marginTop: 24,
            fontSize: 52,
            fontWeight: 500,
            letterSpacing: "-0.015em",
            color: colors.inkSoft,
            opacity: interpolate(frame, [b.sub, b.sub + 18], [0, 1], clamp),
            translate: interpolate(frame, [b.sub, b.sub + 36], ["0px 30px", "0px 0px"], {
              ...clamp,
              easing: ease,
            }),
          }}
        >
          Menu bar app for macOS · Cats and dogs welcome
        </Interactive.Div>
        <div style={{ display: "flex", gap: 40, marginTop: 70, alignItems: "flex-end" }}>
          <LineupPet still="stills/mochi.png" species="cat" delay={0} />
          <LineupPet still="stills/dog-cutout.png" species="dog" delay={8} />
          <LineupPet still="stills/mine-cutout.png" species="cat" delay={16} />
        </div>
      </div>
      {/* The music is CC BY 4.0: credited alongside the photo (see CREDITS.md). */}
      <Credits lines={hasMusic() ? [MUSIC.credit, PHOTO_CREDIT] : [PHOTO_CREDIT]} />
    </AbsoluteFill>
  );
};
