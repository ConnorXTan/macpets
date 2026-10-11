import React from "react";
import { door, sans } from "../world";
import { Paw } from "./Objects";

/**
 * The top of a MacBook screen, as the website's light-sensor print draws it:
 * a full-width bezel band (no notch) with the camera in the middle and the
 * light sensor's small dot at 44% across, a pale menu bar under it with the
 * app's paw at the right. Sized to fill a print window `width` wide.
 */
export const screenTop = (width: number) => {
  const bezel = Math.round(width * 0.062);
  return {
    bezel,
    menu: Math.round(width * 0.045),
    camera: { x: width * 0.5, y: bezel / 2 },
    sensor: { x: width * 0.44, y: bezel / 2 },
  };
};

export const ScreenTop: React.FC<{ width: number }> = ({ width }) => {
  const g = screenTop(width);
  const cam = g.bezel * 0.36;
  const dot = g.bezel * 0.16;
  return (
    <>
      <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: g.bezel, background: door.bezel }} />
      <div
        style={{
          position: "absolute",
          left: g.camera.x - cam / 2,
          top: g.camera.y - cam / 2,
          width: cam,
          height: cam,
          borderRadius: "50%",
          background: "#0d0c0c",
          boxShadow: `inset 0 0 0 ${cam * 0.14}px #34302e`,
        }}
      />
      <div
        style={{
          position: "absolute",
          left: g.sensor.x - dot / 2,
          top: g.sensor.y - dot / 2,
          width: dot,
          height: dot,
          borderRadius: "50%",
          background: "#7d7672",
        }}
      />
      {/* the menu bar, with the app's paw at the right */}
      <div
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: g.bezel,
          height: g.menu,
          background: "rgba(255, 255, 255, 0.55)",
          display: "flex",
          alignItems: "center",
          justifyContent: "flex-end",
          gap: g.menu * 0.5,
          paddingRight: g.menu * 0.6,
        }}
      >
        <div style={{ width: g.menu * 0.9, height: g.menu * 0.3, borderRadius: g.menu, background: "rgba(37, 32, 29, 0.16)" }} />
        <div style={{ width: g.menu * 0.6, height: g.menu * 0.3, borderRadius: g.menu, background: "rgba(37, 32, 29, 0.16)" }} />
        <Paw size={g.menu * 0.62} color={door.ink} />
      </div>
    </>
  );
};

/**
 * The app's light meter (Settings, Petting): a cream chip, "Light sensor",
 * a mint fill for how much light the hand is blocking and a paw on the tick
 * at 80%, past which petting counts.
 */
export const Meter: React.FC<{ width: number; level: number; style?: React.CSSProperties }> = ({ width, level, style }) => {
  const h = width * 0.2;
  const label = width * 0.062;
  const track = { left: width * 0.48, width: width * 0.46, height: width * 0.03 };
  return (
    <div
      style={{
        position: "absolute",
        width,
        height: h,
        borderRadius: h * 0.32,
        background: door.chip,
        boxShadow: "0 2px 3px rgba(37, 32, 29, 0.1), 0 12px 20px -12px rgba(37, 32, 29, 0.3)",
        ...style,
      }}
    >
      <div
        style={{
          position: "absolute",
          left: width * 0.06,
          top: h / 2 - label * 0.62,
          fontFamily: sans,
          fontWeight: 700,
          fontSize: label,
          lineHeight: 1.2,
          color: door.ink,
          whiteSpace: "nowrap",
        }}
      >
        Light sensor
      </div>
      <div
        style={{
          position: "absolute",
          left: track.left,
          top: h * 0.6 - track.height / 2,
          width: track.width,
          height: track.height,
          borderRadius: track.height,
          background: door.track,
          overflow: "hidden",
        }}
      >
        <div style={{ width: `${level * 100}%`, height: "100%", borderRadius: track.height, background: door.mint }} />
      </div>
      {/* the tick at 80%, with its paw */}
      <div
        style={{
          position: "absolute",
          left: track.left + track.width * 0.8 - 1.5,
          top: h * 0.6 - track.height * 1.1,
          width: 3,
          height: track.height * 2.2,
          background: "#6f625a",
        }}
      />
      <Paw
        size={label * 0.95}
        color="#6f625a"
        style={{ position: "absolute", left: track.left + track.width * 0.8 - label * 0.47, top: h * 0.6 - track.height * 1.1 - label * 1.02 }}
      />
    </div>
  );
};
