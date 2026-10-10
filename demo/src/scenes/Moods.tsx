import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Bag, Crimp } from "../components/Bag";
import { PetClip } from "../components/PetClip";
import { PetAt } from "../components/Pet";
import { ClipName } from "../components/manifest";
import { CloudGlyph, HeartGlyph, MoonGlyph } from "../components/Pictograms";
import { Headline } from "../components/Type";
import { useLayout } from "../layout";
import { display, ink, lift, outlined, text } from "../world";
import { BEATS } from "../timings";

const b = BEATS.moods;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

type Variety = {
  clip: ClipName;
  name: string;
  sub: string;
  color: string;
  deep: string;
  inkOn: string;
  glyph: React.FC<{ size: number }>;
  startAt?: number;
};

/** The moods the app really has, each on its own variety of the bag. */
const VARIETIES: Variety[] = [
  { clip: "happy", name: "Happy", sub: "bounces after a pet", color: ink.yellow, deep: "#E5B523", inkOn: ink.navy, glyph: HeartGlyph, startAt: 12 },
  { clip: "gloomy", name: "Gloomy", sub: "left alone too long", color: ink.gloomy, deep: "#58698A", inkOn: ink.white, glyph: CloudGlyph },
  { clip: "sleepy", name: "Asleep", sub: "after 15 min alone", color: ink.asleep, deep: "#1F2D57", inkOn: ink.white, glyph: MoonGlyph },
];

/** One variety: a small bag in the mood's colour, Mochi in its window, the mood's name printed on it. */
const VarietyBag: React.FC<{ v: Variety; at: number; w: number; h: number; x: number; y: number; nameSize: number }> = ({
  v,
  at,
  w,
  h,
  x,
  y,
  nameSize,
}) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  // Dropped onto the shelf: falls in, lands with a small squash.
  const drop = interpolate(t, [0, 22], [-1, 0], { ...clamp, easing: Easing.bezier(0.5, 0, 0.75, 0) });
  const squash = interpolate(t, [22, 27, 36], [1, 0.94, 1], clamp);
  const win = { left: w * 0.08, top: h * 0.11, width: w * 0.84, height: h * 0.56 };
  const rim = Math.round(w * 0.022);
  // As big as the window allows, with room over his head for the bounce.
  const petH = Math.min(win.height * 0.74, (win.width - 2 * rim) * 1.05);
  const badge = Math.round(w * 0.3);
  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        width: w,
        height: h,
        translate: `0px ${drop * (y + h + 40)}px`,
        scale: `1 ${squash}`,
        transformOrigin: "50% 100%",
      }}
    >
      <div
        style={{
          position: "absolute",
          inset: 0,
          borderRadius: w * 0.06,
          background: v.color,
          border: `6px solid ${ink.navy}`,
          boxShadow: lift,
          overflow: "hidden",
          boxSizing: "border-box",
        }}
      >
        <Crimp color={v.color} deep={v.deep} height={h * 0.06} />
        {/* the die-cut window, with Mochi in this mood behind it */}
        <div
          style={{
            position: "absolute",
            ...win,
            borderRadius: w * 0.05,
            background: ink.screen,
            border: `${rim}px solid ${ink.white}`,
            outline: `4px solid ${ink.navy}`,
            overflow: "hidden",
            boxSizing: "border-box",
          }}
        >
          <PetAt clip={v.clip} cx={win.width / 2 - rim} feetY={win.height - rim * 2 - petH * 0.06} height={petH}>
            {(width) => <PetClip clip={v.clip} loop startAt={v.startAt ?? 0} width={width} />}
          </PetAt>
        </div>
        {/* the variety's pictogram, printed on a white roundel over the window's corner */}
        <div
          style={{
            position: "absolute",
            left: win.left + win.width - badge * 0.8,
            top: win.top - badge * 0.3,
            width: badge,
            height: badge,
            borderRadius: "50%",
            background: ink.white,
            border: `4px solid ${ink.navy}`,
            boxSizing: "border-box",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <v.glyph size={badge * 0.62} />
        </div>
        <div style={{ position: "absolute", left: 0, right: 0, top: h * 0.71, textAlign: "center" }}>
          <div
            style={{
              fontFamily: display,
              fontSize: nameSize,
              lineHeight: 1,
              textTransform: "uppercase",
              ...(v.inkOn === ink.white ? outlined(Math.round(nameSize * 0.08)) : { color: ink.navy }),
            }}
          >
            {v.name}
          </div>
          <div
            style={{
              marginTop: nameSize * 0.18,
              padding: `0 ${w * 0.06}px`,
              fontFamily: text,
              fontWeight: 700,
              fontSize: nameSize * 0.4,
              lineHeight: 1.15,
              color: v.inkOn,
            }}
          >
            {v.sub}
          </div>
        </div>
      </div>
    </div>
  );
};

/** "Available in 3 moods": three varieties of the bag land on a shelf, one per mood. */
export const Moods: React.FC = () => {
  const { portrait } = useLayout();
  const bag = portrait ? { w: 310, h: 760, y: 560, xs: [45, 385, 725], name: 58, shelf: 1320 } : { w: 470, h: 640, y: 286, xs: [165, 725, 1285], name: 84, shelf: 926 };
  return (
    <Bag>
      {portrait ? (
        <Headline at={b.title} size={128} style={{ left: 0, right: 0, top: 240, textAlign: "center" }}>
          Available in
          <br />3 moods
        </Headline>
      ) : (
        <Headline at={b.title} size={124} style={{ left: 0, right: 0, top: 96, textAlign: "center" }}>
          Available in 3 moods
        </Headline>
      )}
      {/* the shelf they stand on */}
      <div style={{ position: "absolute", left: 0, right: 0, top: bag.shelf, height: 26, background: ink.navy }} />
      {VARIETIES.map((v, i) => (
        <VarietyBag key={v.name} v={v} at={b.bags + i * b.stagger} w={bag.w} h={bag.h} x={bag.xs[i]} y={bag.y} nameSize={bag.name} />
      ))}
    </Bag>
  );
};
