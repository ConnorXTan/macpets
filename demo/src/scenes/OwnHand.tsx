import React from "react";
import { AbsoluteFill, Easing, Img, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";

const b = BEATS.ownHand;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** The camera's view: a rounded viewfinder with a dashed hand to line up with. */
const Viewfinder: React.FC = () => {
  const frame = useCurrentFrame();
  const shown = interpolate(frame, [b.cameraIn, b.cameraIn + 24], [0, 1], { ...clamp, easing: ease });
  const gone = interpolate(frame, [b.shutter + 6, b.shutter + 26], [1, 0], clamp);
  // The guide outline turns green once the hand lines up.
  const ready = interpolate(frame, [b.ready, b.ready + 10], [0, 1], clamp);
  const count = frame < b.ready + 20 ? "" : frame < b.ready + 50 ? "3" : frame < b.ready + 80 ? "2" : frame < b.shutter ? "1" : "";
  const prompt = frame < b.ready ? "Hold up your hand, back towards the camera" : "Hold still…";
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        width: 620,
        height: 560,
        borderRadius: 40,
        overflow: "hidden",
        background: "radial-gradient(ellipse at 50% 40%, #3a3346, #17141d 75%)",
        boxShadow: "0 40px 90px rgba(0,0,0,0.5), inset 0 0 0 1px rgba(255,255,255,0.08)",
        opacity: shown * gone,
        scale: String(0.94 + 0.06 * shown),
      }}
    >
      {/* The guide: a hand's outline, fingers up. */}
      <Img
          src={staticFile("stills/hand-medium.png")}
          style={{
            position: "absolute",
            left: 310 - 120,
            top: 60,
            height: 400,
            rotate: "180deg",
            opacity: 0.22 + 0.2 * ready,
            filter: `brightness(0) invert(1) drop-shadow(0 0 0 ${ready > 0.5 ? colors.mint : "#fff"})`,
          }}
        />
      <div
        style={{
          position: "absolute",
          inset: 24,
          borderRadius: 28,
          border: `3px dashed ${ready > 0.5 ? colors.mint : "rgba(255,255,255,0.35)"}`,
        }}
      />
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          bottom: 40,
          textAlign: "center",
          fontFamily,
          fontSize: 26,
          fontWeight: 600,
          color: ready > 0.5 ? colors.mint : colors.ink,
        }}
      >
        {prompt}
      </div>
      <div
        style={{
          position: "absolute",
          inset: 0,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          fontFamily,
          fontSize: 200,
          fontWeight: 800,
          color: colors.ink,
          textShadow: "0 10px 40px rgba(0,0,0,0.6)",
        }}
      >
        {count}
      </div>
      {/* Shutter flash. */}
      <AbsoluteFill
        style={{
          background: "white",
          opacity: interpolate(frame, [b.shutter, b.shutter + 2, b.shutter + 18], [0, 0.9, 0], clamp),
        }}
      />
    </div>
  );
};

/** The painted hands, fanned out: yours first, then the same hand in other skin tones. */
const PaintedHands: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const hands = [
    { file: "hand-medium.png", x: 0, rot: 0, at: b.painted },
    { file: "hand-fair.png", x: -230, rot: -10, at: b.fan },
    { file: "hand-deep.png", x: 230, rot: 10, at: b.fan + 8 },
  ];
  return (
    <>
      {[hands[1], hands[2], hands[0]].map((h) => {
        const s = spring({ frame: frame - h.at, fps, config: { damping: 14, mass: 0.8 } });
        return (
          <Img
            key={h.file}
            src={staticFile(`stills/${h.file}`)}
            style={{
              position: "absolute",
              left: 310 - 150 + h.x * s,
              top: 40 + 30 * (1 - s),
              height: 480,
              opacity: Math.min(1, s * 1.4),
              rotate: `${h.rot * s}deg`,
              scale: String(0.85 + 0.15 * s),
              filter: "drop-shadow(0 24px 40px rgba(0,0,0,0.45))",
            }}
          />
        );
      })}
    </>
  );
};

/** "A hand of your own": the camera lines your hand up, then paints it in your skin tone. */
export const OwnHand: React.FC = () => {
  const frame = useCurrentFrame();
  const textIn = interpolate(frame, [b.title, b.title + 30], [0, 1], { ...clamp, easing: ease });
  return (
    <AbsoluteFill style={{ background: sceneBackground, fontFamily }}>
      <div
        style={{
          position: "absolute",
          left: 150,
          top: 330,
          width: 760,
          color: colors.ink,
          opacity: textIn,
          translate: `0px ${30 * (1 - textIn)}px`,
        }}
      >
        <div style={{ fontSize: 92, fontWeight: 800, letterSpacing: "-0.04em", lineHeight: 1.02 }}>
          A hand of
          <br />
          your own
        </div>
        <div style={{ marginTop: 28, fontSize: 36, fontWeight: 500, color: colors.inkSoft, lineHeight: 1.35 }}>
          Show it to the camera, or pick a photo.
          <br />
          It's painted in your skin tone.
        </div>
      </div>
      <div style={{ position: "absolute", left: 1080, top: 250, width: 620, height: 560 }}>
        <Viewfinder />
        <PaintedHands />
      </div>
    </AbsoluteFill>
  );
};
