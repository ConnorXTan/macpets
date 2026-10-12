import React from "react";
import { AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame } from "remotion";
import { useLayout } from "../../layout";
import { Hearts } from "../components/Hearts";
import { Print, printBox } from "../components/Print";
import { Heading, MarkerArrow, Note, headAt } from "../components/Type";
import { BEATS, SCENES } from "../timings";
import { clamp, door } from "../world";

const b = BEATS.photo;

/** Louie's photo is 3:4, framed a little above centre; the bottom of his front paw sits about here in it. */
const PHOTO = { aspect: 4 / 3, focusY: 0.24, paw: { x: 0.68, y: 0.515 } };

/** Louie's cut-out is 640 x 374; his head sits about here in it. */
const CUTOUT = { aspect: 374 / 640, head: { x: 0.78, y: 0.16 } };

/**
 * Bring your own cat or dog: the website's photo-to-pet pair. The owner's
 * cat Louie in a photo, "my cat :3" written on the floor beside him in
 * white paint pen, a marker arrow, and Louie cut out on the second print,
 * developing like an instant photo, then purring.
 */
export const Photo: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const L = portrait
    ? {
        width: 540,
        photo: { x: 100, y: 476, window: 400 },
        mac: { x: 440, y: 1024, window: 400 },
        arrow: { x: 650, y: 640, w: 260, h: 330 },
        caption: 44,
        note: 44,
      }
    : {
        width: 500,
        photo: { x: 330, y: 268, window: 494 },
        mac: { x: 1090, y: 330, window: 494 },
        arrow: { x: 838, y: 470, w: 240, h: 130 },
        caption: 42,
        note: 48,
      };
  const box = printBox(L.width, L.photo.window);
  // "my cat :3" on the floor down and left of Louie's paw, a little arrow hooking up to it.
  const n = L.note;
  const shown = box.windowWidth * PHOTO.aspect;
  const paw = { x: box.windowWidth * PHOTO.paw.x, y: (L.photo.window - shown) * PHOTO.focusY + shown * PHOTO.paw.y };
  const noteTop = paw.y + n * 1.2;
  const from = { x: paw.x - n * 0.45, y: noteTop + n * 0.5 };
  const tip = { x: paw.x + n * 0.15, y: paw.y + n * 0.3 };
  const bend = { x: tip.x + n * 0.35, y: tip.y + n * 0.85 };
  const develop = interpolate(frame - b.develop, [0, 70], [0, 1], clamp);
  const cut = { w: box.windowWidth * 0.94 };
  const cutTop = (L.mac.window - cut.w * CUTOUT.aspect) / 2;
  const head = {
    x: L.mac.x + box.border + box.windowWidth * 0.03 + cut.w * CUTOUT.head.x,
    y: L.mac.y + box.border + cutTop + cut.w * CUTOUT.aspect * CUTOUT.head.y,
  };

  return (
    <AbsoluteFill style={{ background: door.wash }}>
      {portrait ? (
        <Heading at={b.title} size={100} color={door.ink} style={{ left: 0, right: 0, top: 222, textAlign: "center" }}>
          Bring your own
          <br />
          cat or dog.
        </Heading>
      ) : (
        <Heading at={b.title} size={112} color={door.ink} style={{ left: 0, right: 0, top: 80, textAlign: "center" }}>
          Bring your own cat or dog.
        </Heading>
      )}
      <Print
        at={b.photo}
        x={L.photo.x}
        y={L.photo.y}
        width={L.width}
        windowHeight={L.photo.window}
        tilt={-1}
        swing={-2.6}
        caption="the photo"
        captionAt={b.photo + 28}
        captionSize={L.caption}
      >
        <Img
          src={staticFile("img/louie-photo.jpg")}
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: `50% ${PHOTO.focusY * 100}%` }}
        />
        <Note at={b.cat} size={n} color={door.paper} style={{ right: box.windowWidth - (paw.x - n * 0.75), top: noteTop }}>
          my cat :3
        </Note>
        <MarkerArrow
          at={b.cat + 14}
          width={box.windowWidth}
          height={L.photo.window}
          stroke={5}
          color={door.paper}
          d={`M ${from.x} ${from.y} C ${from.x + n * 0.75} ${from.y + n * 0.1}, ${bend.x} ${bend.y}, ${tip.x} ${tip.y}`}
          head={headAt(tip, bend, n * 0.42)}
          style={{ left: 0, top: 0 }}
        />
      </Print>
      {portrait ? (
        <MarkerArrow
          at={b.arrow}
          width={L.arrow.w}
          height={L.arrow.h}
          stroke={7}
          d="M 20 30 C 160 20, 240 120, 200 290"
          head="M 189 262 L 200 290 L 222 270"
          style={{ left: L.arrow.x, top: L.arrow.y }}
        />
      ) : (
        <MarkerArrow
          at={b.arrow}
          width={L.arrow.w}
          height={L.arrow.h}
          stroke={7}
          d="M 21 109 C 59 34, 164 21, 218 84"
          head="M 210 48 L 218 84 L 185 74"
          style={{ left: L.arrow.x, top: L.arrow.y }}
        />
      )}
      <Print
        at={b.mac}
        x={L.mac.x}
        y={L.mac.y}
        width={L.width}
        windowHeight={L.mac.window}
        tilt={1}
        swing={2.8}
        caption="on your Mac"
        captionAt={b.develop + 40}
        captionSize={L.caption}
      >
        <Img
          src={staticFile("img/louie-cutout.png")}
          style={{
            position: "absolute",
            left: box.windowWidth * 0.03,
            top: cutTop,
            width: cut.w,
            opacity: interpolate(develop, [0, 0.35], [0, 1], clamp),
            filter: `brightness(${1 + (1 - develop) * 0.7}) saturate(${0.15 + 0.85 * develop}) blur(${(1 - develop) * 6}px)`,
          }}
        />
      </Print>
      <Hearts x={head.x} y={head.y} from={b.hearts} until={SCENES.photo} every={16} size={portrait ? 44 : 40} seed="louie" />
    </AbsoluteFill>
  );
};
