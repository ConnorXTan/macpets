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
export const WIDTH = 1920;
export const HEIGHT = 1080;

/** Crossfade between scenes. */
export const TRANSITION = 20;

export const SCENES = {
  hook: 240,
  stroke: 390,
  hand: 360,
  moods: 330,
  ownPet: 480,
  outro: 250,
};

export const TOTAL_DURATION =
  SCENES.hook +
  SCENES.stroke +
  SCENES.hand +
  SCENES.moods +
  SCENES.ownPet +
  SCENES.outro -
  5 * TRANSITION;

export const BEATS = {
  hook: {
    /** The pet slides down out of the notch. */
    peek: 70,
    title: 100,
  },
  stroke: {
    /** Camera push-in from the hook's framing. */
    zoomEnd: 70,
    /** The pointer starts stroking; the petted segment is lined up here. */
    strokeStart: 60,
    strokeEnd: 310,
    /** Crossfade to the glowing (happy bounce) segment. */
    glow: 318,
  },
  hand: {
    sensorCallout: 18,
    handIn: 95,
    /** Light level crosses the threshold: petting starts. */
    dark: 135,
    handOut: 270,
    glow: 292,
  },
  moods: {
    title: 0,
    cards: 24,
    stagger: 14,
  },
  ownPet: {
    photoIn: 10,
    scan: 60,
    scanEnd: 115,
    lift: 110,
    badge: 150,
    toNotch: 255,
    /** Petting starts on the dog, relative to toNotch. */
    strokeStart: 45,
  },
  outro: {
    icon: 12,
    title: 30,
    sub: 55,
    pets: 80,
  },
};
