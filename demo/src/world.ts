import { loadFont as loadLilita } from "@remotion/google-fonts/LilitaOne";
import { loadFont as loadArchivo } from "@remotion/google-fonts/Archivo";
import { loadFont as loadArchivoBlack } from "@remotion/google-fonts/ArchivoBlack";

/**
 * The Kibble Bag: the video is one pet-food bag read panel by panel.
 * A printed orange field owns the frame; yellow starburst stickers; navy
 * for every word, rule and pictogram; white information panels ruled like
 * a nutrition-facts table; Mochi always behind a die-cut window. Flat ink,
 * no gradients, no glow.
 */
export const ink = {
  /** The bag's printed field. */
  orange: "#E5532B",
  /** The same orange where the bag folds or is crimped. */
  orangeDeep: "#C4421D",
  /** Starburst stickers and the odd highlight band. */
  yellow: "#FFD23F",
  /** Every word, rule and pictogram. */
  navy: "#1D3557",
  /** Information panels and the die-cut windows' frame. */
  white: "#FFFFFF",
  /** The laptop's screen, seen through the window. */
  screen: "#DCEAF4",
  /** Second text on white panels. */
  navySoft: "#4A5A75",
  /** The varieties: one bag colour per mood. */
  gloomy: "#6E7F9E",
  asleep: "#2A3A6B",
};

/** Fat, friendly packaging lettering: names, claims, numbers that matter. */
export const display = loadLilita("normal", { weights: ["400"], subsets: ["latin"] }).fontFamily;
/** The panel grotesque: guide steps, table rows, small print. */
export const text = loadArchivo("normal", { weights: ["500", "600", "700", "800"], subsets: ["latin"] }).fontFamily;
/** Panel headers, set like a nutrition-facts heading. */
export const heavy = loadArchivoBlack("normal", { weights: ["400"], subsets: ["latin"] }).fontFamily;

/**
 * Packaging lettering: white with a thick navy outline, so it reads on the
 * orange field and on a phone at a glance.
 */
export const outlined = (stroke: number): React.CSSProperties => ({
  color: ink.white,
  WebkitTextStroke: `${stroke}px ${ink.navy}`,
  paintOrder: "stroke fill",
});

/** A short, soft lift: a sticker or panel standing a millimetre off the bag. */
export const lift = "0 3px 0 rgba(29, 53, 87, 0.25), 0 10px 22px -10px rgba(29, 53, 87, 0.55)";
