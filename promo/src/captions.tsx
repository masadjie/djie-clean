import React from "react";
import { AbsoluteFill, interpolate, useCurrentFrame, useVideoConfig } from "remotion";
import { C, FONT } from "./ui";

export const useV = () => {
  const { width, height } = useVideoConfig();
  return height > width;
};

// Caption karaoke: timing tiap kata dari forced alignment ElevenLabs (src/words.json)
export type Word = { w: string; s: number; e: number };
function lines(words: Word[], max: number): Word[][] {
  const out: Word[][] = [];
  let cur: Word[] = [];
  words.forEach((w, i) => {
    cur.push(w);
    const punct = /[.,!?]$/.test(w.w);
    const rest = words.length - i - 1;
    // Putus di tanda baca atau saat penuh; hindari sisa satu kata sendirian
    if ((punct && cur.length >= 2) || cur.length >= max || (punct && rest === 0)) {
      if (rest === 1 && cur.length < max + 1) return;
      out.push(cur);
      cur = [];
    }
  });
  if (cur.length) out.push(cur);
  return out;
}
export const Captions: React.FC<{ name: string; words?: Record<string, Word[]> }> = ({ name, words: source }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const words = (source ?? {})[name];
  if (!words?.length) return null;
  const t = frame / 30;
  const ls = lines(words, v ? 4 : 6);
  const idx = ls.findIndex((l, i) => {
    const start = l[0].s - 0.08;
    const end = i + 1 < ls.length ? ls[i + 1][0].s - 0.08 : l[l.length - 1].e + 0.5;
    return t >= start && t < end;
  });
  if (idx < 0) return null;
  const line = ls[idx];
  const local = t - (line[0].s - 0.08);
  const end = idx + 1 < ls.length ? ls[idx + 1][0].s - 0.08 : line[line.length - 1].e + 0.5;
  const o = Math.min(1, local / 0.12) * (idx + 1 < ls.length ? 1 : Math.min(1, (end - t) / 0.2));
  const pop = interpolate(local, [0, 0.15], [0.94, 1], { extrapolateRight: "clamp" });
  return (
    <AbsoluteFill style={{ justifyContent: "flex-end", alignItems: "center", paddingBottom: v ? 250 : 54, pointerEvents: "none" }}>
      <div
        style={{
          maxWidth: v ? 960 : 1560,
          padding: v ? "18px 30px" : "14px 30px",
          borderRadius: 20,
          background: "rgba(5,7,10,0.74)",
          border: "1px solid rgba(255,255,255,0.1)",
          backdropFilter: "blur(10px)",
          fontFamily: FONT,
          fontSize: v ? 56 : 42,
          fontWeight: 700,
          letterSpacing: "-0.01em",
          textAlign: "center",
          lineHeight: 1.22,
          opacity: o,
          transform: `scale(${pop})`,
          boxShadow: "0 20px 50px -20px rgba(0,0,0,0.8)",
        }}
      >
        {line.map((w, i) => {
          const active = t >= w.s - 0.03 && t < w.e + 0.05;
          const spoken = t >= w.e;
          return (
            <span key={i} style={{ color: active ? C.teal : spoken ? "#fff" : "rgba(255,255,255,0.55)", transition: "none" }}>
              {w.w}
              {i < line.length - 1 ? " " : ""}
            </span>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};
