import React from "react";
import {
  AbsoluteFill,
  Easing,
  Interactive,
  Sequence,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { PetClip } from "../components/PetClip";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";

const b = BEATS.moods;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const CARD_W = 500;
/** Points to pixels in the cards: the canvas is cropped at the sides to get the pet big. */
const S = 1.6;
const PET_W = 400 * S;

/** One mood: a slice of screen with the notch and the pet under it, and its label. */
const MoodCard: React.FC<{
  wallpaper: string;
  label: string;
  sub: string;
  children: React.ReactNode;
}> = ({ wallpaper, label, sub, children }) => {
  const frame = useCurrentFrame();
  return (
    <div
      style={{
        width: CARD_W,
        opacity: interpolate(frame, [0, 16], [0, 1], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        }),
        translate: interpolate(frame, [0, 36], ["0px 70px", "0px 0px"], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
          easing: ease,
        }),
      }}
    >
      <div
        style={{
          position: "relative",
          width: CARD_W,
          height: 34 * S + 240 * S,
          borderRadius: 34,
          overflow: "hidden",
          background: wallpaper,
          boxShadow: "0 30px 80px rgba(0,0,0,0.45), inset 0 0 0 1px rgba(255,255,255,0.08)",
        }}
      >
        <div
          style={{
            position: "absolute",
            left: (CARD_W - 200 * S) / 2,
            top: 0,
            width: 200 * S,
            height: 34 * S,
            background: colors.bezel,
            borderRadius: `0 0 ${14 * S}px ${14 * S}px`,
          }}
        />
        <div style={{ position: "absolute", left: (CARD_W - PET_W) / 2, top: 34 * S }}>{children}</div>
      </div>
      <div
        style={{
          marginTop: 34,
          textAlign: "center",
          fontFamily,
          color: colors.ink,
          opacity: interpolate(frame, [12, 30], [0, 1], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          }),
        }}
      >
        <div style={{ fontSize: 60, fontWeight: 700, letterSpacing: "-0.03em" }}>{label}</div>
        <div style={{ fontSize: 38, fontWeight: 500, color: colors.inkSoft, marginTop: 8 }}>{sub}</div>
      </div>
    </div>
  );
};

export const Moods: React.FC = () => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: sceneBackground, fontFamily }}>
      <Interactive.Div
        name="Moods title"
        style={{
          position: "absolute",
          top: 90,
          left: 0,
          right: 0,
          textAlign: "center",
          fontSize: 100,
          fontWeight: 700,
          letterSpacing: "-0.04em",
          color: colors.ink,
          opacity: interpolate(frame, [b.title, b.title + 20], [0, 1], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          }),
          translate: interpolate(frame, [b.title, b.title + 36], ["0px 40px", "0px 0px"], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: ease,
          }),
        }}
      >
        It has moods
      </Interactive.Div>
      <div
        style={{
          position: "absolute",
          top: 270,
          left: 0,
          right: 0,
          display: "flex",
          justifyContent: "center",
          gap: 70,
        }}
      >
        <Sequence from={b.cards} layout="none">
          <MoodCard
            label="Happy"
            sub="bounces after a pet"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(242,153,74,0.55), transparent 70%), linear-gradient(170deg, #3A2540, #1C1420)"
          >
            <PetClip clip="petted" segment="glowing" loop width={PET_W} />
          </MoodCard>
        </Sequence>
        <Sequence from={b.cards + b.stagger} layout="none">
          <MoodCard
            label="Gloomy"
            sub="ignored for days"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(110,130,170,0.35), transparent 70%), linear-gradient(170deg, #262A36, #15171D)"
          >
            <PetClip clip="gloomy" loop width={PET_W} />
          </MoodCard>
        </Sequence>
        <Sequence from={b.cards + 2 * b.stagger} layout="none">
          <MoodCard
            label="Asleep"
            sub="after 15 min alone"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(96,110,220,0.4), transparent 70%), linear-gradient(170deg, #1C1D3A, #0F1020)"
          >
            <PetClip clip="sleepy" loop width={PET_W} />
          </MoodCard>
        </Sequence>
      </div>
    </AbsoluteFill>
  );
};
