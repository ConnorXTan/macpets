/**
 * Every timing in the fridge-door cut, in frames at 60 fps. Scene lengths
 * live here so the main composition and each scene's own registration
 * agree; the beats inside a scene count from that scene's first frame.
 *
 * Five prints on the door: hello, petting, moods, your own pet, where to
 * get it. A paw print opens over each cut and grows until the next scene
 * fills the frame.
 */
export { FPS, LANDSCAPE, PORTRAIT } from "../timings";

/** The paw-print reveal between scenes. Each scene's first TURN frames play under it. */
export const TURN = 30;

/** Scene lengths, in the order they play: 20 seconds in all. */
export const SCENES = {
  hello: 216,
  pet: 336,
  moods: 222,
  photo: 270,
  outro: 276,
};

export type SceneName = keyof typeof SCENES;
const ORDER = Object.keys(SCENES) as SceneName[];

/** Where each scene starts in the full video, turns included. */
export const SCENE_START = Object.fromEntries(
  ORDER.map((name, i) => [name, ORDER.slice(0, i).reduce((sum, prev) => sum + SCENES[prev] - TURN, 0)]),
) as Record<SceneName, number>;

export const TOTAL_DURATION = ORDER.reduce((sum, name) => sum + SCENES[name], 0) - (ORDER.length - 1) * TURN;

export const BEATS = {
  hello: {
    /** Mochi's footprints walk in from the corner, one every `every` frames. */
    trail: 0,
    every: 5,
    print: 2,
    /** Mochi pops up into the print. */
    peek: 20,
    title: 34,
    lead: 52,
    caption: 74,
  },
  pet: {
    print: 12,
    title: 18,
    lead: 32,
    /** The marker note pointing at the light sensor. */
    note: 40,
    handIn: 74,
    /** The light drops past the meter's tick: petting starts. */
    dark: 104,
    xp: 196,
  },
  moods: {
    title: 14,
    prints: 22,
    stagger: 14,
  },
  photo: {
    title: 14,
    photo: 22,
    /** "my cat :3" written on the photo, with a little arrow to Louie. */
    cat: 60,
    arrow: 84,
    mac: 98,
    /** Louie develops on the second print, like an instant photo. */
    develop: 118,
    hearts: 182,
  },
  outro: {
    trail: 14,
    every: 5,
    card: 20,
    mochi: 36,
    title: 46,
    button: 64,
    url: 80,
    hearts: 110,
  },
};
