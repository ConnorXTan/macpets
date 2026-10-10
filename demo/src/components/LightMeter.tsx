import React from "react";
import { colors, fontFamily } from "../theme";
import { HeartShape } from "./Icons";

const BAR_H = 300;

/**
 * The ambient light sensor's reading as a glassy gauge: a level that drops
 * past the threshold when a hand covers the sensor.
 */
export const LightMeter: React.FC<{
  /** 0..1 */
  level: number;
  threshold?: number;
  style?: React.CSSProperties;
}> = ({ level, threshold = 0.22, style }) => {
  const covered = level < threshold;
  const lux = Math.round(Math.pow(level, 2.2) * 420);
  return (
    <div
      style={{
        width: 300,
        padding: "30px 32px",
        borderRadius: 36,
        background: "rgba(28, 22, 30, 0.72)",
        border: "1px solid rgba(255,255,255,0.1)",
        boxShadow: "0 30px 80px rgba(0,0,0,0.5)",
        fontFamily,
        color: colors.ink,
        boxSizing: "border-box",
        ...style,
      }}
    >
      <div style={{ fontSize: 26, fontWeight: 600, color: colors.inkSoft }}>
        Light sensor
      </div>
      <div
        style={{
          fontSize: 64,
          fontWeight: 700,
          letterSpacing: "-0.03em",
          marginTop: 4,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        {lux}
        <span style={{ fontSize: 30, fontWeight: 600, color: colors.inkSoft }}> lux</span>
      </div>
      <div style={{ display: "flex", gap: 22, marginTop: 22, alignItems: "flex-end" }}>
        <div
          style={{
            position: "relative",
            width: 56,
            height: BAR_H,
            borderRadius: 18,
            background: "rgba(255,255,255,0.07)",
            overflow: "hidden",
          }}
        >
          <div
            style={{
              position: "absolute",
              left: 0,
              right: 0,
              bottom: 0,
              height: BAR_H * level,
              borderRadius: 18,
              background: covered
                ? `linear-gradient(to top, ${colors.berry}, ${colors.heart})`
                : "linear-gradient(to top, #F2994A, #FFD58A)",
            }}
          />
        </div>
        <div style={{ position: "relative", height: BAR_H, flex: 1 }}>
          <div
            style={{
              position: "absolute",
              left: -78,
              right: 0,
              bottom: BAR_H * threshold,
              borderTop: "3px dashed rgba(255,255,255,0.55)",
            }}
          />
          <div
            style={{
              position: "absolute",
              left: 0,
              bottom: BAR_H * threshold + 12,
              fontSize: 24,
              fontWeight: 600,
              color: colors.inkSoft,
              lineHeight: 1.15,
            }}
          >
            covered
          </div>
        </div>
      </div>
      <div
        style={{
          marginTop: 26,
          height: 56,
          borderRadius: 28,
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          gap: 10,
          fontSize: 26,
          fontWeight: 700,
          background: covered ? colors.berry : "rgba(255,255,255,0.08)",
          color: covered ? "#fff" : colors.inkSoft,
        }}
      >
        {covered ? (
          <svg width={26} height={26} viewBox="-13 -13 26 26">
            <HeartShape size={22} color="#fff" />
          </svg>
        ) : null}
        {covered ? "Petting" : "Bright"}
      </div>
    </div>
  );
};
