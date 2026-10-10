import React from "react";
import {
  AbsoluteFill,
  Easing,
  Img,
  Interactive,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { loadFont } from "@remotion/google-fonts/Nunito";
import { Check } from "../components/Icons";
import { useStaticImage } from "../components/manifest";
import { PlaceholderPet } from "../components/PlaceholderPet";
import { useLayout } from "../layout";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS } from "../timings";

/** The app's rounded type, near enough (it uses SF Pro Rounded). */
const rounded = loadFont("normal", { weights: ["600", "700", "800"], subsets: ["latin"] }).fontFamily;

const b = BEATS.friends;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const easeInOut = Easing.bezier(0.65, 0, 0.35, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** The app's dark Friends tab. */
const ui = {
  card: "#2B2321",
  row: "#3A2E2B",
  chip: "#3B2F2C",
  avatar: "#45332E",
  ink: "#F4EBE6",
  soft: "#B3A49C",
  berry: "#E8637D",
  mint: "#6FD1A6",
};

/** The "+1" pastels (PetView.burstTints). */
const TINTS = ["#FF73AD", "#FF9959", "#FAC233", "#40CC8C", "#4D9EFA", "#9E73FA"];

const ROW_H = 112;
const MEDALS = [
  { fill: "#E8B931", ink: "#6B4E00" },
  { fill: "#C8CDD6", ink: "#4B5260" },
  { fill: "#C98A4B", ink: "#5A3413" },
];

/** A pet's picture in a peach circle, as the board shows each player's pet on screen. */
const PetAvatar: React.FC<{ still: string; species: string; size: number }> = ({ still, species, size }) => {
  const src = useStaticImage(still);
  return (
    <div
      style={{
        width: size,
        height: size,
        borderRadius: "50%",
        background: ui.avatar,
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        overflow: "hidden",
        flexShrink: 0,
      }}
    >
      {src ? (
        <Img src={src} style={{ width: size * 0.86, height: size * 0.86, objectFit: "contain" }} />
      ) : (
        <div style={{ width: size * 1.4, height: size * 0.84 }}>
          <PlaceholderPet activity="awake" t={0} species={species} />
        </div>
      )}
    </div>
  );
};

type Player = { name: string; pet: string; still: string; species: string; me?: boolean };

// Everyone's Mochi, at their own level.
const MAYA: Player = { name: "maya", pet: "Mochi · Level 9", still: "stills/mochi.png", species: "cat" };
const YOU: Player = { name: "connortan", pet: "Mochi · Level 11", still: "stills/mochi.png", species: "cat", me: true };
const JUNE: Player = { name: "junebug", pet: "Mochi · Level 4", still: "stills/mochi.png", species: "cat" };

const Row: React.FC<{ player: Player; xp: number; slot: number; glow?: number }> = ({ player, xp, slot, glow = 0 }) => (
  <div
    style={{
      position: "absolute",
      left: 0,
      right: 0,
      top: slot * ROW_H,
      height: ROW_H - 12,
      display: "flex",
      alignItems: "center",
      gap: 22,
      padding: "0 26px 0 88px",
      borderRadius: 24,
      background: player.me ? ui.row : "transparent",
      boxShadow: player.me ? `0 0 ${40 * glow}px rgba(232, 99, 125, ${0.55 * glow})` : undefined,
      zIndex: player.me ? 2 : 1,
    }}
  >
    <PetAvatar still={player.still} species={player.species} size={72} />
    <div style={{ display: "flex", flexDirection: "column", flex: 1, minWidth: 0 }}>
      <div style={{ display: "flex", alignItems: "center", gap: 12, fontSize: 40, fontWeight: 800, color: ui.ink }}>
        {player.name}
        {player.me ? (
          <span
            style={{
              fontSize: 24,
              fontWeight: 800,
              color: "#fff",
              background: ui.berry,
              borderRadius: 999,
              padding: "3px 14px",
            }}
          >
            you
          </span>
        ) : null}
      </div>
      <div style={{ fontSize: 26, fontWeight: 600, color: ui.soft }}>{player.pet}</div>
    </div>
    <div
      style={{
        fontSize: 40,
        fontWeight: 800,
        color: player.me ? ui.berry : ui.ink,
        fontVariantNumeric: "tabular-nums",
      }}
    >
      {xp.toLocaleString("en-US")} XP
    </div>
  </div>
);

/** "+1"s drifting up off your XP while it counts. */
const Pluses: React.FC<{ right: number; top: number }> = ({ right, top }) => {
  const frame = useCurrentFrame();
  const born = [];
  for (let t = b.climb; t < b.climbEnd; t += 9) born.push(t);
  return (
    <>
      {born.map((t, i) => {
        const age = frame - t;
        if (age < 0 || age > 42) return null;
        const k = age / 42;
        return (
          <div
            key={t}
            style={{
              position: "absolute",
              right: right + 20 + ((i * 37) % 90),
              top: top - 70 * k,
              fontSize: 34,
              fontWeight: 800,
              color: TINTS[i % TINTS.length],
              opacity: Math.min(1, age / 6) * (1 - k * k),
              WebkitTextStroke: "6px #fff",
              paintOrder: "stroke fill",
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

const Board: React.FC<{ width: number }> = ({ width }) => {
  const frame = useCurrentFrame();
  const you = Math.round(
    interpolate(frame, [b.climb, b.climbEnd], [1980, 2460], { ...clamp, easing: easeInOut }),
  );
  // You overtake maya: the rows trade places.
  const swap = interpolate(frame, [b.swap, b.swap + 34], [0, 1], { ...clamp, easing: Easing.spring({ damping: 14 }) });
  const glow = interpolate(frame, [b.swap + 10, b.swap + 24, b.swap + 70], [0, 1, 0], clamp);
  return (
    <div
      style={{
        width,
        padding: 30,
        borderRadius: 40,
        background: ui.card,
        boxShadow: "0 40px 100px rgba(0,0,0,0.5)",
        fontFamily: rounded,
        boxSizing: "border-box",
      }}
    >
      {/* the board picker */}
      <div style={{ display: "inline-flex", gap: 6, padding: 6, borderRadius: 999, background: "#241D1B", marginBottom: 26 }}>
        <div style={{ padding: "10px 26px", borderRadius: 999, background: ui.chip, color: ui.berry, fontSize: 30, fontWeight: 800 }}>
          This week
        </div>
        <div style={{ padding: "10px 26px", color: ui.soft, fontSize: 30, fontWeight: 700 }}>Top pets</div>
      </div>
      <div style={{ position: "relative", height: 3 * ROW_H }}>
        {/* medals hold their places; the players move */}
        {MEDALS.map((m, i) => (
          <div
            key={m.fill}
            style={{
              position: "absolute",
              left: 22,
              top: i * ROW_H + (ROW_H - 12) / 2 - 24,
              width: 48,
              height: 48,
              borderRadius: "50%",
              background: m.fill,
              color: m.ink,
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontSize: 26,
              fontWeight: 800,
              zIndex: 4,
              boxShadow: "inset 0 -3px 0 rgba(0,0,0,0.18)",
            }}
          >
            {i + 1}
          </div>
        ))}
        <Row player={MAYA} xp={2410} slot={swap} />
        <Row player={YOU} xp={you} slot={1 - swap} glow={glow} />
        <Row player={JUNE} xp={880} slot={2} />
        <Pluses right={26} top={(1 - swap) * ROW_H + 10} />
      </div>
      <div style={{ marginTop: 10, paddingTop: 20, borderTop: "2px solid #3A302D", color: ui.soft, fontSize: 26, fontWeight: 700 }}>
        Starts over every Monday
      </div>
    </div>
  );
};

/** A friend request arriving and being accepted. */
const Request: React.FC<{ width: number }> = ({ width }) => {
  const frame = useCurrentFrame();
  const accepted = frame >= b.accept + 10;
  const press = interpolate(frame, [b.accept, b.accept + 5, b.accept + 12], [1, 0.9, 1], clamp);
  return (
    <div
      style={{
        width,
        padding: "26px 30px",
        borderRadius: 32,
        background: ui.card,
        boxShadow: "0 30px 80px rgba(0,0,0,0.5)",
        fontFamily: rounded,
        boxSizing: "border-box",
        display: "flex",
        alignItems: "center",
        gap: 22,
        opacity: interpolate(frame, [b.request, b.request + 14], [0, 1], clamp),
        translate: interpolate(frame, [b.request, b.request + 36], ["0px 60px", "0px 0px"], {
          ...clamp,
          easing: Easing.spring({ damping: 13 }),
        }),
      }}
    >
      <div
        style={{
          width: 72,
          height: 72,
          borderRadius: "50%",
          background: ui.avatar,
          color: ui.berry,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          fontSize: 36,
          fontWeight: 800,
          flexShrink: 0,
        }}
      >
        S
      </div>
      {accepted ? (
        <div style={{ display: "flex", alignItems: "center", gap: 14, fontSize: 36, fontWeight: 800, color: ui.ink }}>
          <Check size={42} color={ui.mint} />
          You and @sam are friends
        </div>
      ) : (
        <>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 36, fontWeight: 800, color: ui.ink }}>@sam</div>
            <div style={{ fontSize: 26, fontWeight: 600, color: ui.soft }}>Wants to be friends</div>
          </div>
          <div style={{ padding: "14px 26px", borderRadius: 999, background: ui.chip, color: ui.berry, fontSize: 28, fontWeight: 800 }}>
            Not now
          </div>
          <div
            style={{
              padding: "14px 30px",
              borderRadius: 999,
              background: ui.berry,
              color: "#fff",
              fontSize: 28,
              fontWeight: 800,
              scale: String(press),
            }}
          >
            Accept
          </div>
        </>
      )}
    </div>
  );
};

/**
 * Friends and the weekly board: your XP counts up past a friend's and the
 * rows trade places, then a friend request arrives and is accepted. Drawn
 * like the app's Friends tab, with each player's pet beside their name.
 */
export const Friends: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait, width } = useLayout();
  const boardW = portrait ? width - 120 : 780;

  const words = (
    <>
      <Interactive.Div
        name="Friends title"
        style={{
          fontSize: portrait ? 92 : 100,
          fontWeight: 700,
          letterSpacing: "-0.04em",
          lineHeight: 1.02,
          textWrap: "balance",
          opacity: interpolate(frame, [b.board + 10, b.board + 30], [0, 1], clamp),
          translate: interpolate(frame, [b.board + 10, b.board + 46], ["0px 40px", "0px 0px"], { ...clamp, easing: ease }),
        }}
      >
        Pet with your friends
      </Interactive.Div>
      <Interactive.Div
        name="Friends sub"
        style={{
          marginTop: 22,
          fontSize: portrait ? 44 : 48,
          fontWeight: 500,
          lineHeight: 1.2,
          textWrap: "balance",
          color: colors.inkSoft,
          opacity: interpolate(frame, [b.climb, b.climb + 20], [0, 1], clamp),
        }}
      >
        Race them up the weekly board, and see each other&apos;s pets.
      </Interactive.Div>
    </>
  );

  const boardIn = {
    opacity: interpolate(frame, [b.board, b.board + 16], [0, 1], clamp),
    translate: interpolate(frame, [b.board, b.board + 40], ["0px 70px", "0px 0px"], {
      ...clamp,
      easing: Easing.spring({ damping: 14 }),
    }),
  };

  return (
    <AbsoluteFill style={{ background: sceneBackground, fontFamily, color: colors.ink }}>
      {portrait ? (
        <>
          <div style={{ position: "absolute", left: 60, right: 60, top: 190, textAlign: "center", display: "flex", flexDirection: "column", alignItems: "center" }}>
            {words}
          </div>
          <div style={{ position: "absolute", left: 60, top: 640, display: "flex", flexDirection: "column", gap: 36 }}>
            <div style={boardIn}>
              <Board width={boardW} />
            </div>
            <Request width={boardW} />
          </div>
        </>
      ) : (
        <>
          <div style={{ position: "absolute", left: 200, top: 150, display: "flex", flexDirection: "column", gap: 34 }}>
            <div style={boardIn}>
              <Board width={boardW} />
            </div>
            <Request width={boardW} />
          </div>
          <div style={{ position: "absolute", left: 1090, top: 330, width: 680 }}>{words}</div>
        </>
      )}
    </AbsoluteFill>
  );
};
