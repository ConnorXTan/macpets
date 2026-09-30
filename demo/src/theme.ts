import { loadFont } from "@remotion/google-fonts/Inter";

const inter = loadFont("normal", {
  weights: ["400", "500", "600", "700", "800"],
  subsets: ["latin"],
});

/** Inter first, the Mac's own system font as the fallback. */
export const fontFamily = `${inter.fontFamily}, -apple-system, system-ui, sans-serif`;

export const colors = {
  bg: "#0B0A0F",
  bgWarm: "#1A1216",
  ink: "#F7EFE8",
  inkSoft: "rgba(247, 239, 232, 0.62)",
  mochi: "#F2994A",
  mochiDeep: "#E07A2E",
  heart: "#FF6B8B",
  berry: "#E8637D",
  mint: "#6FD1A6",
  bezel: "#050506",
};

/** The warm vignette every scene sits on. */
export const sceneBackground = `radial-gradient(ellipse 70% 60% at 50% 110%, rgba(242, 153, 74, 0.16), transparent 70%), radial-gradient(ellipse 60% 50% at 50% -10%, rgba(120, 96, 200, 0.14), transparent 70%), ${colors.bg}`;
