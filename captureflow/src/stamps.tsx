// Stamp glyphs and partial-magnifier rendering shared by the Windows and Mac editor.
// All glyphs are original artwork drawn on a 24 x 24 grid.

type Point = { x: number; y: number };

export const numberStampColors = [
  "#C62828",
  "#1D5FB4",
  "#C2410C",
  "#2E7D57",
  "#7B3FA8",
  "#0E7490",
  "#4B5563",
];

export type StampDefinition = { id: string; zh: string; en: string };

export const cursorStamps: StampDefinition[] = [
  { id: "cursor-arrow", zh: "箭頭游標", en: "Arrow cursor" },
  { id: "cursor-hand", zh: "手指游標", en: "Hand cursor" },
  { id: "cursor-text", zh: "文字游標", en: "Text cursor" },
];

export const generalStamps: StampDefinition[] = [
  { id: "arrow-left", zh: "向左箭頭", en: "Left arrow" },
  { id: "arrow-up-left", zh: "左上箭頭", en: "Up-left arrow" },
  { id: "arrow-up", zh: "向上箭頭", en: "Up arrow" },
  { id: "arrow-up-right", zh: "右上箭頭", en: "Up-right arrow" },
  { id: "arrow-right", zh: "向右箭頭", en: "Right arrow" },
  { id: "arrow-down-right", zh: "右下箭頭", en: "Down-right arrow" },
  { id: "arrow-down", zh: "向下箭頭", en: "Down arrow" },
  { id: "arrow-down-left", zh: "左下箭頭", en: "Down-left arrow" },
  { id: "chevron-left", zh: "左角括號", en: "Left chevron" },
  { id: "chevron-up", zh: "上角括號", en: "Up chevron" },
  { id: "chevron-right", zh: "右角括號", en: "Right chevron" },
  { id: "chevron-down", zh: "下角括號", en: "Down chevron" },
  { id: "return-left", zh: "左轉箭頭", en: "Return left" },
  { id: "return-right", zh: "右轉箭頭", en: "Return right" },
  { id: "circle-up", zh: "圓形向上", en: "Circled up" },
  { id: "circle-right", zh: "圓形向右", en: "Circled right" },
  { id: "circle-down", zh: "圓形向下", en: "Circled down" },
  { id: "circle-left", zh: "圓形向左", en: "Circled left" },
  { id: "bookmark", zh: "書籤", en: "Bookmark" },
  { id: "map-pin", zh: "地圖釘", en: "Map pin" },
  { id: "push-pin", zh: "圖釘", en: "Push pin" },
  { id: "flag", zh: "旗子", en: "Flag" },
  { id: "tag", zh: "標籤", en: "Tag" },
  { id: "question", zh: "問號", en: "Question" },
  { id: "exclamation", zh: "驚嘆號", en: "Exclamation" },
  { id: "info", zh: "資訊", en: "Information" },
  { id: "warning", zh: "警告", en: "Warning" },
  { id: "prohibited", zh: "禁止", en: "Prohibited" },
  { id: "circle-x", zh: "圓形叉", en: "Circled X" },
  { id: "heart", zh: "愛心", en: "Heart" },
  { id: "plus", zh: "加號", en: "Plus" },
  { id: "minus", zh: "減號", en: "Minus" },
  { id: "circle-plus", zh: "圓形加號", en: "Circled plus" },
  { id: "circle-minus", zh: "圓形減號", en: "Circled minus" },
  { id: "check", zh: "打勾", en: "Check" },
  { id: "cross", zh: "叉叉", en: "Cross" },
];

const glyphFont = "Arial, Helvetica, sans-serif";
const blockArrow = "M3 9.5h10V4.5l8 7.5-8 7.5v-5H3z";
const chevron = "M8.5 3.5l8.5 8.5-8.5 8.5-3-3 5.5-5.5-5.5-5.5z";
const arrowAngles: Record<string, number> = {
  "arrow-right": 0, "arrow-down-right": 45, "arrow-down": 90, "arrow-down-left": 135,
  "arrow-left": 180, "arrow-up-left": 225, "arrow-up": 270, "arrow-up-right": 315,
};
const chevronAngles: Record<string, number> = {
  "chevron-right": 0, "chevron-down": 90, "chevron-left": 180, "chevron-up": 270,
};
const circleAngles: Record<string, number> = {
  "circle-right": 0, "circle-down": 90, "circle-left": 180, "circle-up": 270,
};

function CircleLabel({ color, label, size = 14 }: { color: string; label: string; size?: number }) {
  return (
    <>
      <circle cx="12" cy="12" r="10.5" fill={color} />
      <text x="12" y="17" textAnchor="middle" fontSize={size} fontWeight="700" fill="#fff" fontFamily={glyphFont}>
        {label}
      </text>
    </>
  );
}

/** Draws one stamp on a 24 x 24 grid. Cursor stamps ignore the color. */
export function StampGlyph({ kind, color }: { kind: string; color: string }) {
  if (kind in arrowAngles)
    return <path d={blockArrow} fill={color} transform={`rotate(${arrowAngles[kind]} 12 12)`} />;
  if (kind in chevronAngles)
    return <path d={chevron} fill={color} transform={`rotate(${chevronAngles[kind]} 12 12)`} />;
  if (kind in circleAngles)
    return (
      <>
        <circle cx="12" cy="12" r="10.5" fill={color} />
        <path d="M5.5 10.6h7V7l5.5 5-5.5 5v-3.6h-7z" fill="#fff" transform={`rotate(${circleAngles[kind]} 12 12)`} />
      </>
    );
  const returnArrow = (
    <>
      <path d="M20 4v6.5a4.5 4.5 0 0 1-4.5 4.5H8" fill="none" stroke={color} strokeWidth="3.6" />
      <path d="M9.5 9.5L3 15l6.5 5.5z" fill={color} />
    </>
  );
  switch (kind) {
    case "return-left":
      return returnArrow;
    case "return-right":
      return <g transform="translate(24 0) scale(-1 1)">{returnArrow}</g>;
    case "bookmark":
      return <path d="M6 2.5h12v19l-6-5-6 5z" fill={color} />;
    case "map-pin":
      return (
        <path
          fillRule="evenodd"
          d="M12 1.5a7.5 7.5 0 0 0-7.5 7.5c0 5.5 7.5 13.5 7.5 13.5s7.5-8 7.5-13.5A7.5 7.5 0 0 0 12 1.5zm0 4.6a2.9 2.9 0 1 1 0 5.8 2.9 2.9 0 0 1 0-5.8z"
          fill={color}
        />
      );
    case "push-pin":
      return (
        <g transform="rotate(45 12 12)" fill={color}>
          <path d="M8.5 2h7v2h-1v6l3 3v2h-11v-2l3-3V4h-1z" />
          <path d="M11.2 15h1.6v7.5h-1.6z" />
        </g>
      );
    case "flag":
      return (
        <>
          <path d="M5 2h2.2v20H5z" fill="#6B7280" />
          <path d="M7.2 3l13 5-13 5z" fill={color} />
        </>
      );
    case "tag":
      return (
        <path
          fillRule="evenodd"
          d="M2.5 2.5h8.8l10.2 10.2-8.8 8.8L2.5 11.3zM7.3 5.2a2.1 2.1 0 1 0 0 4.2 2.1 2.1 0 0 0 0-4.2z"
          fill={color}
        />
      );
    case "question":
      return <CircleLabel color={color} label="?" />;
    case "exclamation":
      return <CircleLabel color={color} label="!" />;
    case "info":
      return <CircleLabel color={color} label="i" />;
    case "warning":
      return (
        <>
          <path d="M12 2.2L22.6 21H1.4z" fill={color} />
          <text x="12" y="19" textAnchor="middle" fontSize="12" fontWeight="700" fill="#fff" fontFamily={glyphFont}>!</text>
        </>
      );
    case "prohibited":
      return (
        <>
          <circle cx="12" cy="12" r="9" fill="none" stroke={color} strokeWidth="3.2" />
          <path d="M5.6 5.6l12.8 12.8" stroke={color} strokeWidth="3.2" />
        </>
      );
    case "circle-x":
      return (
        <>
          <circle cx="12" cy="12" r="10.5" fill={color} />
          <path d="M8 8l8 8M16 8l-8 8" stroke="#fff" strokeWidth="3" strokeLinecap="round" />
        </>
      );
    case "heart":
      return <path d="M12 21.5S3 15.8 3 9.6A4.9 4.9 0 0 1 12 6.8a4.9 4.9 0 0 1 9 2.8c0 6.2-9 11.9-9 11.9z" fill={color} />;
    case "plus":
      return <path d="M9.5 3h5v6.5H21v5h-6.5V21h-5v-6.5H3v-5h6.5z" fill={color} />;
    case "minus":
      return <path d="M3 9.5h18v5H3z" fill={color} />;
    case "circle-plus":
      return (
        <>
          <circle cx="12" cy="12" r="10.5" fill={color} />
          <path d="M12 6.5v11M6.5 12h11" stroke="#fff" strokeWidth="3" />
        </>
      );
    case "circle-minus":
      return (
        <>
          <circle cx="12" cy="12" r="10.5" fill={color} />
          <path d="M6.5 12h11" stroke="#fff" strokeWidth="3" />
        </>
      );
    case "check":
      return <path d="M3.5 12.5l5.5 5.5L20.5 6.5" fill="none" stroke={color} strokeWidth="4" />;
    case "cross":
      return <path d="M5 5l14 14M19 5L5 19" stroke={color} strokeWidth="4" />;
    case "cursor-arrow":
      return (
        <path
          d="M5 2.5v16.5l4.2-4 2.8 6.3 2.6-1.2-2.8-6.1h5.8z"
          fill="#fff"
          stroke="#111"
          strokeWidth="1.3"
          strokeLinejoin="round"
        />
      );
    case "cursor-hand":
      return (
        <path
          d="M9 3.2a1.4 1.4 0 0 1 2.8 0v7h.4V8.6a1.4 1.4 0 0 1 2.8 0v1.8h.3V9.4a1.4 1.4 0 0 1 2.8 0v1.4h.2a1.4 1.4 0 0 1 2.7.5v4.4c0 3.5-2.4 6.3-6 6.3h-1.5c-2 0-3.2-.8-4.4-2.3L4.4 14.4a1.5 1.5 0 0 1 2.2-2l2.4 2.2z"
          fill="#fff"
          stroke="#111"
          strokeWidth="1.2"
          strokeLinejoin="round"
        />
      );
    case "cursor-text":
      return (
        <path
          d="M8 3h3l1 1 1-1h3v1.6h-2.6l-.6.6v13.6l.6.6H16V21h-3l-1-1-1 1H8v-1.6h2.6l.6-.6V5.2l-.6-.6H8z"
          fill="#fff"
          stroke="#111"
          strokeWidth="1.1"
          strokeLinejoin="round"
        />
      );
  }
  return <rect x="3" y="3" width="18" height="18" fill={color} />;
}

/** Number stamp preview used in the stamp panel (the placed stamp is a number object). */
export function NumberStampPreview({ color }: { color: string }) {
  return (
    <>
      <circle cx="12" cy="12.6" r="10.6" fill="#000" opacity="0.18" />
      <circle cx="12" cy="12" r="10.6" fill="#fff" />
      <circle cx="12" cy="12" r="9" fill={color} />
      <text x="12" y="16.6" textAnchor="middle" fontSize="13" fontWeight="700" fill="#fff" fontFamily={glyphFont}>1</text>
    </>
  );
}

// ---------------------------------------------------------------- magnifier

export type MagnifierStyle = "cone" | "arrow" | "inplace" | "rectcone" | "bubble";
export const magnifierStyles: { id: MagnifierStyle; zh: string; en: string }[] = [
  { id: "cone", zh: "圓形＋連接線", en: "Circle with guide lines" },
  { id: "arrow", zh: "圓形＋箭頭", en: "Circle with arrow" },
  { id: "inplace", zh: "原地放大", en: "In-place lens" },
  { id: "rectcone", zh: "圓角方框＋連接線", en: "Rounded box with guide lines" },
  { id: "bubble", zh: "圓形對話框", en: "Circle callout" },
];
export const magnifierScales = [1.5, 2, 3, 4];

export type MagnifierFields = {
  style: MagnifierStyle;
  /** Center and size of the magnified area, in image pixels. */
  sx: number;
  sy: number;
  sw: number;
  sh: number;
  /** Center of the lens, in image pixels. */
  lx: number;
  ly: number;
  scale: number;
  badge: boolean;
  shadow: boolean;
};

export const isRoundMagnifier = (style: MagnifierStyle) => style !== "rectcone";

/** Size of the magnified area as drawn: round styles use a circle. */
export function magnifierSource(o: MagnifierFields) {
  if (isRoundMagnifier(o.style)) {
    const d = Math.max(o.sw, o.sh);
    return { w: d, h: d };
  }
  return { w: o.sw, h: o.sh };
}

export function magnifierLensSize(o: MagnifierFields) {
  const { w, h } = magnifierSource(o);
  return { w: w * o.scale, h: h * o.scale };
}

/** Chooses a lens position next to the magnified area that stays inside the image. */
export function placeLens(o: Omit<MagnifierFields, "lx" | "ly">, width: number, height: number): Point {
  if (o.style === "inplace") return { x: o.sx, y: o.sy };
  const full = { ...o, lx: 0, ly: 0 };
  const src = magnifierSource(full);
  const lens = magnifierLensSize(full);
  const gap = Math.max(24, Math.min(src.w, src.h) * 0.4);
  const dx = src.w / 2 + lens.w / 2 + gap;
  const dy = src.h / 2 + lens.h / 2 + gap * 0.5;
  const candidates = [
    { x: o.sx + dx, y: o.sy - dy },
    { x: o.sx - dx, y: o.sy - dy },
    { x: o.sx + dx, y: o.sy + dy },
    { x: o.sx - dx, y: o.sy + dy },
    { x: o.sx + dx, y: o.sy },
    { x: o.sx - dx, y: o.sy },
  ];
  const fits = (p: Point) =>
    p.x - lens.w / 2 >= 0 && p.x + lens.w / 2 <= width && p.y - lens.h / 2 >= 0 && p.y + lens.h / 2 <= height;
  const found = candidates.find(fits);
  if (found) return found;
  const first = candidates[0];
  return {
    x: Math.max(lens.w / 2, Math.min(width - lens.w / 2, first.x)),
    y: Math.max(lens.h / 2, Math.min(height - lens.h / 2, first.y)),
  };
}

export function magnifierBounds(o: MagnifierFields) {
  const src = magnifierSource(o);
  const lens = magnifierLensSize(o);
  const left = Math.min(o.sx - src.w / 2, o.lx - lens.w / 2);
  const top = Math.min(o.sy - src.h / 2, o.ly - lens.h / 2);
  const right = Math.max(o.sx + src.w / 2, o.lx + lens.w / 2);
  const bottom = Math.max(o.sy + src.h / 2, o.ly + lens.h / 2);
  return { x: left, y: top, width: right - left, height: bottom - top };
}

function roundedRectPath(cx: number, cy: number, w: number, h: number, r: number) {
  const x0 = cx - w / 2, y0 = cy - h / 2, x1 = cx + w / 2, y1 = cy + h / 2;
  r = Math.max(0, Math.min(r, w / 2, h / 2));
  return `M${x0 + r} ${y0}H${x1 - r}A${r} ${r} 0 0 1 ${x1} ${y0 + r}V${y1 - r}A${r} ${r} 0 0 1 ${x1 - r} ${y1}H${x0 + r}A${r} ${r} 0 0 1 ${x0} ${y1 - r}V${y0 + r}A${r} ${r} 0 0 1 ${x0 + r} ${y0}Z`;
}

function circlePath(cx: number, cy: number, r: number) {
  return `M${cx - r} ${cy}A${r} ${r} 0 1 0 ${cx + r} ${cy}A${r} ${r} 0 1 0 ${cx - r} ${cy}Z`;
}

function tangents(c1: Point, r1: number, c2: Point, r2: number): [Point, Point][] {
  const dx = c2.x - c1.x, dy = c2.y - c1.y;
  const d = Math.hypot(dx, dy);
  if (d <= Math.abs(r1 - r2) + 0.5) return [];
  const a = Math.atan2(dy, dx), b = Math.acos((r1 - r2) / d);
  return [1, -1].map((sign) => {
    const t = a + sign * b;
    return [
      { x: c1.x + r1 * Math.cos(t), y: c1.y + r1 * Math.sin(t) },
      { x: c2.x + r2 * Math.cos(t), y: c2.y + r2 * Math.sin(t) },
    ] as [Point, Point];
  });
}

function curvedTail(c: Point, tip: Point, half: number) {
  const dx = tip.x - c.x, dy = tip.y - c.y;
  const length = Math.max(1, Math.hypot(dx, dy));
  const px = -dy / length, py = dx / length;
  const b1 = { x: c.x + px * half, y: c.y + py * half };
  const b2 = { x: c.x - px * half, y: c.y - py * half };
  const k = length * 0.22;
  const m1 = { x: (b1.x + tip.x) / 2 + px * k * 0.35, y: (b1.y + tip.y) / 2 + py * k * 0.35 };
  const m2 = { x: (b2.x + tip.x) / 2 + px * k * 0.55, y: (b2.y + tip.y) / 2 + py * k * 0.55 };
  return `M${b1.x} ${b1.y}Q${m1.x} ${m1.y} ${tip.x} ${tip.y}Q${m2.x} ${m2.y} ${b2.x} ${b2.y}Z`;
}

function readableOn(background: string) {
  const hex = background.match(/^#([\da-f]{6})$/i)?.[1];
  if (!hex) return "#ffffff";
  const lum = [0, 2, 4].reduce((sum, i, index) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    const linear = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    return sum + [0.2126, 0.7152, 0.0722][index] * linear;
  }, 0);
  return lum >= 0.179 ? "#000000" : "#ffffff";
}

function Badge({ x, y, label, background, unit }: { x: number; y: number; label: string; background: string; unit: number }) {
  const h = 22 * unit, w = (10 + 7.5 * label.length) * unit;
  return (
    <g className="magnifier-badge">
      <rect x={x - w / 2} y={y - h / 2} width={w} height={h} rx={h / 2} fill={background} />
      <text
        x={x}
        y={y + 4.6 * unit}
        textAnchor="middle"
        fontSize={13 * unit}
        fontWeight="700"
        fill={readableOn(background)}
        fontFamily={glyphFont}
      >
        {label}
      </text>
    </g>
  );
}

export function formatScale(scale: number) {
  return `${Number.isInteger(scale) ? scale : scale.toFixed(1)}×`;
}

/**
 * Renders the magnifier. `imageUrl` is the base image (with mosaics) as a data URL so the
 * same SVG can be serialized into the exported picture.
 */
export function MagnifierGraphic({
  object: o,
  color,
  strokeWidth,
  imageUrl,
  imageWidth,
  imageHeight,
}: {
  object: MagnifierFields & { id: string };
  color: string;
  strokeWidth: number;
  imageUrl: string | null;
  imageWidth: number;
  imageHeight: number;
}) {
  const safeId = o.id.replace(/[^\w-]/g, "");
  const clipId = `magnifier-clip-${safeId}`;
  const shadowId = `magnifier-shadow-${safeId}`;
  const round = isRoundMagnifier(o.style);
  const src = magnifierSource(o);
  const lens = magnifierLensSize(o);
  const lx = o.style === "inplace" ? o.sx : o.lx;
  const ly = o.style === "inplace" ? o.sy : o.ly;
  const unit = Math.max(1, Math.min(lens.w, lens.h) / 140);
  const border = Math.max(1, strokeWidth);
  const lensPath = round
    ? circlePath(lx, ly, lens.w / 2)
    : roundedRectPath(lx, ly, lens.w, lens.h, Math.min(14 * unit, lens.h / 4));
  const shadow = o.shadow ? `url(#${shadowId})` : undefined;
  const lensFill = <path d={lensPath} fill="#fff" filter={shadow} />;
  const content = (
    <g clipPath={`url(#${clipId})`}>
      <path d={lensPath} fill="#fff" />
      {imageUrl && (
        <image
          href={imageUrl}
          x={0}
          y={0}
          width={imageWidth}
          height={imageHeight}
          preserveAspectRatio="none"
          transform={`translate(${lx} ${ly}) scale(${o.scale}) translate(${-o.sx} ${-o.sy})`}
        />
      )}
    </g>
  );
  const defs = (
    <defs>
      <clipPath id={clipId}>
        <path d={lensPath} />
      </clipPath>
      <filter id={shadowId} x="-40%" y="-40%" width="180%" height="180%">
        <feDropShadow dx="0" dy={5 * unit} stdDeviation={6 * unit} floodColor="#0F172A" floodOpacity="0.3" />
      </filter>
    </defs>
  );
  const badgeLabel = formatScale(o.scale);
  const srcCenter = { x: o.sx, y: o.sy };
  const lensCenter = { x: lx, y: ly };
  const srcR = src.w / 2, lensR = lens.w / 2;

  if (o.style === "inplace")
    return (
      <>
        {defs}
        {lensFill}
        {content}
        <path d={lensPath} fill="none" stroke={color} strokeWidth={border + 1} />
        {o.badge && <Badge x={lx} y={ly + lensR - 4 * unit} label={badgeLabel} background="#111827" unit={unit} />}
      </>
    );

  if (o.style === "bubble") {
    const dx = lx - o.sx, dy = ly - o.sy;
    const length = Math.max(1, Math.hypot(dx, dy));
    const tip = { x: o.sx + (dx / length) * Math.min(srcR, length), y: o.sy + (dy / length) * Math.min(srcR, length) };
    const tail = curvedTail(lensCenter, tip, Math.max(10, lensR * 0.24));
    const band = 3.5 * unit;
    const both = (props: React.SVGProps<SVGPathElement>) => (
      <>
        <path d={tail} {...props} />
        <path d={lensPath} {...props} />
      </>
    );
    return (
      <>
        {defs}
        <circle cx={o.sx} cy={o.sy} r={Math.max(3, border)} fill={color} />
        <g filter={shadow}>{both({ fill: "#fff" })}</g>
        {both({ fill: "none", stroke: color, strokeWidth: (band + border) * 2, strokeLinejoin: "round" })}
        {both({ fill: "none", stroke: "#fff", strokeWidth: band * 2, strokeLinejoin: "round" })}
        {both({ fill: "#fff" })}
        {content}
        {o.badge && <Badge x={lx + lensR * 0.62} y={ly - lensR * 0.86} label={badgeLabel} background={color} unit={unit} />}
      </>
    );
  }

  if (o.style === "arrow") {
    const dx = lx - o.sx, dy = ly - o.sy;
    const length = Math.max(1, Math.hypot(dx, dy));
    const ux = dx / length, uy = dy / length;
    const start = { x: o.sx + ux * (srcR + 5 * unit), y: o.sy + uy * (srcR + 5 * unit) };
    const end = { x: lx - ux * (lensR + 10 * unit), y: ly - uy * (lensR + 10 * unit) };
    const head = Math.max(10, border * 3.2);
    const showArrow = (end.x - start.x) * ux + (end.y - start.y) * uy > head;
    const base = { x: end.x - ux * head, y: end.y - uy * head };
    return (
      <>
        {defs}
        <circle cx={o.sx} cy={o.sy} r={srcR} fill="none" stroke={color} strokeWidth={border} />
        {showArrow && (
          <>
            <line x1={start.x} y1={start.y} x2={base.x} y2={base.y} stroke={color} strokeWidth={border} strokeLinecap="round" />
            <polygon
              points={`${end.x},${end.y} ${base.x - uy * head * 0.6},${base.y + ux * head * 0.6} ${base.x + uy * head * 0.6},${base.y - ux * head * 0.6}`}
              fill={color}
            />
          </>
        )}
        {lensFill}
        {content}
        <path d={lensPath} fill="none" stroke="#D1D5DB" strokeWidth={border + 4} />
        <path d={lensPath} fill="none" stroke="#6B7280" strokeWidth="1" />
        {o.badge && <Badge x={lx + lensR * 0.62} y={ly - lensR * 0.86} label={badgeLabel} background={color} unit={unit} />}
      </>
    );
  }

  // Guide-line styles: "cone" (circle) and "rectcone" (rounded box).
  let guides = "";
  let marker: React.ReactNode;
  if (round) {
    guides = tangents(srcCenter, srcR, lensCenter, lensR)
      .map(([a, b]) => `M${a.x} ${a.y}L${b.x} ${b.y}`)
      .join("");
    marker = <circle cx={o.sx} cy={o.sy} r={srcR} fill="none" stroke={color} strokeWidth={Math.max(1.5, border * 0.65)} />;
  } else {
    const corners = (cx: number, cy: number, w: number, h: number) => [
      { x: cx - w / 2, y: cy - h / 2 },
      { x: cx + w / 2, y: cy - h / 2 },
      { x: cx + w / 2, y: cy + h / 2 },
      { x: cx - w / 2, y: cy + h / 2 },
    ];
    const a = corners(o.sx, o.sy, src.w, src.h), b = corners(lx, ly, lens.w, lens.h);
    const dx = lx - o.sx, dy = ly - o.sy;
    const length = Math.max(1, Math.hypot(dx, dy));
    const offsets = a.map((p) => ((p.y - o.sy) * dx - (p.x - o.sx) * dy) / length);
    const hi = offsets.indexOf(Math.max(...offsets)), lo = offsets.indexOf(Math.min(...offsets));
    guides = [hi, lo].map((i) => `M${a[i].x} ${a[i].y}L${b[i].x} ${b[i].y}`).join("");
    marker = (
      <rect
        x={o.sx - src.w / 2}
        y={o.sy - src.h / 2}
        width={src.w}
        height={src.h}
        rx={Math.min(5 * unit, src.h / 4)}
        fill="none"
        stroke={color}
        strokeWidth={Math.max(1.5, border * 0.65)}
      />
    );
  }
  return (
    <>
      {defs}
      <path d={guides} fill="none" stroke={color} strokeOpacity="0.75" strokeWidth={Math.max(1.2, border * 0.4)} />
      {marker}
      {lensFill}
      {content}
      <path d={lensPath} fill="none" stroke={color} strokeWidth={border} />
      {o.badge &&
        (round ? (
          <Badge x={lx + lensR * 0.62} y={ly - lensR * 0.86} label={badgeLabel} background={color} unit={unit} />
        ) : (
          <Badge x={lx + lens.w / 2 - 22 * unit} y={ly - lens.h / 2} label={badgeLabel} background={color} unit={unit} />
        ))}
    </>
  );
}

/** Small style icons for the magnifier property bar. */
export function MagnifierStyleIcon({ style }: { style: MagnifierStyle }) {
  const p = { fill: "none", stroke: "currentColor", strokeWidth: 1.5, strokeLinecap: "round" as const, strokeLinejoin: "round" as const };
  return (
    <svg viewBox="0 0 28 26" aria-hidden="true">
      {style === "cone" && (
        <>
          <circle cx="6" cy="19" r="3" {...p} />
          <circle cx="18" cy="9" r="7" {...p} />
          <path d="M4 17L12 4.5M8.5 21L23 12" {...p} />
        </>
      )}
      {style === "arrow" && (
        <>
          <circle cx="5.5" cy="19.5" r="3" {...p} />
          <path d="M8 17l4.5-4.5M10 12.5h3v3" {...p} />
          <circle cx="19" cy="8" r="6.5" {...p} />
        </>
      )}
      {style === "inplace" && (
        <>
          <circle cx="14" cy="13" r="10" {...p} />
          <path d="M10 13h8M14 9v8" {...p} />
        </>
      )}
      {style === "rectcone" && (
        <>
          <rect x="2.5" y="16.5" width="6" height="5" rx="1" {...p} />
          <rect x="12" y="2.5" width="13.5" height="11" rx="2.5" {...p} />
          <path d="M2.5 16.5L12 2.5M8.5 21.5L25.5 13.5" {...p} />
        </>
      )}
      {style === "bubble" && (
        <>
          <path d="M8 21.5l1.5-7" {...p} />
          <circle cx="15" cy="10" r="8.5" {...p} />
        </>
      )}
    </svg>
  );
}
