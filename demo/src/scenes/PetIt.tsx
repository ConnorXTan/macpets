import React from "react";
import { Easing, Interactive, interpolate, useCurrentFrame } from "remotion";
import { Caption } from "../components/Caption";
import { CuppedHand, handCover, handStroke, lightLevel } from "../components/Hand";
import { LightMeter } from "../components/LightMeter";
import { MacStage, SENSOR, closeCamera, toFrame } from "../components/MacStage";
import { PettedPet } from "../components/PettedPet";
import { XPCard } from "../components/XPCard";
import { useLayout } from "../layout";
import { colors, fontFamily } from "../theme";
import { BEATS } from "../timings";
import { hookCamera } from "./Hook";

const b = BEATS.pet;
const easeOut = Easing.bezier(0.16, 1, 0.3, 1);
const easeInOut = Easing.bezier(0.65, 0, 0.35, 1);
const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/**
 * Covering the light sensor pets the pet: the camera pushes in on the
 * sensor beside the camera, a hand cups over it, the light meter drops past
 * the line, and the pet purrs with hearts and a "+1" for every second.
 */
export const PetIt: React.FC = () => {
  const frame = useCurrentFrame();
  const layout = useLayout();
  const { portrait } = layout;

  const cover = handCover(frame, b);
  const level = lightLevel(frame, b);
  const callout = interpolate(frame, [b.sensorCallout, b.sensorCallout + 20, b.handIn, b.handIn + 16], [0, 1, 1, 0], clamp);
  const pulse = ((frame - b.sensorCallout) % 40) / 40;
  const close = closeCamera(portrait);
  const start = hookCamera(portrait);
  const sensor = toFrame(SENSOR, close, layout);
  const meterIn = interpolate(frame, [b.handIn - 20, b.handIn], [0, 1], clamp);
  const meterSlide = interpolate(frame, [b.handIn - 20, b.handIn + 10], [40, 0], { ...clamp, easing: easeOut });

  return (
    <>
      <MacStage
        camera={{
          // Pushes in from the hook's framing to the close-up on the sensor.
          zoom: interpolate(frame, [0, b.zoomEnd], [start.zoom, close.zoom], { ...clamp, easing: easeInOut }),
          cy: interpolate(frame, [0, b.zoomEnd], [start.cy, close.cy], { ...clamp, easing: easeInOut }),
        }}
        dim={cover * 0.85}
        pet={<PettedPet clip="petted" pettedAt={b.dark} glowAt={b.glow} />}
        overlay={<CuppedHand cover={cover} stroke={handStroke(frame, b)} />}
      />
      {/* callout: where the sensor is */}
      <svg
        width={layout.width}
        height={layout.height}
        style={{ position: "absolute", left: 0, top: 0, opacity: callout }}
      >
        <circle
          cx={sensor.x}
          cy={sensor.y}
          r={10 + pulse * 26}
          fill="none"
          stroke={colors.mochi}
          strokeWidth={3}
          opacity={1 - pulse}
        />
        <circle cx={sensor.x} cy={sensor.y} r={9} fill="none" stroke={colors.mochi} strokeWidth={3} />
        <path
          d={`M ${sensor.x - 8} ${sensor.y + 12} L ${sensor.x - 80} ${sensor.y + 110} L ${sensor.x - 150} ${sensor.y + 110}`}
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
          right: layout.width - (sensor.x - 166),
          top: sensor.y + 88,
          fontFamily,
          fontSize: 40,
          fontWeight: 600,
          color: colors.mochi,
          whiteSpace: "nowrap",
          opacity: callout,
          textShadow: "0 3px 20px rgba(0,0,0,0.6)",
        }}
      >
        light sensor
      </Interactive.Div>
      {/* the sensor's reading on one side of the pet, its level on the other */}
      <LightMeter
        level={level}
        style={{
          position: "absolute",
          right: portrait ? 40 : 80,
          top: portrait ? 640 : 180,
          scale: portrait ? "0.75" : undefined,
          transformOrigin: "top right",
          translate: `${meterSlide}px 0px`,
          opacity: meterIn,
        }}
      />
      <XPCard
        name="Mochi"
        level={3}
        startXP={240}
        levelXP={500}
        from={b.dark}
        to={b.glow}
        style={{
          position: "absolute",
          left: portrait ? 40 : 80,
          top: portrait ? 640 : 180,
          scale: portrait ? "0.75" : undefined,
          transformOrigin: "top left",
          translate: `${-meterSlide}px 0px`,
          opacity: meterIn,
        }}
      />
      <Caption title="Cover the light sensor to pet" sub="Every pet earns XP" enterAt={40} />
    </>
  );
};
