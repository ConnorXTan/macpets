import React from "react";
import { Easing, interpolate, useCurrentFrame } from "remotion";
import { clamp, door, marker, paperShadow, settle } from "../world";
import { Magnet, Tape } from "./Objects";

export type Hold = "tape" | "magnet" | "mustard" | "magnets";

/** An instant print's proportions for a given width: a white border on three sides, a deeper band at the bottom for the caption. */
export const printBox = (width: number, windowHeight: number) => {
  const border = Math.round(width * 0.042);
  const band = Math.round(width * 0.17);
  return { border, band, windowWidth: width - 2 * border, height: border + windowHeight + band };
};

/**
 * An instant print held up on the door. It arrives at `at` the way the
 * website presses one on: still in the hand, low and turned by its `swing`
 * with a deeper shadow, then pressed flat to its resting `tilt` (never more
 * than a degree). Tape goes on a beat later; magnets drop the last stretch.
 * The caption is written in by hand, left to right, from `captionAt`.
 */
export const Print: React.FC<{
  at: number;
  x: number;
  y: number;
  width: number;
  windowHeight: number;
  tilt?: number;
  swing?: number;
  hold?: Hold;
  caption?: string;
  captionAt?: number;
  captionSize?: number;
  /** The window's own colour, behind what's in it. */
  ground?: string;
  /** What's in the print's window, clipped to it. */
  children?: React.ReactNode;
}> = ({ at, x, y, width, windowHeight, tilt = 0, swing = 2.4, hold = "tape", caption, captionAt, captionSize, ground = door.screen, children }) => {
  const frame = useCurrentFrame();
  const t = frame - at;
  const { border, band, windowWidth, height } = printBox(width, windowHeight);
  // 1 while it's still in the hand, 0 once it's pressed flat.
  const held = interpolate(t, [0, 26], [1, 0], { ...clamp, easing: Easing.bezier(...settle) });
  const tapeOn = interpolate(t, [12, 24], [0, 1], { ...clamp, easing: Easing.bezier(...settle) });
  const magnetDrop = interpolate(t, [10, 22], [1, 0], { ...clamp, easing: Easing.bezier(0.5, 0, 0.75, 0) });
  const written = interpolate(frame - (captionAt ?? at + 30), [0, 26], [0, 1], { ...clamp, easing: Easing.bezier(0.45, 0, 0.55, 1) });
  const tapeW = width * 0.3;
  const magnet = Math.round(width * 0.075);

  return (
    <div
      style={{
        position: "absolute",
        left: x,
        top: y,
        width,
        height,
        opacity: interpolate(t, [0, 6], [0, 1], clamp),
        translate: `0px ${held * 72}px`,
        rotate: `${tilt + held * (swing - tilt)}deg`,
        scale: String(1 + held * 0.035),
      }}
    >
      <div style={{ position: "absolute", inset: 0, background: door.paper, boxShadow: paperShadow(held) }} />
      <div
        style={{
          position: "absolute",
          left: border,
          top: border,
          width: windowWidth,
          height: windowHeight,
          background: ground,
          overflow: "hidden",
        }}
      >
        {children}
      </div>
      {caption ? (
        <div
          style={{
            position: "absolute",
            left: border,
            right: border,
            top: border + windowHeight,
            height: band,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            fontFamily: marker,
            fontWeight: 500,
            fontSize: captionSize ?? band * 0.44,
            color: door.ink,
            whiteSpace: "nowrap",
            clipPath: `inset(-20% ${(1 - written) * 100}% -20% 0)`,
          }}
        >
          {caption}
        </div>
      ) : null}
      {hold === "tape" ? (
        <Tape
          width={tapeW}
          height={tapeW * 0.27}
          style={{
            left: width * 0.5 - tapeW / 2,
            top: -tapeW * 0.27 * 0.45,
            rotate: "-3deg",
            opacity: tapeOn,
            scale: String(interpolate(tapeOn, [0, 1], [1.15, 1])),
          }}
        />
      ) : null}
      {hold === "magnet" || hold === "mustard" ? (
        <Magnet
          size={magnet}
          color={hold === "magnet" ? "berry" : "mustard"}
          style={{ left: width / 2 - magnet / 2, top: -magnet * 0.42 - magnetDrop * magnet * 0.6, opacity: 1 - magnetDrop }}
        />
      ) : null}
      {hold === "magnets" ? (
        <>
          <Magnet size={magnet} color="berry" style={{ left: width * 0.12, top: -magnet * 0.42 - magnetDrop * magnet * 0.6, opacity: 1 - magnetDrop }} />
          <Magnet size={magnet} color="mustard" style={{ right: width * 0.12, top: -magnet * 0.42 - magnetDrop * magnet * 0.6, opacity: 1 - magnetDrop }} />
        </>
      ) : null}
    </div>
  );
};
