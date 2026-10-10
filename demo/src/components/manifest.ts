import { useEffect, useState } from "react";
import { continueRender, delayRender, staticFile } from "remotion";

/**
 * The contract with the app's demo renderer (MacPets/App/DemoRenderer.swift):
 * transparent PNGs at public/frames/<clip>/frame-00000.png, 400x240 pt at the
 * manifest's scale (4x for this video: 1600x960 px), and a manifest
 * describing each clip.
 */
export type Activity = "awake" | "petted" | "glowing" | "sleepy";

export type Segment = { activity: Activity; from: number; to: number };

export type ClipName = "idle" | "petted" | "happy" | "sleepy" | "gloomy" | "dog" | "mine";

export type ClipEntry = {
  frames: number;
  segments: Segment[];
  /** In pixels of the rendered canvas (points times `scale`), top-left origin. */
  petRect: { x: number; y: number; w: number; h: number };
  species: string;
};

export type Manifest = {
  fps: number;
  width: number;
  height: number;
  scale: number;
  clips: Partial<Record<ClipName, ClipEntry>>;
};

/** The pet canvas in points, which is what the stage lays out in. */
export const CANVAS_W = 400;
export const CANVAS_H = 240;
const SCALE = 2;

const seg = (activity: Activity, from: number, to: number): Segment => ({
  activity,
  from,
  to,
});

const defaultRect = { x: 300, y: 220, w: 200, h: 200 };

/** What each clip is promised to look like, used until real frames land. */
export const FALLBACK_CLIPS: Record<ClipName, ClipEntry> = {
  idle: {
    frames: 360,
    segments: [seg("awake", 0, 359)],
    petRect: defaultRect,
    species: "cat",
  },
  petted: {
    frames: 720,
    segments: [
      seg("awake", 0, 59),
      seg("petted", 60, 419),
      seg("glowing", 420, 659),
      seg("awake", 660, 719),
    ],
    petRect: defaultRect,
    species: "cat",
  },
  happy: {
    frames: 516,
    segments: [seg("awake", 0, 11), seg("glowing", 12, 515)],
    petRect: defaultRect,
    species: "cat",
  },
  sleepy: {
    frames: 360,
    segments: [seg("sleepy", 0, 359)],
    petRect: defaultRect,
    species: "cat",
  },
  gloomy: {
    frames: 240,
    segments: [seg("awake", 0, 239)],
    petRect: defaultRect,
    species: "cat",
  },
  dog: {
    frames: 540,
    segments: [
      seg("awake", 0, 59),
      seg("petted", 60, 359),
      seg("glowing", 360, 539),
    ],
    petRect: defaultRect,
    species: "dog",
  },
  mine: {
    frames: 540,
    segments: [
      seg("awake", 0, 59),
      seg("petted", 60, 359),
      seg("glowing", 360, 539),
    ],
    petRect: defaultRect,
    species: "cat",
  },
};

let cached: Manifest | null | undefined;
let pending: Promise<Manifest | null> | null = null;

const isManifest = (value: unknown): value is Manifest =>
  typeof value === "object" &&
  value !== null &&
  "clips" in value &&
  typeof (value as Manifest).clips === "object";

const loadManifest = (): Promise<Manifest | null> => {
  if (!pending) {
    pending = fetch(staticFile("frames/manifest.json"))
      .then((res) => (res.ok ? res.json() : null))
      .then((json: unknown) => (isManifest(json) ? json : null))
      .catch(() => null)
      .then((manifest) => {
        cached = manifest;
        return manifest;
      });
  }
  return pending;
};

/** The manifest, or null when there is none yet (render placeholders). */
export const useManifest = (): Manifest | null | undefined => {
  const [manifest, setManifest] = useState(cached);
  const [handle] = useState(() =>
    cached === undefined ? delayRender("Loading frames/manifest.json") : null,
  );
  useEffect(() => {
    if (handle === null) {
      return;
    }
    loadManifest().then((m) => {
      setManifest(m);
      continueRender(handle);
    });
  }, [handle]);
  return manifest;
};

export type ClipInfo = ClipEntry & {
  name: ClipName;
  /** True when real frames are on disk for this clip. */
  real: boolean;
  /** The pet's bounding box in canvas points. */
  petBox: { x: number; y: number; w: number; h: number };
  segment: (activity: Activity) => Segment;
};

export const useClip = (name: ClipName): ClipInfo => {
  const manifest = useManifest();
  const entry = manifest?.clips?.[name];
  const clip = entry ?? FALLBACK_CLIPS[name];
  const scale = manifest?.scale ?? SCALE;
  const r = clip.petRect ?? defaultRect;
  return {
    ...clip,
    name,
    real: Boolean(entry),
    petBox: { x: r.x / scale, y: r.y / scale, w: r.w / scale, h: r.h / scale },
    segment: (activity) =>
      clip.segments.find((s) => s.activity === activity) ??
      FALLBACK_CLIPS[name].segments.find((s) => s.activity === activity) ??
      seg(activity, 0, clip.frames - 1),
  };
};

export const activityAt = (clip: ClipEntry, frame: number): Activity =>
  clip.segments.find((s) => frame >= s.from && frame <= s.to)?.activity ??
  clip.segments[clip.segments.length - 1]?.activity ??
  "awake";

const existsCache = new Map<string, Promise<boolean>>();

/** Whether an image in public/ exists (the dev server answers misses with HTML). */
export const useStaticImage = (path: string): string | null | undefined => {
  const [exists, setExists] = useState<boolean | undefined>(undefined);
  const [handle] = useState(() => delayRender(`Checking ${path}`));
  useEffect(() => {
    let request = existsCache.get(path);
    if (!request) {
      request = fetch(staticFile(path), { method: "HEAD" })
        .then(
          (res) =>
            res.ok &&
            (res.headers.get("content-type") ?? "").startsWith("image/"),
        )
        .catch(() => false);
      existsCache.set(path, request);
    }
    request.then((ok) => {
      setExists(ok);
      continueRender(handle);
    });
  }, [handle, path]);
  if (exists === undefined) {
    return undefined;
  }
  return exists ? staticFile(path) : null;
};
