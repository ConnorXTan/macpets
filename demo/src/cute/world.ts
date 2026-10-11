import { loadFont as loadFigtree } from "@remotion/google-fonts/Figtree";
import { loadFont as loadShantell } from "@remotion/google-fonts/ShantellSans";
import { loadFont as loadYoungSerif } from "@remotion/google-fonts/YoungSerif";

/**
 * The Fridge Door: the website's world (macpets-site/DESIGN.md) set moving.
 * A sage enamel door with paper prints held up by tape and magnets, the
 * app's own renders inside them, and Mochi's footprints wandering between.
 * Peach is the app's Settings room, for the scenes set on the Mac itself.
 * Flat colour, short soft paper shadows, no glow, no gradients.
 */
export const door = {
  /** The door itself. */
  enamel: "#d4e5da",
  /** Footprints on the door: a deeper tone of the enamel, marks rather than content. */
  paw: "#8ab09a",
  /** Text set straight on the door. */
  onEnamel: "#1f2a24",
  onEnamelSoft: "#46584d",
  /** Every print, card and sheet, and the text on it. */
  paper: "#fbfaf6",
  ink: "#25201d",
  inkSoft: "#675e57",
  /** The one action colour, the hearts, the marker arrows. */
  berry: "#c4385a",
  /** The second magnet colour; it holds things up and does nothing else. */
  mustard: "#e3b43c",
  tape: "rgba(236, 222, 178, 0.88)",
  /** A MacBook screen inside a print, and its bezel. */
  screen: "#dde7ef",
  bezel: "#1b1817",
  /** The app's Settings room (Theme.swift): peach wash and its footprints. */
  wash: "#ffe6d6",
  washPaw: "#efbfa3",
  /** The app's light meter: cream chip, mint fill, a tick at 80%. */
  chip: "#fbf3ea",
  track: "#e8ddd0",
  mint: "#4e8f6a",
};

/** Anything that names a thing. One weight; hierarchy comes from size. */
export const serif = loadYoungSerif("normal", { weights: ["400"], subsets: ["latin"] }).fontFamily;
/** The explaining. */
export const sans = loadFigtree("normal", { weights: ["600", "700", "800"], subsets: ["latin"] }).fontFamily;
/** A marker, only where a person would actually write: on a print. */
export const marker = loadShantell("normal", { weights: ["500"], subsets: ["latin"] }).fontFamily;

/**
 * Paper lifted a few millimetres off the door; `held` (0..1) lifts it
 * further, for a print still in the hand before it's pressed on.
 */
export const paperShadow = (held = 0) =>
  `0 ${2 + 3 * held}px ${2 + 4 * held}px rgba(37, 32, 29, ${0.08 + 0.04 * held}), ` +
  `0 ${20 + 26 * held}px ${34 + 40 * held}px -18px rgba(37, 32, 29, ${0.34 + 0.12 * held})`;

export const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
/** Arrives fast, settles slowly: most things landing on the door. */
export const settle = [0.16, 1, 0.3, 1] as const;
