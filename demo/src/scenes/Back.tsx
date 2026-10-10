import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Bag } from "../components/Bag";
import { Burst } from "../components/Burst";
import { Credits } from "../components/Credits";
import { PetClip } from "../components/PetClip";
import { PetAt } from "../components/Pet";
import { Headline } from "../components/Type";
import { MUSIC, hasMusic } from "../audio";
import { useLayout } from "../layout";
import { heavy, ink, lift, text } from "../world";
import { BEATS } from "../timings";

const b = BEATS.back;
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const URL = "macpets-site.vercel.app";

/**
 * The pack's last panel: the name again, Mochi bouncing in the die-cut
 * window, and the one thing to remember, where to get it.
 */
export const Back: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const L = portrait
    ? {
        title: { size: 200, top: 200 },
        win: { left: 90, top: 450, width: 900, height: 640 },
        pet: 400,
        band: { top: 1140, height: 300, url: 66, small: 34 },
        burst: { left: 730, top: 410, size: 290, font: 52 },
      }
    : {
        title: { size: 220, top: 72 },
        win: { left: 520, top: 320, width: 880, height: 470 },
        pet: 340,
        band: { top: 830, height: 170, url: 64, small: 30 },
        burst: { left: 1320, top: 300, size: 300, font: 54 },
      };
  const frameW = 16;

  // The window is punched out and Mochi settles into it.
  const win = interpolate(frame - b.window, [0, 20], [0, 1], { ...clamp, easing: Easing.bezier(0.16, 1, 0.3, 1) });
  // The band slides in from the side, like a strip label.
  const band = interpolate(frame - b.url, [0, 22], [1, 0], { ...clamp, easing: Easing.bezier(0.16, 1, 0.3, 1) });

  return (
    <Bag>
      <Headline at={b.title} size={L.title.size} style={{ left: 0, right: 0, top: L.title.top, textAlign: "center" }}>
        Mac Pets
      </Headline>

      {/* the die-cut window, Mochi happy behind it */}
      <div
        style={{
          position: "absolute",
          ...L.win,
          borderRadius: 36,
          background: ink.screen,
          border: `${frameW}px solid ${ink.white}`,
          outline: `6px solid ${ink.navy}`,
          boxShadow: lift,
          overflow: "hidden",
          boxSizing: "border-box",
          opacity: interpolate(win, [0, 0.3], [0, 1], clamp),
          scale: String(interpolate(win, [0, 1], [0.88, 1])),
        }}
      >
        <PetAt
          clip="happy"
          cx={L.win.width / 2 - frameW}
          feetY={L.win.height - frameW * 2 - L.pet * 0.1}
          height={L.pet}
        >
          {(w) => <PetClip clip="happy" loop startAt={12} width={w} />}
        </PetAt>
      </div>

      {/* where to get it, on a navy strip across the pack */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: L.band.top,
          height: L.band.height,
          background: ink.navy,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          gap: L.band.small * 0.35,
          translate: `${band * -100}% 0px`,
        }}
      >
        {portrait ? (
          <div style={{ fontFamily: text, fontWeight: 800, fontSize: L.band.small * 1.3, color: ink.yellow }}>Get it at</div>
        ) : null}
        <div style={{ fontFamily: heavy, fontSize: L.band.url, color: ink.white, lineHeight: 1.05 }}>
          {portrait ? URL : `Get it at ${URL}`}
        </div>
        <div style={{ fontFamily: text, fontWeight: 700, fontSize: L.band.small, color: ink.screen }}>
          For MacBooks with Apple silicon, macOS 14 or later
        </div>
      </div>

      <Burst at={b.burst} size={L.burst.size} fontSize={L.burst.font} angle={8} style={{ left: L.burst.left, top: L.burst.top }}>
        Mochi
        <br />
        included
      </Burst>

      {hasMusic() ? (
        <Credits
          lines={[MUSIC.credit]}
          style={portrait ? { right: 0, left: 0, bottom: undefined, top: L.band.top + L.band.height + 24, textAlign: "center" } : undefined}
        />
      ) : null}
    </Bag>
  );
};
