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

/** Scene lengths, in the order they play. */
export const SCENES = {
  hook: 240,
  hand: 480,
  ownHand: 400,
  moods: 330,
  ownPet: 510,
  outro: 250,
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
    /** The pet slides down out of the notch. */
    peek: 70,
    title: 100,
  },
  hand: {
    /** Camera push-in from the hook's framing to the close-up. */
    zoomEnd: 70,
    sensorCallout: 62,
    handIn: 150,
    /** Light level crosses the threshold: petting starts. */
    dark: 190,
    handOut: 390,
    glow: 412,
  },
  ownHand: {
    title: 6,
    cameraIn: 20,
    /** The hand lines up: the guide turns green, then 3-2-1. */
    ready: 90,
    shutter: 200,
    painted: 222,
    fan: 280,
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
    /** The hand cups the notch over the dog; relative to toNotch. */
    dog: {
      handIn: 36,
      dark: 76,
      handOut: 190,
      glow: 212,
    },
  },
  outro: {
    icon: 12,
    title: 30,
    sub: 55,
    pets: 80,
  },
};
