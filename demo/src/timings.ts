/**
 * Every timing in the video, in frames at 60 fps. Scene lengths live here so
 * the main composition and each scene's standalone registration agree; the
 * beats inside a scene are relative to that scene's first frame.
 *
 * The pet clips' own segment boundaries (when petting starts, when it glows)
 * come from public/frames/manifest.json at render time, so re-rendered frames
 * with different segment lengths only need the beats below nudged, if at all.
 */
export const FPS = 60;

/** The two cuts: landscape for the website and YouTube, portrait for Reels, TikTok and Shorts. */
export const LANDSCAPE = { width: 1920, height: 1080 };
export const PORTRAIT = { width: 1080, height: 1920 };

/** Crossfade between scenes. */
export const TRANSITION = 20;

/** Scene lengths, in the order they play: about 29 seconds in all. */
export const SCENES = {
  hook: 210,
  pet: 450,
  ownPet: 420,
  friends: 420,
  outro: 300,
};

export type SceneName = keyof typeof SCENES;
const ORDER = Object.keys(SCENES) as SceneName[];

/** Where each scene starts in the full video, crossfades included. */
export const SCENE_START = Object.fromEntries(
  ORDER.map((name, i) => [
    name,
    ORDER.slice(0, i).reduce((sum, prev) => sum + SCENES[prev] - TRANSITION, 0),
  ]),
) as Record<SceneName, number>;

export const TOTAL_DURATION =
  ORDER.reduce((sum, name) => sum + SCENES[name], 0) - (ORDER.length - 1) * TRANSITION;

export const BEATS = {
  hook: {
    /** The pet pops onto the desktop. */
    pop: 52,
    title: 78,
  },
  pet: {
    /** Camera push-in from the hook's framing to the close-up. */
    zoomEnd: 60,
    sensorCallout: 50,
    handIn: 116,
    /** Light level crosses the line: petting starts. */
    dark: 156,
    handOut: 356,
    glow: 378,
  },
  ownPet: {
    photoIn: 6,
    scan: 40,
    scanEnd: 90,
    lift: 86,
    badge: 116,
    /** The cut-out moves onto the Mac. */
    toMac: 196,
    /** The hand covers the sensor over the dog; relative to toMac. */
    dog: {
      handIn: 26,
      dark: 58,
      handOut: 176,
      glow: 194,
    },
  },
  friends: {
    board: 4,
    /** Your XP counts up past the friend in first place. */
    climb: 56,
    climbEnd: 196,
    /** The rows trade places. */
    swap: 186,
    request: 246,
    accept: 296,
  },
  outro: {
    icon: 12,
    title: 30,
    sub: 55,
    pets: 80,
  },
};
