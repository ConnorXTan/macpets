import React from "react";
import { Easing, Interactive, interpolate, useCurrentFrame } from "remotion";
import { Caption } from "../components/Caption";
import { CuppedHand, handCover, handStroke, lightLevel } from "../components/Hand";
import { LightMeter } from "../components/LightMeter";
import { CLOSE_CAMERA, NotchStage, SENSOR } from "../components/NotchStage";
import { PettedPet } from "../components/PettedPet";
import { colors, fontFamily } from "../theme";
import { BEATS } from "../timings";
import { HOOK_CAMERA } from "./Hook";

const b = BEATS.hand;
const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
const easeInOut = Easing.bezier(0.65, 0, 0.35, 1);

/** Where the sensor lands on screen at the close-up framing. */
const sensorOnScreen = {
  x: 960 + (SENSOR.x - 756) * CLOSE_CAMERA.zoom,
  y: 540 + (SENSOR.y - CLOSE_CAMERA.cy) * CLOSE_CAMERA.zoom,
};

export const CupHand: React.FC = () => {
  const frame = useCurrentFrame();

  const cover = handCover(frame, b);
  const level = lightLevel(frame, b);
  const callout = interpolate(frame, [b.sensorCallout, b.sensorCallout + 20, b.handIn, b.handIn + 16], [0, 1, 1, 0], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const pulse = ((frame - b.sensorCallout) % 40) / 40;

  return (
    <>
      <NotchStage
        camera={{
          // Pushes in from the hook's framing to the close-up on the notch.
          zoom: interpolate(frame, [0, b.zoomEnd], [HOOK_CAMERA.zoom, CLOSE_CAMERA.zoom], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: easeInOut,
          }),
          cy: interpolate(frame, [0, b.zoomEnd], [HOOK_CAMERA.cy, CLOSE_CAMERA.cy], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: easeInOut,
          }),
        }}
        dim={cover * 0.85}
        pet={<PettedPet clip="petted" pettedAt={b.dark} glowAt={b.glow} />}
        overlay={<CuppedHand cover={cover} stroke={handStroke(frame, b)} />}
      />
      {/* callout: where the sensor is */}
      <svg
        width={1920}
        height={1080}
        style={{ position: "absolute", left: 0, top: 0, opacity: callout }}
      >
        <circle
          cx={sensorOnScreen.x}
          cy={sensorOnScreen.y}
          r={10 + pulse * 26}
          fill="none"
          stroke={colors.mochi}
          strokeWidth={3}
          opacity={1 - pulse}
        />
        <circle cx={sensorOnScreen.x} cy={sensorOnScreen.y} r={9} fill="none" stroke={colors.mochi} strokeWidth={3} />
        <path
          d={`M ${sensorOnScreen.x - 8} ${sensorOnScreen.y + 12} L ${sensorOnScreen.x - 80} ${sensorOnScreen.y + 110} L ${sensorOnScreen.x - 150} ${sensorOnScreen.y + 110}`}
          stroke={colors.mochi}
          strokeWidth={3}
          fill="none"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
      <Interactive.Div
        name="Sensor label"
        style={{
          position: "absolute",
          right: 1920 - (sensorOnScreen.x - 166),
          top: sensorOnScreen.y + 88,
          fontFamily,
          fontSize: 40,
          fontWeight: 600,
          color: colors.mochi,
          opacity: callout,
          textShadow: "0 3px 20px rgba(0,0,0,0.6)",
        }}
      >
        ambient light sensor
      </Interactive.Div>
      <LightMeter
        level={level}
        style={{
          position: "absolute",
          right: 80,
          top: 230,
          opacity: interpolate(frame, [b.handIn - 20, b.handIn], [0, 1], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          }),
          translate: interpolate(frame, [b.handIn - 20, b.handIn + 10], ["40px 0px", "0px 0px"], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: easeOut,
          }),
        }}
      />
      <Caption title="Cup your hand over it" sub="The light sensor lives in the notch" enterAt={40} />
    </>
  );
};
