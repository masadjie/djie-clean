import React from "react";
import { AbsoluteFill, Audio, interpolate, Sequence, spring, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import VO from "./vo-durations.json";
import WORDS_RAW from "./words.json";
import { Captions, Word } from "./captions";
import { AppleIcon, AppWindow, Background, C, Cursor, FONT, GRAD, Kinetic, Logo, MONO, useSpring } from "./ui";

// Video promo Djie Clean, vertikal 1080×1920 untuk Reels / TikTok / Shorts / status WA.
// Narasi: narration.json → public/vo/*.mp3 (ElevenLabs "Senandika", eleven_v3) + src/words.json (caption karaoke).
// Zona aman: teks penting di antara y≈230 dan y≈1690.

const WORDS = WORDS_RAW as Record<string, Word[]>;
const VOD = VO as Record<string, number>;
const FPS = 30;
const OVERLAP = 10;
const voDelay = (n: string) => (n === "hook" ? 4 : 8);
const voFrames = (n: string) => Math.ceil((VOD[n] ?? 0) * FPS);
/** Frame (relatif scene) saat kata ke-i narasi scene `n` mulai diucapkan. */
const wf = (n: string, i: number) => voDelay(n) + Math.round((WORDS[n]?.[i]?.s ?? 0) * FPS);

const ORDER = ["hook", "logo", "scan", "map", "chat", "files", "guard", "speed", "safe", "cta"];
const PAD: Record<string, number> = { hook: 26, logo: 30, cta: 110 };
const SCENES: [string, number][] = ORDER.map((n) => [n, voFrames(n) + voDelay(n) + (PAD[n] ?? 36)]);
export const TOTAL = SCENES.reduce((a, [, d]) => a + d, 0) - OVERLAP * (SCENES.length - 1);

const VO_SPANS: [number, number][] = (() => {
  const out: [number, number][] = [];
  let start = 0;
  for (const [n, d] of SCENES) {
    out.push([start + voDelay(n), start + voDelay(n) + voFrames(n)]);
    start += d - OVERLAP;
  }
  return out;
})();
/** Musik: lebih keras tanpa narasi, turun saat ada suara; keluar pelan di akhir. */
const musicVolume = (f: number) => {
  const near = Math.max(0, ...VO_SPANS.map(([a, b]) => (f >= a && f <= b ? 1 : f < a ? 1 - (a - f) / 8 : 1 - (f - b) / 12)));
  const base = 0.2 - 0.11 * Math.min(1, near);
  const env = interpolate(f, [0, 6, TOTAL - 60, TOTAL - 2], [0.7, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return base * env;
};

type Cue = [number, string, number];
const SFX_GAIN: Record<string, number> = { riser: 0.35, whoosh: 0.45, typing: 0.7, error: 0.7, lock: 0.7, pop: 0.9, ding: 0.8, click: 0.9 };

export const Promo: React.FC = () => {
  let start = 0;
  return (
    <AbsoluteFill style={{ background: C.bg, fontFamily: FONT }}>
      <Background />
      <Audio src={staticFile("music.mp3")} volume={(f) => musicVolume(f)} />
      {SCENES.map(([name, d]) => {
        const from = start;
        start += d - OVERLAP;
        const Comp = COMPONENTS[name];
        return (
          <Sequence key={name} from={from} durationInFrames={d} name={name}>
            <Comp d={d} />
            <Sequence from={voDelay(name)} name={`vo-${name}`}>
              <Audio src={staticFile(`vo/${name}.mp3`)} volume={0.95} />
              <Captions name={name} words={WORDS} />
            </Sequence>
            {(SFX[name]?.(d) ?? []).map(([f, sfx, vol], i) => (
              <Sequence key={i} from={Math.max(0, Math.round(f))} name={`sfx-${sfx}`}>
                <Audio src={staticFile(`sfx/${sfx}.mp3`)} volume={Math.min(1, vol * (SFX_GAIN[sfx] ?? 1))} />
              </Sequence>
            ))}
          </Sequence>
        );
      })}
    </AbsoluteFill>
  );
};

type P = { d: number };

// ---------------------------------------------------------------------------
// Komponen bantu

const Wrap: React.FC<{ d: number; children: React.ReactNode; noIn?: boolean }> = ({ d, children, noIn }) => {
  const frame = useCurrentFrame();
  const o = interpolate(frame, [0, OVERLAP, d - OVERLAP, d], [noIn ? 1 : 0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const sc = interpolate(frame, [0, OVERLAP, d - OVERLAP, d], [noIn ? 1 : 1.04, 1, 1, 0.97], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return <AbsoluteFill style={{ opacity: o, transform: `scale(${sc})` }}>{children}</AbsoluteFill>;
};

const Pop: React.FC<{ delay?: number; children: React.ReactNode; style?: React.CSSProperties; y?: number }> = ({ delay = 0, children, style, y = 30 }) => {
  const s = useSpring(delay, 14);
  return <div style={{ opacity: Math.min(1, s * 1.4), transform: `translateY(${(1 - s) * y}px) scale(${0.85 + 0.15 * s})`, ...style }}>{children}</div>;
};

const Tag: React.FC<{ children: React.ReactNode; color?: string; delay?: number }> = ({ children, color = C.teal, delay = 0 }) => (
  <Pop delay={delay} y={16}>
    <div
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: 14,
        padding: "12px 26px",
        borderRadius: 999,
        background: "rgba(255,255,255,0.06)",
        border: `1.5px solid ${color}88`,
        fontFamily: MONO,
        fontSize: 30,
        fontWeight: 700,
        letterSpacing: "0.12em",
        textTransform: "uppercase",
        color: C.ink,
      }}
    >
      <span style={{ width: 14, height: 14, borderRadius: 7, background: color, boxShadow: `0 0 18px ${color}` }} />
      {children}
    </div>
  </Pop>
);

const Head: React.FC<{ tag: string; title: string; grad?: string[]; color?: string; size?: number; top?: number }> = ({ tag, title, grad = [], color, size = 100, top = 250 }) => (
  <div style={{ position: "absolute", top, left: 50, right: 50, display: "flex", flexDirection: "column", alignItems: "center", gap: 26, textAlign: "center" }}>
    <Tag color={color}>{tag}</Tag>
    <Kinetic text={title} delay={4} size={size} gradientWords={grad} stagger={2} />
  </div>
);

const SHOT_ASPECT = 740 / 1160;
/** Screenshot app: masuk dari bawah lalu pelan-pelan zoom. */
const Shot: React.FC<{ src: string; d: number; top?: number; width?: number; zoomTo?: number; origin?: string; glow?: string; delay?: number }> = ({
  src,
  d,
  top = 660,
  width = 1000,
  zoomTo = 1.08,
  origin,
  glow,
  delay = 2,
}) => {
  const frame = useCurrentFrame();
  const s = useSpring(delay, 18);
  const zoom = interpolate(frame, [delay + 10, d], [1, zoomTo], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <div style={{ position: "absolute", left: (1080 - width) / 2, top: top + (1 - s) * 240 + Math.sin(frame / 40) * 5, opacity: s }}>
      <AppWindow src={src} width={width} aspect={SHOT_ASPECT} zoom={zoom} origin={origin} glow={glow} rotateX={(1 - s) * 10} />
    </div>
  );
};

const Chip: React.FC<{ icon: React.ReactNode; text: string; color?: string; delay?: number; size?: number }> = ({ icon, text, color = C.teal, delay = 0, size = 36 }) => (
  <Pop delay={delay}>
    <div
      style={{
        display: "inline-flex",
        alignItems: "center",
        gap: 14,
        padding: "18px 28px",
        borderRadius: 22,
        background: "rgba(16,20,28,0.92)",
        border: "1px solid rgba(255,255,255,0.12)",
        boxShadow: `0 24px 60px -24px rgba(0,0,0,0.9), 0 0 50px -22px ${color}`,
        fontFamily: FONT,
        fontSize: size,
        fontWeight: 700,
        color: C.ink,
        whiteSpace: "nowrap",
      }}
    >
      <span style={{ color, fontSize: size * 0.95 }}>{icon}</span>
      {text}
    </div>
  </Pop>
);

const Row: React.FC<{ top: number; children: React.ReactNode; gap?: number }> = ({ top, children, gap = 18 }) => (
  <div style={{ position: "absolute", top, left: 30, right: 30, display: "flex", justifyContent: "center", flexWrap: "wrap", gap }}>{children}</div>
);

/** Angka yang menghitung naik antara dua frame. */
const useCount = (to: number, from: number, until: number) => {
  const frame = useCurrentFrame();
  return interpolate(frame, [from, until], [0, to], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: (t) => 1 - Math.pow(1 - t, 3) });
};
const idNum = (v: number, dp = 1) => v.toFixed(dp).replace(".", ",");

/** Gelembung "sampah" mengkilap (sama dengan hero website). */
const Bubble: React.FC<{ x: number; y: number; size: number; color: string; big: string; small: string; delay: number; popAt?: number }> = ({
  x,
  y,
  size,
  color,
  big,
  small,
  delay,
  popAt,
}) => {
  const frame = useCurrentFrame();
  const s = useSpring(delay, 11);
  const popped = popAt !== undefined ? interpolate(frame, [popAt, popAt + 6], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }) : 0;
  const ring = popAt !== undefined ? frame - popAt : -1;
  const bob = Math.sin((frame + delay * 7) / 18) * 10;
  return (
    <div style={{ position: "absolute", left: x - size / 2, top: y - size / 2 + bob, width: size, height: size }}>
      {ring >= 0 && ring < 16 && (
        <div style={{ position: "absolute", inset: -ring * 4, borderRadius: "50%", border: `4px solid ${color}`, opacity: 1 - ring / 16 }} />
      )}
      <div
        style={{
          position: "absolute",
          inset: 0,
          borderRadius: "50%",
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          color: "#fff",
          textAlign: "center",
          transform: `scale(${s * (1 - popped) + popped * 0.0001 * (1 + 0.2 * Math.sin(frame))})`,
          opacity: 1 - popped,
          background: `radial-gradient(circle at 32% 26%, rgba(255,255,255,.55), rgba(255,255,255,0) 34%), radial-gradient(circle at 50% 60%, ${color}, ${color}99 100%)`,
          boxShadow: `inset 0 -14px 30px rgba(0,0,0,.28), 0 24px 70px -20px ${color}`,
        }}
      >
        <b style={{ fontSize: size * 0.22, fontWeight: 800, letterSpacing: "-0.02em", lineHeight: 1 }}>{big}</b>
        <span style={{ fontSize: size * 0.1, fontWeight: 600, opacity: 0.9, marginTop: 6, padding: "0 12%" }}>{small}</span>
      </div>
    </div>
  );
};

// ---------------------------------------------------------------------------
// 1. Hook: disk hampir penuh, sampah bertebaran

const JUNK: [number, number, number, string, string, string][] = [
  [205, 760, 190, "#3b7fe0", "12 GB", "Xcode"],
  [880, 720, 170, "#e0565b", "18 GB", "Backup iPhone"],
  [150, 1130, 150, "#25b35a", "3 GB", "WhatsApp"],
  [930, 1110, 140, "#d6458f", "5 GB", "Installer"],
  [250, 1440, 120, "#16a37f", "4 GB", "Cache"],
  [830, 1430, 125, "#8f6ef0", "3 GB", "node_modules"],
];

const Hook: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const fill = interpolate(frame, [0, 40], [0.6, 0.98], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: (t) => 1 - Math.pow(1 - t, 3) });
  const shake = frame > 34 && frame < 60 ? Math.sin(frame * 2.4) * 8 : 0;
  const R = 230;
  const circ = 2 * Math.PI * R;
  return (
    <Wrap d={d} noIn>
      <div style={{ position: "absolute", top: 250, left: 0, right: 0, display: "flex", justifyContent: "center" }}>
        <Kinetic text="Mac kamu lemot?" size={112} gradientWords={["lemot?"]} stagger={3} />
      </div>
      <div style={{ position: "absolute", left: 540 - 270, top: 1100 - 270, width: 540, height: 540, transform: `translateX(${shake}px)` }}>
        <svg width={540} height={540} viewBox="0 0 540 540" style={{ position: "absolute", inset: 0, transform: "rotate(-90deg)" }}>
          <circle cx={270} cy={270} r={R} fill="none" stroke="rgba(255,255,255,0.1)" strokeWidth={34} />
          <circle
            cx={270}
            cy={270}
            r={R}
            fill="none"
            stroke={fill > 0.9 ? C.red : C.orange}
            strokeWidth={34}
            strokeLinecap="round"
            strokeDasharray={`${circ * fill} ${circ}`}
            style={{ filter: `drop-shadow(0 0 24px ${C.red})` }}
          />
        </svg>
        <div style={{ position: "absolute", inset: 0, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", color: C.ink }}>
          <div style={{ fontFamily: MONO, fontSize: 30, letterSpacing: "0.18em", color: C.ink2 }}>DISK</div>
          <div style={{ fontSize: 120, fontWeight: 800, letterSpacing: "-0.04em", color: fill > 0.9 ? C.red : C.ink }}>{Math.round(fill * 100)}%</div>
          <div style={{ fontSize: 36, fontWeight: 600, color: C.ink2 }}>tinggal {idNum((1 - fill) * 494, 0)} GB</div>
        </div>
      </div>
      {JUNK.map(([x, y, s, c, b, l], i) => (
        <Bubble key={i} x={x} y={y} size={s} color={c} big={b} small={l} delay={8 + i * 4} />
      ))}
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 2. Logo

const LogoScene: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const s = useSpring(2, 10);
  const ring = frame - 4;
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", flexDirection: "column", gap: 40, paddingBottom: 200 }}>
        <div style={{ position: "relative", width: 340, height: 340 }}>
          {ring >= 0 && ring < 30 && (
            <div style={{ position: "absolute", inset: -ring * 9, borderRadius: "50%", border: `5px solid ${C.purple}`, opacity: 1 - ring / 30 }} />
          )}
          <div style={{ transform: `scale(${s}) rotate(${(1 - s) * -30}deg)` }}>
            <Logo size={340} />
          </div>
        </div>
        <Kinetic text="Djie Clean" size={150} gradientWords={["Clean"]} delay={8} stagger={4} />
        <div style={{ display: "flex", gap: 16 }}>
          <Chip icon="✦" text="Gratis" delay={wf("logo", 7)} color={C.teal} size={34} />
          <Chip icon="◆" text="Open source" delay={wf("logo", 7) + 4} color={C.purple} size={34} />
          <Chip icon="🇮🇩" text="ID · EN" delay={wf("logo", 7) + 8} color={C.blue} size={34} />
        </div>
      </AbsoluteFill>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 3. Pindai Cerdas: klik Scan → hasil menghitung naik

const Scan: React.FC<P> = ({ d }) => {
  const clickAt = wf("scan", 3) + 4;
  const found = useCount(12.4, clickAt + 6, clickAt + 60);
  // tombol Scan di screenshot (696,666 dari 1160×740) → layar
  const bx = 40 + 696 * (1000 / 1160);
  const by = 660 + 666 * (1000 / 1160);
  return (
    <Wrap d={d}>
      <Head tag="Pindai Cerdas" title="Satu klik, langsung ketemu" grad={["ketemu"]} color={C.purple} />
      <Shot src="smart-scan.jpg" d={d} glow={C.purple} zoomTo={1.04} />
      <Cursor path={[{ f: clickAt - 26, x: 900, y: 1450 }, { f: clickAt, x: bx, y: by, click: true }, { f: d, x: bx + 10, y: by + 6 }]} />
      <Row top={1340}>
        <Chip icon="🧹" text={`${idNum(found)} GB siap dibersihkan`} delay={clickAt + 6} color={C.teal} size={40} />
      </Row>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 4. Peta Ruang

const MapScene: React.FC<P> = ({ d }) => (
  <Wrap d={d}>
    <Head tag="Peta Ruang" title="Siapa yang makan tempat?" grad={["tempat?"]} color={C.blue} />
    <Shot src="space-map.jpg" d={d} glow={C.blue} zoomTo={1.22} origin="60% 55%" />
    <Row top={1340}>
      <Chip icon="◉" text="Klik gelembung, langsung masuk" delay={wf("map", 4)} color={C.blue} size={34} />
    </Row>
  </Wrap>
);

// ---------------------------------------------------------------------------
// 5. Lampiran WhatsApp: media dipilih lalu terbang ke Trash

const MEDIA = ["📷", "🎬", "📷", "🎤", "📷", "📄", "🎬", "📷", "📷", "🎬", "🎤", "📷"];
const TILE_COLORS = ["#2b6f5d", "#3a4f86", "#6a3f7a", "#7a5b2b", "#2b5f7a", "#5a2b3f"];

const Chat: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const selStart = wf("chat", 7); // "Pilih,"
  const flyStart = wf("chat", 8); // "hapus,"
  const freed = useCount(3.1, flyStart + 4, flyStart + 40);
  const cols = 4;
  const size = 190;
  const gap = 22;
  const gridW = cols * size + (cols - 1) * gap;
  const left0 = (1080 - gridW) / 2;
  const top0 = 640;
  const trash = { x: 540, y: 1430 };
  return (
    <Wrap d={d}>
      <Head tag="Lampiran Chat" title="WhatsApp numpuk bertahun-tahun?" grad={["numpuk"]} color={C.green} size={92} />
      {MEDIA.map((m, i) => {
        const cx = left0 + (i % cols) * (size + gap);
        const cy = top0 + Math.floor(i / cols) * (size + gap);
        const appear = spring({ frame: frame - 6 - i * 2, fps: FPS, config: { damping: 14 } });
        const picked = frame > selStart + i * 1.5;
        const t = interpolate(frame, [flyStart + i * 1.6, flyStart + i * 1.6 + 16], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: (x) => x * x });
        const x = cx + (trash.x - size / 2 - cx) * t;
        const y = cy + (trash.y - size / 2 - cy) * t - Math.sin(t * Math.PI) * 160;
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: x,
              top: y,
              width: size,
              height: size,
              borderRadius: 26,
              background: `linear-gradient(140deg, ${TILE_COLORS[i % TILE_COLORS.length]}, #11161f)`,
              border: picked ? `5px solid ${C.green}` : "1px solid rgba(255,255,255,0.12)",
              boxShadow: "0 20px 40px -20px rgba(0,0,0,0.9)",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              fontSize: 80,
              transform: `scale(${appear * (1 - t * 0.75)}) rotate(${t * (i % 2 ? 30 : -30)}deg)`,
              opacity: 1 - t * t,
            }}
          >
            {m}
            {picked && t < 0.2 && (
              <div style={{ position: "absolute", top: 10, right: 10, width: 44, height: 44, borderRadius: 22, background: C.green, color: "#06110f", fontSize: 30, fontWeight: 900, display: "flex", alignItems: "center", justifyContent: "center" }}>
                ✓
              </div>
            )}
          </div>
        );
      })}
      <div style={{ position: "absolute", left: trash.x - 75, top: trash.y - 75, width: 150, height: 150, fontSize: 120, textAlign: "center", opacity: interpolate(frame, [flyStart - 10, flyStart], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }), transform: `scale(${1 + (frame > flyStart + 14 && frame < flyStart + 34 ? Math.sin((frame - flyStart) * 0.9) * 0.06 : 0)})` }}>
        🗑️
      </div>
      <Row top={1250}>
        <Chip icon="✓" text={`${idNum(freed)} GB lega`} delay={flyStart + 20} color={C.green} size={44} />
      </Row>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 6. File besar, kembar, aplikasi

const Files: React.FC<P> = ({ d }) => (
  <Wrap d={d}>
    <Head tag="File & Aplikasi" title="Bersihkan sekaligus" grad={["sekaligus"]} color={C.orange} />
    <Shot src="large-files.jpg" d={d} glow={C.orange} top={600} />
    <Row top={1290} gap={14}>
      <Chip icon="📦" text="File besar" delay={wf("files", 0)} color={C.orange} size={32} />
      <Chip icon="👯" text="File kembar" delay={wf("files", 2)} color={C.blue} size={32} />
      <Chip icon="🧩" text="Uninstaller" delay={wf("files", 5)} color={C.purple} size={32} />
    </Row>
  </Wrap>
);

// ---------------------------------------------------------------------------
// 7. Keamanan & monitor

const Guard: React.FC<P> = ({ d }) => (
  <Wrap d={d}>
    <Head tag="Aman & kepantau" title="Jaga Mac tetap sehat" grad={["sehat"]} color={C.teal} />
    <Shot src="monitor.jpg" d={d} glow={C.teal} top={600} zoomTo={1.12} origin="50% 20%" />
    <Row top={1290} gap={14}>
      <Chip icon="🛡️" text="Malware" delay={wf("guard", 0)} color={C.red} size={32} />
      <Chip icon="🔒" text="Privasi" delay={wf("guard", 2)} color={C.purple} size={32} />
      <Chip icon="📊" text="Menu bar" delay={wf("guard", 10)} color={C.teal} size={32} />
    </Row>
  </Wrap>
);

// ---------------------------------------------------------------------------
// 8. Speedtest live: jarum & angka bergerak

const Speed: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const t0 = 14;
  const dlEnd = t0 + Math.round((d - t0) * 0.55);
  // naik dengan riak, seperti pembacaan live
  const ramp = interpolate(frame, [t0, dlEnd], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const down = frame < t0 ? 0 : 190 * (1 - Math.pow(1 - ramp, 2.2)) + (ramp < 1 ? Math.sin(frame * 0.9) * 6 * ramp : 0);
  const upRamp = interpolate(frame, [dlEnd, d - 16], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const up = frame < dlEnd ? 0 : 58.5 * (1 - Math.pow(1 - upRamp, 2.2)) + (upRamp < 1 ? Math.sin(frame * 1.1) * 3 * upRamp : 0);
  const uploading = frame >= dlEnd;
  const val = uploading ? up : down;
  const frac = (v: number) => (v <= 0 ? 0 : Math.min(1, Math.log10(Math.max(v, 1)) / 3));
  const f = frac(val);
  const R = 330;
  const half = Math.PI * R;
  const tint = uploading ? C.purple : C.teal;
  const cardIn = useSpring(4, 16);
  return (
    <Wrap d={d}>
      <Head tag="Speedtest" title="Live, angkanya jalan terus" grad={["jalan"]} color={C.teal} size={92} />
      <div style={{ position: "absolute", left: 90, top: 640, width: 900, height: 700, borderRadius: 44, background: "rgba(16,20,28,0.85)", border: `2px solid ${tint}66`, boxShadow: `0 40px 120px -40px ${tint}`, opacity: cardIn, transform: `translateY(${(1 - cardIn) * 120}px)` }}>
        <svg width={900} height={500} viewBox="0 0 900 500" style={{ position: "absolute", left: 0, top: 30 }}>
          <path d={`M ${450 - R} 420 A ${R} ${R} 0 0 1 ${450 + R} 420`} fill="none" stroke="rgba(255,255,255,0.12)" strokeWidth={36} strokeLinecap="round" />
          <path
            d={`M ${450 - R} 420 A ${R} ${R} 0 0 1 ${450 + R} 420`}
            fill="none"
            stroke={tint}
            strokeWidth={36}
            strokeLinecap="round"
            strokeDasharray={`${half * f} ${half}`}
            style={{ filter: `drop-shadow(0 0 22px ${tint})` }}
          />
          {["1", "10", "100", "1G"].map((l, i) => {
            const a = Math.PI - (i / 3) * Math.PI;
            return (
              <text key={l} x={450 + Math.cos(a) * (R - 70)} y={420 - Math.sin(a) * (R - 70) + 10} fill="rgba(230,237,243,0.5)" fontSize={26} fontWeight={700} textAnchor="middle" fontFamily={MONO}>
                {l}
              </text>
            );
          })}
          <g transform={`rotate(${-90 + 180 * f} 450 420)`}>
            <rect x={441} y={420 - 234} width={18} height={234} rx={9} fill={tint} opacity={0.35} />
            <rect x={445} y={420 - 230} width={10} height={230} rx={5} fill="#fff" />
          </g>
          <circle cx={450} cy={420} r={22} fill="#fff" />
        </svg>
        <div style={{ position: "absolute", left: 0, right: 0, top: 488, textAlign: "center", color: C.ink }}>
          <div style={{ fontSize: 150, fontWeight: 800, letterSpacing: "-0.04em", fontVariantNumeric: "tabular-nums", color: tint, lineHeight: 1 }}>{val >= 100 ? Math.round(val) : idNum(val)}</div>
          <div style={{ fontSize: 36, fontWeight: 700, color: C.ink2 }}>Mbps · {uploading ? "Unggah ↑" : "Unduh ↓"}</div>
        </div>
      </div>
      <Row top={1370} gap={14}>
        <Chip icon="↓" text={`${Math.round(Math.min(down, 190))} Mbps`} delay={dlEnd - 4} color={C.teal} size={34} />
        {uploading && <Chip icon="↑" text={`${idNum(Math.max(0, up))} Mbps`} delay={d - 20} color={C.purple} size={34} />}
      </Row>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 9. Masuk Trash dulu, bisa dikembalikan

const Safe: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const inAt = 16;
  const backAt = wf("safe", 7); // "Salah"
  const drop = interpolate(frame, [inAt, inAt + 18], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: (x) => x * x });
  const back = spring({ frame: frame - backAt - 6, fps: FPS, config: { damping: 12 } });
  const fileY = 640 + drop * 520 - back * 520;
  const fileX = 540 - 95 + Math.sin(drop * Math.PI) * 60 - back * 20;
  const inTrash = drop >= 1 && back < 0.05;
  return (
    <Wrap d={d}>
      <Head tag="Aman" title="Masuk Trash dulu" grad={["Trash"]} color={C.green} />
      <div style={{ position: "absolute", left: 540 - 140, top: 1080, width: 280, height: 280, fontSize: 230, textAlign: "center", lineHeight: "280px", transform: `scale(${inTrash ? 1.04 : 1})` }}>🗑️</div>
      <div
        style={{
          position: "absolute",
          left: fileX,
          top: fileY,
          width: 190,
          height: 230,
          borderRadius: 24,
          background: "linear-gradient(160deg, #e9eef5, #b9c4d3)",
          boxShadow: "0 30px 60px -20px rgba(0,0,0,0.8)",
          display: "flex",
          alignItems: "center",
          justifyContent: "center",
          fontSize: 100,
          transform: `scale(${1 - drop * 0.5 + back * 0.5}) rotate(${drop * 14 - back * 14}deg)`,
          opacity: inTrash ? 0 : interpolate(frame, [OVERLAP, OVERLAP + 6], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }),
        }}
      >
        📄
      </div>
      {back > 0.1 && (
        <Row top={930}>
          <Chip icon="↩︎" text="Tinggal balikin" delay={backAt + 8} color={C.green} size={40} />
        </Row>
      )}
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// 10. Penutup: download

const Cta: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const s = useSpring(2, 12);
  const glow = 0.5 + 0.5 * Math.sin(frame / 10);
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", flexDirection: "column", gap: 34, paddingTop: 300 }}>
        <div style={{ transform: `scale(${s})` }}>
          <Logo size={240} />
        </div>
        <Kinetic text="Download gratis" size={120} gradientWords={["gratis"]} delay={6} stagger={4} />
        <div style={{ display: "flex", gap: 16, flexWrap: "wrap", justifyContent: "center", padding: "0 40px" }}>
          <Chip icon={<AppleIcon size={34} />} text="Apple Silicon & Intel" delay={wf("cta", 6)} color={C.ink} size={34} />
          <Chip icon="◆" text="Open source" delay={wf("cta", 2)} color={C.purple} size={34} />
        </div>
        <Pop delay={wf("cta", 10)}>
          <div
            style={{
              marginTop: 20,
              padding: "28px 44px",
              borderRadius: 30,
              background: GRAD,
              color: "#06110f",
              fontFamily: MONO,
              fontSize: 44,
              fontWeight: 800,
              letterSpacing: "-0.01em",
              boxShadow: `0 30px 90px -20px rgba(63,208,180,${0.4 + 0.4 * glow})`,
            }}
          >
            masadjie.github.io/djie-clean
          </div>
        </Pop>
      </AbsoluteFill>
    </Wrap>
  );
};

const COMPONENTS: Record<string, React.FC<P>> = {
  hook: Hook,
  logo: LogoScene,
  scan: Scan,
  map: MapScene,
  chat: Chat,
  files: Files,
  guard: Guard,
  speed: Speed,
  safe: Safe,
  cta: Cta,
};

const SFX: Record<string, (d: number) => Cue[]> = {
  hook: () => [...JUNK.map((_, i): Cue => [8 + i * 4, "pop", 0.35]), [38, "error", 0.35]],
  logo: (d) => [[0, "riser", 0.6], [4, "ding", 0.6], [d - 14, "whoosh", 0.4]],
  scan: (d) => [[wf("scan", 3) + 4, "click", 0.8], [wf("scan", 3) + 64, "ding", 0.5], [d - 14, "whoosh", 0.35]],
  map: (d) => [[wf("map", 4), "pop", 0.4], [d - 14, "whoosh", 0.35]],
  chat: (d) => [[wf("chat", 7), "click", 0.6], [wf("chat", 8) + 4, "whoosh", 0.45], [wf("chat", 8) + 22, "ding", 0.5], [d - 14, "whoosh", 0.3]],
  files: (d) => [[wf("files", 0), "pop", 0.35], [wf("files", 2), "pop", 0.35], [wf("files", 5), "pop", 0.35], [d - 14, "whoosh", 0.3]],
  guard: (d) => [[wf("guard", 0), "lock", 0.5], [wf("guard", 10), "pop", 0.35], [d - 14, "whoosh", 0.3]],
  speed: (d) => [[14, "riser", 0.4], [d - 20, "ding", 0.5]],
  safe: () => [[16, "whoosh", 0.4], [36, "pop", 0.4], [wf("safe", 7) + 6, "whoosh", 0.4], [wf("safe", 7) + 12, "ding", 0.5]],
  cta: () => [[2, "riser", 0.5], [wf("cta", 10), "ding", 0.6]],
};
