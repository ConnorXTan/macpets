/**
 * Every timing in the video, in frames at 60 fps. Scene lengths live here so
 * the main composition and each scene's standalone registration agree; the
 * beats inside a scene are relative to that scene's first frame.
 *
 * The bag is read panel by panel: front, petting guide, the moods it comes
 * in, the comparison chart, and the front again with where to get it.
 */
export const FPS = 60;

/** The two cuts: landscape for the website and YouTube, portrait for Reels, TikTok and Shorts. */
export const LANDSCAPE = { width: 1920, height: 1080 };
export const PORTRAIT = { width: 1080, height: 1920 };

/** The bag turning to its next panel. */
export const TRANSITION = 18;

/** Scene lengths, in the order they play: about 26 seconds in all. */
export const SCENES = {
  front: 240,
  guide: 400,
  moods: 300,
  chart: 420,
  back: 270,
};

export type SceneName = keyof typeof SCENES;
const ORDER = Object.keys(SCENES) as SceneName[];

/** Where each scene starts in the full video, turns included. */
export const SCENE_START = Object.fromEntries(
  ORDER.map((name, i) => [
    name,
    ORDER.slice(0, i).reduce((sum, prev) => sum + SCENES[prev] - TRANSITION, 0),
  ]),
) as Record<SceneName, number>;

export const TOTAL_DURATION =
  ORDER.reduce((sum, name) => sum + SCENES[name], 0) - (ORDER.length - 1) * TRANSITION;

export const BEATS = {
  front: {
    /** Frame one is mid-action: the hand is already coming down, Mochi already purring. */
    handIn: -10,
    dark: -40,
    title: 40,
    tagline: 58,
    burst: 80,
  },
  guide: {
    steps: 10,
    stagger: 10,
    handIn: 40,
    /** The light drops past the line: petting starts. */
    dark: 70,
  },
  moods: {
    title: 4,
    bags: 20,
    stagger: 12,
  },
  chart: {
    title: 4,
    panel: 14,
    /** Your XP counts up past the friend in first place. */
    climb: 56,
    climbEnd: 190,
    /** The rows trade places. */
    swap: 182,
    burst: 204,
  },
  back: {
    title: 6,
    window: 18,
    url: 48,
    burst: 84,
  },
};
