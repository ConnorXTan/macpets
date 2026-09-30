import React from "react";
import { Img, staticFile, useCurrentFrame } from "remotion";
import {
  Activity,
  CANVAS_H,
  CANVAS_W,
  ClipName,
  activityAt,
  useClip,
} from "./manifest";
import { PlaceholderPet } from "./PlaceholderPet";

export type PetClipProps = {
  clip: ClipName;
  /**
   * Which clip frame shows on this sequence's first frame, relative to the
   * start of `segment` (or of the clip). Negative holds the first frame for
   * that long, so `startAt={-30}` waits half a second before playing.
   */
  startAt?: number;
  /** Play only this activity's frames (e.g. just the glowing bounce). */
  segment?: Activity;
  /** Wrap around instead of holding the last frame. */
  loop?: boolean;
  /** Display width; the height follows the 5:3 canvas. */
  width?: number;
  style?: React.CSSProperties;
};

const pad = (n: number) => String(n).padStart(5, "0");

/** Clip frame for a sequence-local frame. Exported for sync maths in scenes. */
export const clipFrameAt = (
  local: number,
  range: { from: number; to: number },
  startAt: number,
  loop: boolean,
) => {
  const length = range.to - range.from + 1;
  const f = Math.max(0, local + startAt);
  return range.from + (loop ? f % length : Math.min(f, length - 1));
};

/**
 * Plays one of the app's rendered PNG sequences in step with the timeline,
 * or a drawn stand-in when that clip hasn't been rendered yet.
 */
export const PetClip: React.FC<PetClipProps> = ({
  clip,
  startAt = 0,
  segment,
  loop = false,
  width = CANVAS_W,
  style,
}) => {
  const frame = useCurrentFrame();
  const info = useClip(clip);
  const range = segment ? info.segment(segment) : { from: 0, to: info.frames - 1 };
  const f = clipFrameAt(frame, range, startAt, loop);
  const height = (width * CANVAS_H) / CANVAS_W;

  return (
    <div style={{ width, height, position: "relative", ...style }}>
      {info.real ? (
        <Img
          src={staticFile(`frames/${clip}/frame-${pad(f)}.png`)}
          style={{ width, height, display: "block" }}
        />
      ) : (
        <PlaceholderPet
          activity={activityAt(info, f)}
          t={f / 60}
          species={info.species}
          gloomy={clip === "gloomy"}
        />
      )}
    </div>
  );
};
