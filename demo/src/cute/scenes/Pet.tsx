import React from "react";
import { AbsoluteFill, Easing, interpolate, useCurrentFrame } from "remotion";
import { PaintedHand, handCover, handGlide } from "../../components/Hand";
import { PetClip } from "../../components/PetClip";
import { PetAt } from "../../components/Pet";
import { useClip } from "../../components/manifest";
import { useLayout } from "../../layout";
import { LabelTape } from "../components/Objects";
import { Print, printBox } from "../components/Print";
import { Meter, ScreenTop, screenTop } from "../components/Screen";
import { Heading, Lead, MarkerArrow, Note } from "../components/Type";
import { BEATS } from "../timings";
import { clamp, door } from "../world";

const b = BEATS.pet;

/**
 * Petting, on the Mac itself (the app's peach room): a print of the top of
 * the screen with Mochi on it. A marker note points out the light sensor,
 * the app's painted hand comes down over it, the meter fills past its tick
 * and Mochi purrs, hearts and all.
 */
export const Pet: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const petted = useClip("petted").segment("petted");
  const print = portrait ? { x: 70, y: 210, width: 940, window: 640 } : { x: 860, y: 150, width: 940, window: 640 };
  const box = printBox(print.width, print.window);
  const g = screenTop(box.windowWidth);
  const cover = handCover(frame, b);
  // The meter: the room's light, then the hand's shade past the tick, wavering as it strokes.
  const level = interpolate(cover, [0, 1], [0.14, 0.9]) + (frame > b.dark ? Math.sin((frame - b.dark) / 13) * 0.03 : 0);
  const xpIn = interpolate(frame - b.xp, [0, 16], [0, 1], { ...clamp, easing: Easing.bezier(0.34, 1.56, 0.64, 1) });
  const sensor = { x: print.x + box.border + g.sensor.x, y: print.y + box.border + g.sensor.y };
  const noteTop = g.bezel + g.menu + 112;

  return (
    <AbsoluteFill style={{ background: door.wash }}>
      <Print
        at={b.print}
        x={print.x}
        y={print.y}
        width={print.width}
        windowHeight={print.window}
        tilt={portrait ? 0.6 : 0.8}
        swing={2.4}
        hold="magnets"
        caption="Mochi, on my Mac"
        captionAt={b.print + 34}
        captionSize={52}
      >
        <ScreenTop width={box.windowWidth} />
        <PetAt clip="petted" cx={box.windowWidth * 0.71} feetY={print.window - 26} height={330}>
          {(w) => <PetClip clip="petted" startAt={petted.from - b.dark} width={w} />}
        </PetAt>
        <Note at={b.note} size={44} style={{ left: g.sensor.x - 318, top: noteTop }}>
          light sensor
        </Note>
        <MarkerArrow
          at={b.note + 14}
          width={box.windowWidth}
          height={print.window}
          stroke={6}
          d={`M ${g.sensor.x - 60} ${noteTop - 4} C ${g.sensor.x - 30} ${noteTop - 30}, ${g.sensor.x - 4} ${noteTop - 60}, ${g.sensor.x} ${g.bezel + 14}`}
          head={`M ${g.sensor.x - 20} ${g.bezel + 38} L ${g.sensor.x} ${g.bezel + 12} L ${g.sensor.x + 22} ${g.bezel + 34}`}
          style={{ left: 0, top: 0 }}
        />
        <Meter width={460} level={level} style={{ left: 30, top: print.window - 30 - 92 }} />
        {/* the screen dims a touch under the hand's shade */}
        <div style={{ position: "absolute", inset: 0, background: door.ink, opacity: cover * 0.08 }} />
      </Print>
      <PaintedHand
        tipX={sensor.x}
        tipY={sensor.y + g.bezel * 0.3}
        height={portrait ? 480 : 430}
        cover={cover}
        glide={handGlide(frame, b.dark)}
        shadow="rgba(110, 60, 40, 0.35)"
      />
      {portrait ? (
        <>
          <Heading at={b.title} size={100} color={door.ink} style={{ left: 0, right: 0, top: 1110, textAlign: "center" }}>
            Pet it with
            <br />
            your hand.
          </Heading>
          <Lead at={b.lead} size={44} color={door.inkSoft} style={{ left: 80, right: 80, top: 1345, textAlign: "center" }}>
            Cover the light sensor by the camera, and Mochi purrs.
          </Lead>
          <div style={{ position: "absolute", left: 0, right: 0, top: 1494, display: "flex", justifyContent: "center", opacity: xpIn, scale: String(interpolate(xpIn, [0, 1], [1.2, 1])) }}>
            <LabelTape size={30} style={{ position: "relative" }}>
              +1 XP every second you pet
            </LabelTape>
          </div>
        </>
      ) : (
        <>
          <Heading at={b.title} size={116} color={door.ink} style={{ left: 120, top: 250, width: 700 }}>
            Pet it with
            <br />
            your hand.
          </Heading>
          <Lead at={b.lead} size={44} color={door.inkSoft} style={{ left: 124, top: 520, width: 640 }}>
            Cover the light sensor by the camera, and Mochi purrs.
          </Lead>
          <div style={{ position: "absolute", left: 124, top: 712, opacity: xpIn, scale: String(interpolate(xpIn, [0, 1], [1.2, 1])), transformOrigin: "left center" }}>
            <LabelTape size={30} style={{ position: "relative" }}>
              +1 XP every second you pet
            </LabelTape>
          </div>
        </>
      )}
    </AbsoluteFill>
  );
};
