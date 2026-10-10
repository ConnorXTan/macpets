import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Bag } from "../components/Bag";
import { PaintedHand, handCover, handGlide, handHeightFor } from "../components/Hand";
import { Laptop, laptop } from "../components/Laptop";
import { Panel, Row } from "../components/Panel";
import { PetClip } from "../components/PetClip";
import { PetAt } from "../components/Pet";
import { PurrGlyph, SensorGlyph, XPGlyph } from "../components/Pictograms";
import { useClip } from "../components/manifest";
import { useLayout } from "../layout";
import { display, ink, text } from "../world";
import { BEATS, FPS } from "../timings";

const b = BEATS.guide;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** Mochi's level as the guide counts it: one XP a second from when petting starts (XPReporter's rate). */
const START_XP = 240;
const LEVEL_XP = 500;

const STEPS = [
  { text: "Cover the light sensor by the camera", glyph: SensorGlyph, from: b.steps, until: b.dark + 14 },
  { text: "Mochi purrs, with hearts", glyph: PurrGlyph, from: b.dark + 14, until: b.dark + 60 },
  { text: "+1 XP every second you pet", glyph: XPGlyph, from: b.dark + 60, until: Infinity },
];

const Step: React.FC<{
  n: number;
  label: string;
  glyph: React.FC<{ size: number }>;
  active: boolean;
  at: number;
  size: number;
  children?: React.ReactNode;
}> = ({
  n,
  label,
  glyph: Glyph,
  active,
  at,
  size,
  children,
}) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  return (
    <Row
      last={n === 3}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: size * 0.4,
        padding: `${size * 0.55}px ${size * 0.6}px`,
        background: active ? ink.yellow : ink.white,
        opacity: interpolate(t, [0, 10], [0, 1], clamp),
        translate: `0px ${interpolate(t, [0, 18], [20, 0], { ...clamp, easing: Easing.bezier(0.16, 1, 0.3, 1) })}px`,
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: size * 0.6 }}>
        <div
          style={{
            flexShrink: 0,
            width: size * 2,
            height: size * 2,
            borderRadius: "50%",
            background: ink.navy,
            color: ink.white,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            fontFamily: display,
            fontSize: size * 1.3,
          }}
        >
          {n}
        </div>
        <div style={{ flex: 1, fontFamily: text, fontWeight: 700, fontSize: size * 1.1, lineHeight: 1.08, color: ink.navy }}>{label}</div>
        <Glyph size={size * 2} />
      </div>
      {children}
    </Row>
  );
};

/** The XP readout under step three: the count, the level, the bar filling. */
const XPReadout: React.FC<{ size: number }> = ({ size }) => {
  const frame = useCurrentFrame();
  const points = Math.max(0, Math.floor((frame - b.dark) / FPS));
  const xp = START_XP + points;
  const bump = interpolate((frame - b.dark) % FPS, [0, 6, 14], [1.12, 1.12, 1], clamp);
  return (
    <div style={{ display: "flex", alignItems: "center", gap: size * 0.7, paddingLeft: size * 2.6 }}>
      <div
        style={{
          fontFamily: display,
          fontSize: size * 2.2,
          lineHeight: 1,
          color: ink.navy,
          fontVariantNumeric: "tabular-nums",
          scale: String(points > 0 ? bump : 1),
          transformOrigin: "left center",
        }}
      >
        {xp} XP
      </div>
      <div style={{ flex: 1 }}>
        <div style={{ fontFamily: text, fontWeight: 700, fontSize: size * 0.8, color: ink.navy }}>
          Mochi, level 3
        </div>
        <div style={{ marginTop: size * 0.25, height: size * 0.42, border: `3px solid ${ink.navy}`, background: ink.white }}>
          <div style={{ height: "100%", width: `${(100 * xp) / LEVEL_XP}%`, background: ink.orange }} />
        </div>
      </div>
    </div>
  );
};

/**
 * The bag's petting guide: three steps that light up as the demonstration
 * beside them does each one, the last counting XP a point a second.
 */
export const Guide: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait, height } = useLayout();
  const petted = useClip("petted").segment("petted");
  const g = portrait ? laptop(140, 330, 800) : laptop(1010, 380, 820);
  const pet = portrait ? { cx: 540, feetY: 880, h: 330 } : { cx: 1420, feetY: 1072, h: 320 };
  const tipY = g.sensor.y + g.bezel * 0.9;
  const handH = handHeightFor(tipY) + 24;
  const size = 40;
  const active = (i: number) => frame >= STEPS[i].from && frame < STEPS[i].until;

  const demo = (
    <>
      <Laptop g={g} frameHeight={height} />
      <PetAt clip="petted" cx={pet.cx} feetY={pet.feetY} height={pet.h}>
        {(w) => <PetClip clip="petted" startAt={petted.from - b.dark} width={w} />}
      </PetAt>
      <PaintedHand
        tipX={g.sensor.x}
        tipY={tipY}
        height={handH}
        cover={handCover(frame, b)}
        glide={handGlide(frame, b.dark)}
      />
    </>
  );

  const panel = (
    <Panel
      title="Petting guide"
      titleSize={portrait ? 50 : 54}
      style={portrait ? { left: 50, top: 930, width: 980 } : { left: 90, top: 140, width: 860 }}
    >
      {STEPS.map((s, i) => (
        <Step key={s.text} n={i + 1} label={s.text} glyph={s.glyph} active={active(i)} at={b.steps + i * b.stagger} size={size}>
          {i === 2 ? <XPReadout size={size} /> : null}
        </Step>
      ))}
    </Panel>
  );

  return (
    <Bag>
      {demo}
      {panel}
    </Bag>
  );
};
