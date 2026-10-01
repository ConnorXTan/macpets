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
import { loadFont } from "@remotion/google-fonts/Caveat";

const handwriting = loadFont("normal", { weights: ["600"], subsets: ["latin"] }).fontFamily;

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

/**
 * A scribbled note under the user's own cat: "my cat" and a curved arrow
 * up to it, written on after the line-up lands.
 */
const MyCatNote: React.FC = () => {
  const frame = useCurrentFrame();
  const t = b.pets + 16 + 34;
  const write = interpolate(frame, [t, t + 22], [0, 1], { ...clamp, easing: Easing.out(Easing.quad) });
  const draw = interpolate(frame, [t + 16, t + 40], [0, 1], { ...clamp, easing: Easing.inOut(Easing.quad) });
  const head = interpolate(frame, [t + 38, t + 46], [0, 1], clamp);
  const ink = colors.ink;
  // In the box below the pet: the text to the lower left, the arrow
  // curving from its end up to the cat's belly.
  return (
    <div style={{ position: "absolute", left: -170, top: PET_H + 4, width: 400, height: 120, pointerEvents: "none" }}>
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 46,
          fontFamily: handwriting,
          fontWeight: 600,
          fontSize: 52,
          color: ink,
          rotate: "-6deg",
          whiteSpace: "nowrap",
          clipPath: `inset(-20% ${100 - 100 * write}% -20% -5%)`,
        }}
      >
        my cat
      </div>
      <svg width={400} height={120} style={{ position: "absolute", left: 0, top: 0, overflow: "visible" }}>
        <path
          d="M 150 78 C 210 92, 268 70, 272 6"
          fill="none"
          stroke={ink}
          strokeWidth={4}
          strokeLinecap="round"
          pathLength={1}
          strokeDasharray={1}
          strokeDashoffset={1 - draw}
        />
        <path
          d="M 258 22 L 272 2 L 285 23"
          fill="none"
          stroke={ink}
          strokeWidth={4}
          strokeLinecap="round"
          strokeLinejoin="round"
          opacity={head}
        />
      </svg>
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
          <div style={{ position: "relative" }}>
            <LineupPet still="stills/mine-cutout.png" species="cat" delay={16} />
            <MyCatNote />
          </div>
        </div>
      </div>
      {/* The music is CC BY 4.0: credited alongside the photo (see CREDITS.md). */}
      <Credits lines={hasMusic() ? [MUSIC.credit, PHOTO_CREDIT] : [PHOTO_CREDIT]} />
    </AbsoluteFill>
  );
};
