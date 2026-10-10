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
import { useLayout } from "../layout";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";

const b = BEATS.moods;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
/** The bezel strip across the top of each card, in points. */
const BAND = 18;

/** Card sizes: three side by side in landscape, three rows in portrait. */
const useSizes = () => {
  const { portrait } = useLayout();
  // Points to pixels; the pet's canvas is cropped at the sides to get it big.
  const s = portrait ? 1.15 : 1.6;
  return { portrait, s, cardW: portrait ? 430 : 500, petW: 400 * s, cardH: (BAND + 240) * s };
};

/** One mood: a slice of screen with Mochi on it, and its label. */
const MoodCard: React.FC<{
  wallpaper: string;
  label: string;
  sub: string;
  children: React.ReactNode;
}> = ({ wallpaper, label, sub, children }) => {
  const frame = useCurrentFrame();
  const { portrait, s, cardW, petW, cardH } = useSizes();
  return (
    <div
      style={{
        display: "flex",
        flexDirection: portrait ? "row" : "column",
        alignItems: "center",
        gap: portrait ? 40 : 34,
        opacity: interpolate(frame, [0, 16], [0, 1], clamp),
        translate: interpolate(frame, [0, 36], [portrait ? "70px 0px" : "0px 70px", "0px 0px"], { ...clamp, easing: ease }),
      }}
    >
      <div
        style={{
          position: "relative",
          width: cardW,
          height: cardH,
          flexShrink: 0,
          borderRadius: 34,
          overflow: "hidden",
          background: wallpaper,
          boxShadow: "0 30px 80px rgba(0,0,0,0.45), inset 0 0 0 1px rgba(255,255,255,0.08)",
        }}
      >
        {/* the top of the screen: bezel, camera and light sensor */}
        <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: BAND * s, background: colors.bezel }}>
          <div
            style={{
              position: "absolute",
              left: cardW / 2 - 4 * s,
              top: (BAND * s) / 2 - 4 * s,
              width: 8 * s,
              height: 8 * s,
              borderRadius: "50%",
              background: "#131A2E",
            }}
          />
          <div
            style={{
              position: "absolute",
              left: cardW / 2 + 20 * s,
              top: (BAND * s) / 2 - 2 * s,
              width: 4 * s,
              height: 4 * s,
              borderRadius: "50%",
              background: "#1A1B20",
            }}
          />
        </div>
        <div style={{ position: "absolute", left: (cardW - petW) / 2, top: BAND * s }}>{children}</div>
      </div>
      <div
        style={{
          textAlign: portrait ? "left" : "center",
          fontFamily,
          color: colors.ink,
          opacity: interpolate(frame, [12, 30], [0, 1], clamp),
        }}
      >
        <div style={{ fontSize: portrait ? 64 : 60, fontWeight: 700, letterSpacing: "-0.03em" }}>{label}</div>
        <div style={{ fontSize: portrait ? 36 : 38, fontWeight: 500, color: colors.inkSoft, marginTop: 8 }}>{sub}</div>
      </div>
    </div>
  );
};

/** Mochi's moods: happy after a pet, gloomy when ignored, asleep when left alone. */
export const Moods: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait, petW } = useSizes();
  return (
    <AbsoluteFill style={{ background: sceneBackground, fontFamily }}>
      <Interactive.Div
        name="Moods title"
        style={{
          position: "absolute",
          top: portrait ? 200 : 90,
          left: 0,
          right: 0,
          textAlign: "center",
          fontSize: portrait ? 96 : 100,
          fontWeight: 700,
          letterSpacing: "-0.04em",
          color: colors.ink,
          opacity: interpolate(frame, [b.title, b.title + 20], [0, 1], clamp),
          translate: interpolate(frame, [b.title, b.title + 36], ["0px 40px", "0px 0px"], { ...clamp, easing: ease }),
        }}
      >
        It has moods
      </Interactive.Div>
      <div
        style={{
          position: "absolute",
          top: portrait ? 400 : 270,
          left: portrait ? 60 : 0,
          right: portrait ? undefined : 0,
          display: "flex",
          flexDirection: portrait ? "column" : "row",
          justifyContent: "center",
          gap: portrait ? 50 : 70,
        }}
      >
        <Sequence from={b.cards} layout="none">
          <MoodCard
            label="Happy"
            sub="bounces after a pet"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(242,153,74,0.55), transparent 70%), linear-gradient(170deg, #3A2540, #1C1420)"
          >
            <PetClip clip="happy" startAt={12} loop width={petW} />
          </MoodCard>
        </Sequence>
        <Sequence from={b.cards + b.stagger} layout="none">
          <MoodCard
            label="Gloomy"
            sub="ignored for days"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(110,130,170,0.35), transparent 70%), linear-gradient(170deg, #262A36, #15171D)"
          >
            <PetClip clip="gloomy" loop width={petW} />
          </MoodCard>
        </Sequence>
        <Sequence from={b.cards + 2 * b.stagger} layout="none">
          <MoodCard
            label="Asleep"
            sub="after 15 min alone"
            wallpaper="radial-gradient(ellipse 90% 80% at 50% 110%, rgba(96,110,220,0.4), transparent 70%), linear-gradient(170deg, #1C1D3A, #0F1020)"
          >
            <PetClip clip="sleepy" loop width={petW} />
          </MoodCard>
        </Sequence>
      </div>
    </AbsoluteFill>
  );
};
