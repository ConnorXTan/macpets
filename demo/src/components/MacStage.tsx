import React from "react";
import { AbsoluteFill } from "remotion";
import { useLayout } from "../layout";
import { colors, fontFamily, sceneBackground } from "../theme";
import { Battery, Paw, Wifi } from "./Icons";
import { CANVAS_H, CANVAS_W } from "./manifest";

/**
 * A MacBook's display, laid out in points (the world units here), with a
 * camera that frames it. The camera and the light sensor beside it sit in
 * the bezel above the screen, as on the website; no notch, since the pet
 * can live anywhere on the screen. Everything that belongs to the laptop
 * (pet, hand, callouts) is placed in these same points so it stays glued to
 * the screen while the camera moves.
 */
export const SCREEN_W = 1512;
export const SCREEN_H = 982;
export const MENU_H = 30;
export const SCREEN_CX = SCREEN_W / 2;
/** The pet's window sits on the desktop just under the menu bar, centred. */
export const PET_X = SCREEN_CX - CANVAS_W / 2;
export const PET_Y = MENU_H + 4;

const LID = 22;
/** The camera and, beside it, the ambient light sensor, in the top bezel. */
export const CAMERA = { x: SCREEN_CX, y: -LID / 2 };
export const SENSOR = { x: SCREEN_CX + 26, y: -LID / 2 };

export type Camera = { zoom: number; cy: number; cx?: number };

/**
 * The close-up on the sensor and the pet that the petting scenes share. The
 * portrait frame is narrower and taller, so it frames wider and lower: the
 * hand reaching down from above the lid has room, and the cards sit either
 * side of the pet.
 */
export const closeCamera = (portrait: boolean): Camera =>
  portrait ? { zoom: 2.0, cy: 240 } : { zoom: 2.4, cy: 182 };

/** Where a stage point lands in the frame for a camera, in pixels. */
export const toFrame = (p: { x: number; y: number }, camera: Camera, size: { width: number; height: number }) => {
  const { zoom, cy, cx = SCREEN_CX } = camera;
  return { x: size.width / 2 + (p.x - cx) * zoom, y: size.height / 2 + (p.y - cy) * zoom };
};

const BezelEyes: React.FC = () => (
  <svg
    width={80}
    height={LID}
    viewBox={`-40 ${-LID} 80 ${LID}`}
    style={{ position: "absolute", left: CAMERA.x - 40, top: -LID, overflow: "visible" }}
  >
    {/* camera lens */}
    <circle cx={0} cy={CAMERA.y} r={5.2} fill="#0B0D14" />
    <circle cx={0} cy={CAMERA.y} r={3} fill="#131A2E" />
    <circle cx={-1.2} cy={CAMERA.y - 1.2} r={1} fill="rgba(140,170,255,0.35)" />
    {/* ambient light sensor */}
    <circle cx={SENSOR.x - CAMERA.x} cy={SENSOR.y} r={2.4} fill="#1A1B20" />
  </svg>
);

const MenuBar: React.FC = () => {
  const item: React.CSSProperties = { marginRight: 22, fontWeight: 500 };
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        width: SCREEN_W,
        height: MENU_H,
        background: "rgba(14, 10, 22, 0.5)",
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        padding: "0 18px",
        boxSizing: "border-box",
        fontFamily,
        fontSize: 13.5,
        color: "rgba(255,255,255,0.92)",
      }}
    >
      <div style={{ display: "flex" }}>
        <span style={{ ...item, fontWeight: 700 }}>Finder</span>
        <span style={item}>File</span>
        <span style={item}>Edit</span>
        <span style={item}>View</span>
        <span style={item}>Go</span>
        <span style={item}>Window</span>
        <span style={item}>Help</span>
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
        <Paw size={16} color="rgba(255,255,255,0.92)" />
        <Wifi size={16} color="rgba(255,255,255,0.92)" />
        <Battery size={14} color="rgba(255,255,255,0.92)" />
        <span style={{ fontWeight: 500 }}>Tue 9:41</span>
      </div>
    </div>
  );
};

export const MacStage: React.FC<{
  camera: Camera;
  /** Sits in the pet's window, 400x240 pt on the desktop, clipped to the screen. */
  pet?: React.ReactNode;
  /** 0..1: how much light is kept off the top of the screen (a hand's shadow). */
  dim?: number;
  /** Drawn above the laptop, in screen points (hand, callouts). */
  overlay?: React.ReactNode;
}> = ({ camera, pet, dim = 0, overlay }) => {
  const { width, height } = useLayout();
  const { zoom, cy, cx = SCREEN_CX } = camera;
  return (
    <AbsoluteFill style={{ background: sceneBackground, overflow: "hidden" }}>
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          width: SCREEN_W,
          height: SCREEN_H,
          transformOrigin: "0 0",
          transform: `translate(${width / 2 - cx * zoom}px, ${height / 2 - cy * zoom}px) scale(${zoom})`,
        }}
      >
        {/* the base, seen edge-on below the lid */}
        <div
          style={{
            position: "absolute",
            left: -110,
            top: SCREEN_H + LID + 2,
            width: SCREEN_W + 220,
            height: 26,
            borderRadius: "4px 4px 22px 22px",
            background: "linear-gradient(180deg, #7A7A82 0%, #4A4A51 35%, #2A2A2F 100%)",
            boxShadow: "0 30px 60px rgba(0,0,0,0.6)",
          }}
        >
          <div
            style={{
              position: "absolute",
              left: (SCREEN_W + 220) / 2 - 130,
              top: 0,
              width: 260,
              height: 8,
              borderRadius: "0 0 10px 10px",
              background: "#2E2E33",
            }}
          />
        </div>
        {/* the lid: aluminium rim and black bezel */}
        <div
          style={{
            position: "absolute",
            left: -LID,
            top: -LID,
            width: SCREEN_W + 2 * LID,
            height: SCREEN_H + 2 * LID,
            borderRadius: 30,
            background: colors.bezel,
            boxShadow:
              "0 0 0 2.5px #3B3B41, 0 0 0 3.5px #1A1A1D, 0 40px 120px rgba(0,0,0,0.7)",
          }}
        />
        <BezelEyes />
        <div
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            width: SCREEN_W,
            height: SCREEN_H,
            borderRadius: "10px 10px 6px 6px",
            overflow: "hidden",
            background:
              "radial-gradient(ellipse 60% 70% at 18% 105%, rgba(242,153,74,0.55), transparent 70%), radial-gradient(ellipse 55% 60% at 88% 0%, rgba(126,92,214,0.5), transparent 70%), linear-gradient(165deg, #2B2046 0%, #17121F 55%, #22151B 100%)",
          }}
        >
          <MenuBar />
          <div
            style={{
              position: "absolute",
              left: PET_X,
              top: PET_Y,
              width: CANVAS_W,
              height: CANVAS_H,
            }}
          >
            {pet}
          </div>
          {dim > 0 ? (
            <div
              style={{
                position: "absolute",
                inset: 0,
                background: `radial-gradient(ellipse 420px 320px at ${SENSOR.x}px 0px, rgba(0,0,0,${0.78 * dim}), rgba(0,0,0,${0.35 * dim}) 55%, rgba(0,0,0,${0.12 * dim}) 100%)`,
              }}
            />
          ) : null}
        </div>
        {overlay}
      </div>
    </AbsoluteFill>
  );
};
