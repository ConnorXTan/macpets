import React from "react";
import { AbsoluteFill, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { PetClip } from "../../components/PetClip";
import { PetAt } from "../../components/Pet";
import { useLayout } from "../../layout";
import { PawTrail } from "../components/PawTrail";
import { Print, printBox } from "../components/Print";
import { Heading, Lead } from "../components/Type";
import { BEATS } from "../timings";
import { clamp, door } from "../world";

const b = BEATS.hello;

/** Where Mochi's footprints walk, and how many there are (the soundtrack reads this too). */
export const helloTrail = (portrait: boolean) =>
  portrait
    ? { from: { x: -30, y: 1760 }, to: { x: 250, y: 1400 }, steps: 9 }
    : { from: { x: -40, y: 1040 }, to: { x: 620, y: 900 }, steps: 11 };

/**
 * The door, and Mochi's footprints leading to a print of him. He pops up
 * into it from below, the name lands over him and the caption is written in.
 */
export const Hello: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { portrait } = useLayout();
  const L = portrait
    ? { title: { top: 300, size: 168 }, lead: { top: 505, size: 50 }, print: { x: 150, y: 650, width: 780, window: 540 }, pet: 400, caption: 52, paw: 64 }
    : { title: { top: 64, size: 168 }, lead: { top: 254, size: 52 }, print: { x: 660, y: 352, width: 600, window: 408 }, pet: 300, caption: 46, paw: 56 };
  const box = printBox(L.print.width, L.print.window);
  const trail = helloTrail(portrait);
  // Mochi pops up into the print and bounces to a stop.
  const peek = spring({ frame: frame - b.peek, fps, config: { damping: 9, stiffness: 120, mass: 0.7 } });

  return (
    <AbsoluteFill style={{ background: door.enamel }}>
      <PawTrail {...trail} at={b.trail} every={b.every} size={L.paw} color={door.paw} />
      <Heading at={b.title} size={L.title.size} style={{ left: 0, right: 0, top: L.title.top, textAlign: "center" }}>
        Mac Pets
      </Heading>
      <Lead at={b.lead} size={L.lead.size} style={{ left: 0, right: 0, top: L.lead.top, textAlign: "center" }}>
        A pet that lives on your Mac.
      </Lead>
      <Print
        at={b.print}
        x={L.print.x}
        y={L.print.y}
        width={L.print.width}
        windowHeight={L.print.window}
        tilt={-1}
        swing={-2.6}
        caption="meet Mochi"
        captionAt={b.caption}
        captionSize={L.caption}
      >
        <div
          style={{
            position: "absolute",
            inset: 0,
            translate: `0px ${interpolate(peek, [0, 1], [L.print.window, 0])}px`,
            opacity: interpolate(frame - b.peek, [0, 4], [0, 1], clamp),
          }}
        >
          <PetAt clip="idle" cx={box.windowWidth / 2} feetY={L.print.window - L.pet * 0.08} height={L.pet}>
            {(w) => <PetClip clip="idle" loop startAt={-b.peek} width={w} />}
          </PetAt>
        </div>
      </Print>
    </AbsoluteFill>
  );
};
