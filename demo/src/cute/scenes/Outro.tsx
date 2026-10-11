import React from "react";
import { AbsoluteFill, Easing, interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import { MUSIC, hasMusic } from "../../audio";
import { PetClip } from "../../components/PetClip";
import { PetAt } from "../../components/Pet";
import { useLayout } from "../../layout";
import { Hearts } from "../components/Hearts";
import { DownloadIcon } from "../components/Objects";
import { PawTrail } from "../components/PawTrail";
import { Heading, Lead } from "../components/Type";
import { BEATS, SCENES } from "../timings";
import { clamp, door, paperShadow, sans, settle } from "../world";

const b = BEATS.outro;

/** Where the closing footprints walk (the soundtrack reads this too). */
export const outroTrail = (portrait: boolean) =>
  portrait
    ? { from: { x: -40, y: 1500 }, to: { x: 1120, y: 1470 }, steps: 18 }
    : { from: { x: -40, y: 1006 }, to: { x: 1460, y: 1012 }, steps: 22 };

/**
 * The notice card from the website, held up by Mochi bouncing on its top
 * edge: the name, the download and where to get it. Mochi's footprints
 * walk across the bottom of the door and hearts rise off him.
 */
export const Outro: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const { portrait } = useLayout();
  const L = portrait
    ? { card: { x: 90, y: 660, width: 900 }, pad: 60, pet: 320, title: 132, lead: 44, button: 116, label: 48, url: 46, small: 30, paw: 52 }
    : { card: { x: 530, y: 362, width: 860 }, pad: 56, pet: 250, title: 124, lead: 40, button: 108, label: 46, url: 44, small: 28, paw: 48 };
  const t = frame - b.card;
  const held = interpolate(t, [0, 26], [1, 0], { ...clamp, easing: Easing.bezier(...settle) });
  const pop = spring({ frame: frame - b.mochi, fps, config: { damping: 10, stiffness: 140, mass: 0.6 } });
  const buttonIn = interpolate(frame - b.button, [0, 18], [0, 1], { ...clamp, easing: Easing.bezier(0.34, 1.56, 0.64, 1) });
  const cx = L.card.x + L.card.width / 2;

  return (
    <AbsoluteFill style={{ background: door.enamel }}>
      <PawTrail {...outroTrail(portrait)} at={b.trail} every={b.every} size={L.paw} color={door.paw} />

      {/* Mochi on the card's top edge, holding it up */}
      <div
        style={{
          position: "absolute",
          inset: 0,
          opacity: interpolate(frame - b.mochi, [0, 4], [0, 1], clamp),
          translate: `0px ${interpolate(pop, [0, 1], [L.pet * 0.5, 0])}px`,
        }}
      >
        <PetAt clip="happy" cx={cx} feetY={L.card.y + L.pet * 0.06} height={L.pet}>
          {(w) => <PetClip clip="happy" loop startAt={12 - b.mochi} width={w} />}
        </PetAt>
      </div>

      <div
        style={{
          position: "absolute",
          left: L.card.x,
          top: L.card.y,
          width: L.card.width,
          padding: L.pad,
          boxSizing: "border-box",
          background: door.paper,
          boxShadow: paperShadow(held),
          opacity: interpolate(t, [0, 6], [0, 1], clamp),
          translate: `0px ${held * 72}px`,
          rotate: `${held * 2.2}deg`,
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          textAlign: "center",
        }}
      >
        <Heading at={b.title} size={L.title} color={door.ink} style={{ position: "relative" }}>
          Mac Pets
        </Heading>
        <Lead at={b.title + 10} size={L.lead} color={door.inkSoft} style={{ position: "relative", marginTop: L.lead * 0.2 }}>
          A pet that lives on your Mac.
        </Lead>
        <div
          style={{
            marginTop: L.lead * 0.9,
            width: "100%",
            height: L.button,
            borderRadius: L.button * 0.22,
            background: door.berry,
            boxShadow: "inset 0 -4px 0 rgba(0, 0, 0, 0.18)",
            color: "#ffffff",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            gap: L.label * 0.4,
            fontFamily: sans,
            fontWeight: 700,
            fontSize: L.label,
            opacity: buttonIn,
            scale: String(interpolate(buttonIn, [0, 1], [0.9, 1])),
          }}
        >
          <DownloadIcon size={L.label * 1.05} />
          Download for Mac
        </div>
        <Lead at={b.url} size={L.url} color={door.ink} style={{ position: "relative", marginTop: L.url * 0.55, fontWeight: 700 }}>
          macpets-site.vercel.app
        </Lead>
        <Lead at={b.url + 8} size={L.small} color={door.inkSoft} style={{ position: "relative", marginTop: L.small * 0.2 }}>
          For MacBooks with Apple silicon, macOS 14 or later
        </Lead>
      </div>

      <Hearts x={cx + L.pet * 0.05} y={L.card.y - L.pet * 0.9} from={b.hearts} until={SCENES.outro} every={14} size={portrait ? 46 : 40} seed="mochi" />

      {hasMusic() ? (
        <div
          style={{
            position: "absolute",
            fontFamily: sans,
            fontWeight: 600,
            fontSize: portrait ? 22 : 19,
            color: door.onEnamelSoft,
            ...(portrait ? { left: 0, right: 0, top: 1318, textAlign: "center" as const } : { right: 36, bottom: 24 }),
            opacity: interpolate(frame - b.url, [0, 12], [0, 1], clamp),
          }}
        >
          {MUSIC.credit}
        </div>
      ) : null}
    </AbsoluteFill>
  );
};
