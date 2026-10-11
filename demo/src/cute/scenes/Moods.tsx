import React from "react";
import { AbsoluteFill } from "remotion";
import { PetClip } from "../../components/PetClip";
import { PetAt } from "../../components/Pet";
import { ClipName } from "../../components/manifest";
import { useLayout } from "../../layout";
import { Hold, Print, printBox } from "../components/Print";
import { Heading } from "../components/Type";
import { BEATS } from "../timings";
import { door } from "../world";

const b = BEATS.moods;

/** The moods the app really has, each in its own print. */
const MOODS: { clip: ClipName; caption: string; startAt: number; hold: Hold; tilt: number; swing: number }[] = [
  { clip: "happy", caption: "happy after a pet", startAt: 12, hold: "magnet", tilt: -1, swing: -2.6 },
  { clip: "gloomy", caption: "gloomy when left alone", startAt: 0, hold: "mustard", tilt: 0.7, swing: 2.2 },
  { clip: "sleepy", caption: "asleep after 15 min", startAt: 0, hold: "magnet", tilt: -0.6, swing: -2.8 },
];

/** Three prints of Mochi pressed onto the door one after another, a mood in each. */
export const Moods: React.FC = () => {
  const { portrait } = useLayout();
  const L = portrait
    ? {
        // Two side by side, the third centred under them.
        title: { top: 270, size: 104 },
        width: 445,
        window: 380,
        at: [
          { x: 80, y: 450 },
          { x: 555, y: 450 },
          { x: 317, y: 960 },
        ],
        caption: 34,
      }
    : {
        title: { top: 84, size: 120 },
        width: 540,
        window: 440,
        at: [
          { x: 100, y: 282 },
          { x: 690, y: 282 },
          { x: 1280, y: 282 },
        ],
        caption: 40,
      };
  const box = printBox(L.width, L.window);
  const petH = Math.min(L.window * 0.72, box.windowWidth * 0.62);

  return (
    <AbsoluteFill style={{ background: door.enamel }}>
      <Heading at={b.title} size={L.title.size} style={{ left: 0, right: 0, top: L.title.top, textAlign: "center" }}>
        Mochi has moods.
      </Heading>
      {MOODS.map((m, i) => (
        <Print
          key={m.clip}
          at={b.prints + i * b.stagger}
          x={L.at[i].x}
          y={L.at[i].y}
          width={L.width}
          windowHeight={L.window}
          tilt={m.tilt}
          swing={m.swing}
          hold={m.hold}
          caption={m.caption}
          captionAt={b.prints + i * b.stagger + 26}
          captionSize={L.caption}
        >
          <PetAt clip={m.clip} cx={box.windowWidth / 2} feetY={L.window - petH * 0.07} height={petH}>
            {(w) => <PetClip clip={m.clip} loop startAt={m.startAt} width={w} />}
          </PetAt>
        </Print>
      ))}
    </AbsoluteFill>
  );
};
