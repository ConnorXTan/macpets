import React from "react";
import { Easing, Img, interpolate, staticFile, useCurrentFrame } from "remotion";
import { Bag } from "../components/Bag";
import { Burst } from "../components/Burst";
import { Panel } from "../components/Panel";
import { Headline } from "../components/Type";
import { useLayout } from "../layout";
import { display, ink, outlined, text } from "../world";
import { BEATS } from "../timings";

const b = BEATS.chart;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

type Player = { name: string; pet: string; still: string; me?: boolean };

/** A friend's Mochi, and the owner's own cat, Louie (his cut-out from the app). */
const MAYA: Player = { name: "maya", pet: "Mochi", still: "stills/mochi.png" };
const YOU: Player = { name: "connortan", pet: "Louie", still: "stills/mine-cutout.png", me: true };

/** A round die-cut window with the player's pet in it. */
const Avatar: React.FC<{ still: string; size: number }> = ({ still, size }) => (
  <div
    style={{
      flexShrink: 0,
      width: size,
      height: size,
      borderRadius: "50%",
      background: ink.screen,
      border: `${Math.round(size * 0.05)}px solid ${ink.white}`,
      outline: `4px solid ${ink.navy}`,
      overflow: "hidden",
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
      boxSizing: "border-box",
    }}
  >
    <Img src={staticFile(still)} style={{ width: size * 0.86, height: size * 0.86, objectFit: "contain" }} />
  </div>
);

const ROW = 250;

/** One player on the chart, at `slot` (0 = first place; fractional while moving). */
const PlayerRow: React.FC<{ p: Player; xp: number; slot: number; size: number; children?: React.ReactNode }> = ({
  p,
  xp,
  slot,
  size,
  children,
}) => (
  <div
    style={{
      position: "absolute",
      left: 0,
      right: 0,
      top: slot * ROW,
      height: ROW,
      display: "flex",
      alignItems: "center",
      gap: size * 0.55,
      padding: `0 ${size * 0.8}px 0 ${size * 3.4}px`,
      background: p.me ? ink.yellow : ink.white,
      borderBottom: `3px solid ${ink.navy}`,
      boxSizing: "border-box",
      zIndex: p.me ? 2 : 1,
      overflow: "hidden",
    }}
  >
    <Avatar still={p.still} size={size * 3.2} />
    <div style={{ flex: 1, minWidth: 0 }}>
      <div style={{ display: "flex", alignItems: "center", gap: size * 0.4, fontFamily: text, fontWeight: 700, fontSize: size * 1.35, color: ink.navy, lineHeight: 1.05 }}>
        {p.name}
        {p.me ? (
          <span style={{ fontFamily: text, fontWeight: 700, fontSize: size * 0.6, color: ink.white, background: ink.navy, padding: `${size * 0.12}px ${size * 0.35}px`, borderRadius: 6, letterSpacing: "0.06em" }}>
            YOU
          </span>
        ) : null}
      </div>
      <div style={{ fontFamily: text, fontWeight: 600, fontSize: size * 0.9, color: ink.navySoft, marginTop: size * 0.1 }}>{p.pet}</div>
    </div>
    <div style={{ fontFamily: display, fontSize: size * 2.1, color: ink.navy, fontVariantNumeric: "tabular-nums", lineHeight: 1 }}>
      {xp.toLocaleString("en-US")}
    </div>
    {children}
  </div>
);

/** "+1"s rising beside your score while it climbs, kept inside your own row. */
const Pluses: React.FC<{ size: number; lane: number[] }> = ({ size, lane }) => {
  const frame = useCurrentFrame();
  const born: number[] = [];
  for (let t = b.climb; t < b.climbEnd; t += 14) born.push(t);
  return (
    <>
      {born.map((t, i) => {
        const age = frame - t;
        if (age < 0 || age > 40) return null;
        const k = age / 40;
        return (
          <div
            key={t}
            style={{
              position: "absolute",
              right: lane[i % lane.length],
              top: ROW * 0.6 - ROW * 0.5 * Easing.out(Easing.quad)(k),
              fontFamily: display,
              fontSize: size * 1.4,
              lineHeight: 1,
              ...outlined(Math.round(size * 0.2)),
              opacity: interpolate(age, [0, 5, 28, 40], [0, 1, 1, 0], clamp),
              zIndex: 3,
            }}
          >
            +1
          </div>
        );
      })}
    </>
  );
};

/**
 * The comparison chart on the back of the pack: this week's board between
 * two friends. Louie's score climbs past Mochi's, the rows trade places,
 * and a "New #1" sticker slaps on.
 */
export const Chart: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const size = 40;
  const you = Math.round(interpolate(frame, [b.climb, b.climbEnd], [1980, 2460], { ...clamp, easing: Easing.bezier(0.65, 0, 0.35, 1) }));
  const swap = interpolate(frame, [b.swap, b.swap + 30], [0, 1], { ...clamp, easing: Easing.bezier(0.3, 1.5, 0.5, 1) });
  // The chart jolts as the new number one lands.
  const shake = interpolate(frame, [b.burst, b.burst + 16], [1, 0], clamp) * Math.sin((frame - b.burst) * 1.9) * 12;
  const panel = portrait ? { left: 50, top: 680, width: 980 } : { left: 300, top: 270, width: 1260 };
  const panelIn = interpolate(frame, [b.panel, b.panel + 20], [0, 1], { ...clamp, easing: Easing.bezier(0.16, 1, 0.3, 1) });
  // Louie, oversized, rises from the bottom of the pack as he takes first place.
  const louieIn = interpolate(frame, [b.burst - 10, b.burst + 18], [1, 0], { ...clamp, easing: Easing.bezier(0.3, 1.35, 0.5, 1) });
  const louie = portrait ? { left: 90, top: 1300, width: 900 } : { left: 1170, top: 776, width: 750 };

  return (
    <Bag>
      {portrait ? (
        <Headline at={b.title} size={136} style={{ left: 0, right: 0, top: 250, textAlign: "center" }}>
          Race your
          <br />
          friends
        </Headline>
      ) : (
        <Headline at={b.title} size={128} style={{ left: 0, right: 0, top: 96, textAlign: "center" }}>
          Race your friends
        </Headline>
      )}
      <Img
        src={staticFile(YOU.still)}
        style={{
          position: "absolute",
          ...louie,
          translate: `0px ${louieIn * (portrait ? 700 : 420)}px`,
          filter: "drop-shadow(0 10px 14px rgba(29, 53, 87, 0.35))",
        }}
      />
      <div style={{ position: "absolute", inset: 0, translate: `${shake}px ${interpolate(panelIn, [0, 1], [60, 0])}px`, opacity: panelIn }}>
        <Panel title="This week's board" aside="XP" titleSize={portrait ? 46 : 50} style={panel}>
          <div style={{ position: "relative", height: 2 * ROW }}>
            {/* the places stay put; the players move */}
            {[1, 2].map((n, i) => (
              <div
                key={n}
                style={{
                  position: "absolute",
                  left: size * 0.7,
                  top: i * ROW + ROW / 2 - size * 1.3,
                  fontFamily: display,
                  fontSize: size * 2.6,
                  lineHeight: 1,
                  color: ink.navy,
                  zIndex: 4,
                }}
              >
                {n}
              </div>
            ))}
            <PlayerRow p={MAYA} xp={2410} slot={swap} size={size} />
            <PlayerRow p={YOU} xp={you} slot={1 - swap} size={size}>
              {/* in the gap between your name and your score */}
              <Pluses size={portrait ? size * 0.85 : size} lane={portrait ? [266, 304] : [282, 330, 378]} />
            </PlayerRow>
          </div>
        </Panel>
      </div>
      <Burst
        at={b.burst}
        size={portrait ? 260 : 290}
        fontSize={portrait ? 60 : 66}
        angle={10}
        style={portrait ? { left: 800, top: 470 } : { left: 1590, top: 360 }}
      >
        New
        <br />
        #1!
      </Burst>
    </Bag>
  );
};
