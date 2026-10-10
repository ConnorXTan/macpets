import React from "react";
import { ink } from "../world";

/** The laptop pictogram's proportions, in px of its own width. */
export const laptop = (x: number, top: number, width: number) => {
  const bezel = Math.round(width * 0.045);
  const cx = x + width / 2;
  return {
    x,
    top,
    width,
    bezel,
    stroke: Math.max(10, Math.round(width * 0.011)),
    radius: Math.round(width * 0.03),
    camera: { x: cx, y: top + bezel / 2 },
    /** The ambient light sensor, beside the camera. */
    sensor: { x: cx + width * 0.036, y: top + bezel / 2 },
  };
};

export type LaptopGeometry = ReturnType<typeof laptop>;

/**
 * The top of a MacBook drawn as a navy line pictogram, like the "how to"
 * art on a pack. Its screen is the bag's die-cut window: the pet shows
 * through it. The lid runs off the bottom of the frame.
 */
export const Laptop: React.FC<{ g: LaptopGeometry; frameHeight: number }> = ({ g, frameHeight }) => {
  const height = frameHeight - g.top + g.radius * 2;
  return (
    <>
      {/* the lid and its screen window */}
      <div
        style={{
          position: "absolute",
          left: g.x,
          top: g.top,
          width: g.width,
          height,
          borderRadius: g.radius,
          background: ink.screen,
          border: `${g.stroke}px solid ${ink.navy}`,
          boxSizing: "border-box",
          overflow: "hidden",
        }}
      >
        <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: g.bezel - g.stroke, background: ink.navy }} />
      </div>
      {/* camera and light sensor in the bezel */}
      <div
        style={{
          position: "absolute",
          left: g.camera.x - g.bezel * 0.2,
          top: g.camera.y - g.bezel * 0.2,
          width: g.bezel * 0.4,
          height: g.bezel * 0.4,
          borderRadius: "50%",
          background: "#0E1B2E",
          boxShadow: `inset 0 0 0 ${Math.max(2, g.bezel * 0.06)}px #3B5378`,
        }}
      />
      <div
        style={{
          position: "absolute",
          left: g.sensor.x - g.bezel * 0.09,
          top: g.sensor.y - g.bezel * 0.09,
          width: g.bezel * 0.18,
          height: g.bezel * 0.18,
          borderRadius: "50%",
          background: "#8FA3BF",
        }}
      />
    </>
  );
};
