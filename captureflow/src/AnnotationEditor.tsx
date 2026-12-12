import { Image } from "@tauri-apps/api/image";
import { invoke } from "@tauri-apps/api/core";
import { downloadDir, join } from "@tauri-apps/api/path";
import { save } from "@tauri-apps/plugin-dialog";
import { useEffect, useLayoutEffect, useImperativeHandle, useMemo, useRef, useState, type Ref } from "react";
import { AutoSaveQueue, ownsEditingKeys, type ImageDocument, type SaveState } from "./editorSession";
import {
  cursorStamps,
  formatScale,
  generalStamps,
  magnifierBounds,
  MagnifierGraphic,
  magnifierLensSize,
  magnifierScales,
  MagnifierStyleIcon,
  magnifierStyles,
  NumberStampPreview,
  numberStampColors,
  placeLens,
  StampGlyph,
  type MagnifierFields,
  type MagnifierStyle,
} from "./stamps";

type Point = { x: number; y: number };
type Tool =
  | "rectangle"
  | "ellipse"
  | "line"
  | "pen"
  | "arrow"
  | "text"
  | "number"
  | "rounded-number"
  | "mosaic"
  | "eraser"
  | "crop"
  | "stamp"
  | "magnifier";
type LineStyle = "solid" | "dashed" | "dotted" | "dashDot";
type CropHandle = "nw" | "n" | "ne" | "e" | "se" | "s" | "sw" | "w";
type Base = {
  id: string;
  color: string;
  strokeWidth: number;
  lineStyle?: LineStyle;
};
type BoxObject = Base & {
  type: "rectangle" | "ellipse" | "mosaic";
  x: number;
  y: number;
  width: number;
  height: number;
  blockSize?: number;
};
type ArrowObject = Base & {
  type: "arrow";
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  cx: number;
  cy: number;
};
type LineObject = Base & {
  type: "line";
  x1: number;
  y1: number;
  x2: number;
  y2: number;
};
type PenObject = Base & { type: "pen"; points: Point[] };
type TextObject = Base & {
  type: "text";
  x: number;
  y: number;
  text: string;
  fontSize: number;
  fontFamily: string;
  bold: boolean;
  italic: boolean;
  outlineColor: string;
  outlineWidth: number;
};
type NumberObject = Base & {
  type: "number";
  shape?: "circle" | "roundedRectangle" | "stamp";
  labelColor?: string | null;
  x: number;
  y: number;
  number: number;
  size: number;
};
type StampObject = Base & {
  type: "stamp";
  kind: string;
  x: number;
  y: number;
  size: number;
};
type MagnifierObject = Base & MagnifierFields & { type: "magnifier" };
type StampChoice = { kind: "number"; color: string } | { kind: string };
type Annotation =
  | StampObject
  | MagnifierObject
  | BoxObject
  | ArrowObject
  | LineObject
  | PenObject
  | TextObject
  | NumberObject;
export type AnnotationObject = Annotation;
export type EditableStickerDocument = {
  sourceImage: string;
  canvasWidth: number;
  canvasHeight: number;
  objects: AnnotationObject[];
};
type DocumentSnapshot = ImageDocument<Annotation>;
export type EditorHandle = { flush: () => Promise<void> };
type Props = {
  ref?: Ref<EditorHandle>;
  historyProjectPath?: string;
  imagePath: string;
  width: number;
  height: number;
  initialObjects?: Annotation[];
  onCopy: (imagePath?: string) => Promise<void>;
  onSave: (imagePath?: string) => Promise<void>;
  onSticker: (imagePath: string, document: EditableStickerDocument) => Promise<void>;
  editingSticker?: boolean;
  onDocumentChange: (document: DocumentSnapshot) => void;
  onClose: () => void;
  onStatus: (message: string, isError?: boolean) => void;
  language?: "zh-TW" | "en";
};

const colors = [
  "#ff3b30",
  "#111111",
  "#ffffff",
  "#ffb000",
  "#ffe033",
  "#28c76f",
  "#1687ff",
  "#8a5cf6",
  "#9b9b9b",
  "#9bdcff",
];
const isMac = navigator.platform.toLowerCase().includes("mac");
const fonts = [
  ...(isMac ? ["PingFang TC", "Heiti TC", "Helvetica Neue", "Menlo", "Songti TC"] : []),
  "Microsoft JhengHei UI",
  "Microsoft JhengHei",
  "Segoe UI",
  "Arial",
  "Calibri",
  "Times New Roman",
  "Consolas",
  "標楷體",
  "新細明體",
];
const labelsZh: Record<Tool, string> = {
  rectangle: "矩形",
  ellipse: "圓形",
  line: "線條",
  pen: "畫筆",
  arrow: "箭頭",
  text: "文字",
  number: "序號",
  "rounded-number": "圓角矩形編號",
  mosaic: "馬賽克",
  eraser: "橡皮擦",
  crop: "裁切",
  stamp: "圖章",
  magnifier: "局部放大鏡",
};
const labelsEn: Record<Tool, string> = {
  rectangle: "Rectangle",
  ellipse: "Ellipse",
  line: "Line",
  pen: "Pen",
  arrow: "Arrow",
  text: "Text",
  number: "Number",
  "rounded-number": "Rounded rectangle number",
  mosaic: "Mosaic",
  eraser: "Eraser",
  crop: "Crop",
  stamp: "Stamp",
  magnifier: "Magnifier",
};

function Icon({ type }: { type: Tool }) {
  const p = {
    fill: "none",
    stroke: "currentColor",
    strokeWidth: 1.8,
    strokeLinecap: "round" as const,
    strokeLinejoin: "round" as const,
  };
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      {type === "rectangle" && (
        <rect x="4" y="5" width="16" height="14" rx="1" {...p} />
      )}
      {type === "ellipse" && <ellipse cx="12" cy="12" rx="8" ry="7" {...p} />}
      {type === "line" && <path d="M4 18L20 6" {...p} />}
      {type === "pen" && (
        <>
          <path d="M4 20l4-1 11-11-3-3L5 16z" {...p} />
          <path d="M14.5 6.5l3 3" {...p} />
        </>
      )}
      {type === "arrow" && (
        <>
          <path d="M5 19L19 5" {...p} />
          <path d="M10 5h9v9" {...p} />
        </>
      )}{" "}
      {type === "text" && (
        <>
          <path d="M5 5h14M12 5v14" {...p} />
        </>
      )}
      {(type === "number" || type === "rounded-number") && (
        <>
          {type === "number" ? (
            <circle cx="12" cy="12" r="8" {...p} />
          ) : (
            <rect x="3" y="5" width="18" height="14" rx="3" {...p} />
          )}
          <path d="M10 9l2-1v8" {...p} />
        </>
      )}
      {type === "mosaic" && (
        <>
          <path d="M4 4h7v7H4zM13 13h7v7h-7z" fill="currentColor" />
          <path
            d="M13 4h7v7h-7zM4 13h7v7H4z"
            fill="currentColor"
            opacity=".42"
          />
        </>
      )}
      {type === "eraser" && (
        <>
          <path d="M5 16l8-10 6 5-7 9H8z" {...p} />
          <path d="M10 20h9" {...p} />
        </>
      )}
      {type === "crop" && (
        <path d="M7 3v14a2 2 0 0 0 2 2h12M3 7h12a2 2 0 0 1 2 2v12" {...p} />
      )}
      {type === "stamp" && (
        <>
          <path d="M9.5 3.5h5v4.5l2.5 3H7l2.5-3z" {...p} />
          <path d="M5 11h14v5H5zM5 20h14" {...p} />
        </>
      )}
      {type === "magnifier" && (
        <>
          <circle cx="10.5" cy="10.5" r="6.5" {...p} />
          <path d="M15.5 15.5L21 21M8 10.5h5M10.5 8v5" {...p} />
        </>
      )}
    </svg>
  );
}

function ActionIcon({
  type,
}: {
  type: "open" | "project" | "copy" | "download" | "pin" | "close" | "delete";
}) {
  const p = {
    fill: "none",
    stroke: "currentColor",
    strokeWidth: 1.8,
    strokeLinecap: "round" as const,
    strokeLinejoin: "round" as const,
  };
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      {type === "open" && <path d="M3 7h7l2 2h9l-2 10H5z" {...p} />}{" "}
      {type === "project" && (
        <>
          <path d="M5 4h12l2 2v14H5z" {...p} />
          <path d="M8 4v6h8V4M8 20v-6h8v6" {...p} />
        </>
      )}{" "}
      {type === "copy" && (
        <>
          <rect x="8" y="8" width="11" height="11" rx="1" {...p} />
          <path d="M16 8V5H5v11h3" {...p} />
        </>
      )}{" "}
      {type === "download" && (
        <>
          <path d="M12 3v12M7 10l5 5 5-5M4 20h16" {...p} />
        </>
      )}{" "}
      {type === "pin" && (
        <>
          <path d="M9 4h6l-1 5 3 3v2H7v-2l3-3zM12 14v7" {...p} />
        </>
      )}{" "}
      {type === "close" && <path d="M5 5l14 14M19 5L5 19" {...p} />}
      {type === "delete" && (
        <>
          <path d="M4 7h16M9 7V4h6v3M18 7l-1 13H7L6 7" {...p} />
          <path d="M10 11v5M14 11v5" {...p} />
        </>
      )}
    </svg>
  );
}

function TextStyleIcon({ italic = false }: { italic?: boolean }) {
  const p = {
    fill: "none",
    stroke: "currentColor",
    strokeWidth: 2.2,
    strokeLinecap: "round" as const,
    strokeLinejoin: "round" as const,
  };
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      {italic ? (
        <>
          <path d="M10 4h8M6 20h8M15 4L9 20" {...p} />
        </>
      ) : (
        <path d="M7 4h6.5a4 4 0 010 8H7m0 0h7a4 4 0 010 8H7V4" {...p} />
      )}
    </svg>
  );
}

function arrowPolygon(o: ArrowObject) {
  const tangent = Math.max(1, Math.hypot(o.x2 - o.cx, o.y2 - o.cy));
  const ux = (o.x2 - o.cx) / tangent,
    uy = (o.y2 - o.cy) / tangent,
    px = -uy,
    py = ux;
  const length = Math.hypot(o.x2 - o.x1, o.y2 - o.y1),
    head = Math.min(length * 0.42, Math.max(14, o.strokeWidth * 6));
  const nx = o.x2 - ux * head,
    ny = o.y2 - uy * head;
  const left: Point[] = [],
    right: Point[] = [];
  for (let i = 0; i <= 20; i++) {
    const t = i / 20,
      q = 1 - t,
      x = q * q * o.x1 + 2 * q * t * o.cx + t * t * nx,
      y = q * q * o.y1 + 2 * q * t * o.cy + t * t * ny,
      tx = 2 * q * (o.cx - o.x1) + 2 * t * (nx - o.cx),
      ty = 2 * q * (o.cy - o.y1) + 2 * t * (ny - o.cy),
      l = Math.max(1, Math.hypot(tx, ty)),
      half = Math.max(0.8, o.strokeWidth * (0.22 + 0.78 * t));
    left.push({ x: x - (ty / l) * half, y: y + (tx / l) * half });
    right.push({ x: x + (ty / l) * half, y: y - (tx / l) * half });
  }
  return [
    ...left,
    { x: nx + px * o.strokeWidth * 3.2, y: ny + py * o.strokeWidth * 3.2 },
    { x: o.x2, y: o.y2 },
    { x: nx - px * o.strokeWidth * 3.2, y: ny - py * o.strokeWidth * 3.2 },
    ...right.reverse(),
  ]
    .map((p) => `${p.x},${p.y}`)
    .join(" ");
}
function penPath(points: Point[]) {
  if (!points.length) return "";
  let path = `M ${points[0].x} ${points[0].y}`;
  for (let index = 1; index < points.length - 1; index++) {
    const point = points[index], next = points[index + 1];
    path += ` Q ${point.x} ${point.y} ${(point.x + next.x) / 2} ${(point.y + next.y) / 2}`;
  }
  const end = points[points.length - 1];
  return points.length > 1 ? `${path} L ${end.x} ${end.y}` : path;
}

function dashArray(style?: LineStyle, width = 1) {
  if (style === "dashed") return `${width * 4} ${width * 2.5}`;
  if (style === "dotted") return `${width * 0.8} ${width * 2}`;
  if (style === "dashDot")
    return `${width * 4} ${width * 2} ${width * 0.8} ${width * 2}`;
  return undefined;
}
function arrowHeadPolygon(o: ArrowObject) {
  const tangent = Math.max(1, Math.hypot(o.x2 - o.cx, o.y2 - o.cy));
  const ux = (o.x2 - o.cx) / tangent,
    uy = (o.y2 - o.cy) / tangent,
    px = -uy,
    py = ux,
    length = Math.hypot(o.x2 - o.x1, o.y2 - o.y1),
    head = Math.min(length * 0.42, Math.max(14, o.strokeWidth * 6)),
    nx = o.x2 - ux * head,
    ny = o.y2 - uy * head,
    spread = o.strokeWidth * 3.2;
  return `${o.x2},${o.y2} ${nx + px * spread},${ny + py * spread} ${nx - px * spread},${ny - py * spread}`;
}
function bounds(o: Annotation) {
  if (o.type === "rectangle" || o.type === "ellipse" || o.type === "mosaic")
    return { x: o.x, y: o.y, width: o.width, height: o.height };
  if (o.type === "line")
    return {
      x: Math.min(o.x1, o.x2),
      y: Math.min(o.y1, o.y2),
      width: Math.abs(o.x2 - o.x1),
      height: Math.abs(o.y2 - o.y1),
    };
  if (o.type === "arrow")
    return {
      x: Math.min(o.x1, o.x2, o.cx),
      y: Math.min(o.y1, o.y2, o.cy),
      width: Math.max(o.x1, o.x2, o.cx) - Math.min(o.x1, o.x2, o.cx),
      height: Math.max(o.y1, o.y2, o.cy) - Math.min(o.y1, o.y2, o.cy),
    };
  if (o.type === "pen") {
    const xs = o.points.map((p) => p.x),
      ys = o.points.map((p) => p.y);
    return {
      x: Math.min(...xs),
      y: Math.min(...ys),
      width: Math.max(...xs) - Math.min(...xs),
      height: Math.max(...ys) - Math.min(...ys),
    };
  }
  if (o.type === "text")
    return {
      x: o.x,
      y: o.y - o.fontSize,
      width: Math.max(o.fontSize, o.text.length * o.fontSize * 0.9),
      height: o.fontSize * 1.35,
    };
  if (o.type === "number") {
    const width = o.size * (o.shape === "roundedRectangle" ? 1.35 : 1);
    return { x: o.x - width / 2, y: o.y - o.size / 2, width, height: o.size };
  }
  if (o.type === "stamp")
    return { x: o.x - o.size / 2, y: o.y - o.size / 2, width: o.size, height: o.size };
  if (o.type === "magnifier") return magnifierBounds(o);
  return { x: 0, y: 0, width: 0, height: 0 };
}

const numberFont = "Segoe UI, sans-serif";
let numberContext: CanvasRenderingContext2D | null = null;

function colorLuminance(color: string) {
  const hex = color.match(/^#([\da-f]{3}|[\da-f]{6})$/i)?.[1];
  const rgb = hex?.length === 3 ? hex.replace(/./g, (digit) => digit + digit) : hex;
  return rgb ? [0.2126, 0.7152, 0.0722].reduce((sum, weight, i) => {
    const channel = parseInt(rgb.slice(i * 2, i * 2 + 2), 16) / 255;
    return sum + weight * (channel <= 0.04045
      ? channel / 12.92
      : ((channel + 0.055) / 1.055) ** 2.4);
  }, 0) : 0;
}

function autoNumberColor(background: string) {
  return colorLuminance(background) >= 0.179 ? "#000000" : "#ffffff";
}

function NumberBadge({ object }: { object: NumberObject }) {
  const { x, y, width, height } = bounds(object);
  const label = String(object.number);
  const inner = object.shape === "stamp" ? 0.84 : 1;
  let fontSize = height * 0.55 * inner;
  let labelX = object.x;
  let labelY = object.y + fontSize * 0.35;
  numberContext ??= document.createElement("canvas").getContext("2d");
  if (numberContext) {
    numberContext.font = `700 ${fontSize}px ${numberFont}`;
    let ink = numberContext.measureText(label);
    const inkWidth = ink.actualBoundingBoxLeft + ink.actualBoundingBoxRight;
    const maxWidth = width * 0.75 * inner;
    if (inkWidth > maxWidth) {
      fontSize *= maxWidth / inkWidth;
      numberContext.font = `700 ${fontSize}px ${numberFont}`;
      ink = numberContext.measureText(label);
    }
    labelX += (ink.actualBoundingBoxLeft - ink.actualBoundingBoxRight) / 2;
    labelY = object.y + (ink.actualBoundingBoxAscent - ink.actualBoundingBoxDescent) / 2;
  }
  const labelColor = object.labelColor ?? autoNumberColor(object.color);

  return (
    <>
      {object.shape === "roundedRectangle" ? (
        <rect x={x} y={y} width={width} height={height} rx={height * 0.22} fill={object.color} />
      ) : object.shape === "stamp" ? (
        <>
          <circle cx={object.x} cy={object.y + height * 0.03} r={height / 2} fill="#000" opacity="0.18" />
          <circle cx={object.x} cy={object.y} r={height / 2} fill="#fff" />
          <circle cx={object.x} cy={object.y} r={(height / 2) * inner} fill={object.color} />
        </>
      ) : (
        <circle cx={object.x} cy={object.y} r={height / 2} fill={object.color} />
      )}
      <text
        x={labelX}
        y={labelY}
        fill={labelColor}
        fontFamily={numberFont}
        fontSize={fontSize}
        fontWeight="700"
      >
        {label}
      </text>
    </>
  );
}
function move(o: Annotation, dx: number, dy: number): Annotation {
  if (o.type === "rectangle" || o.type === "ellipse" || o.type === "mosaic")
    return { ...o, x: o.x + dx, y: o.y + dy };
  if (o.type === "line")
    return {
      ...o,
      x1: o.x1 + dx,
      y1: o.y1 + dy,
      x2: o.x2 + dx,
      y2: o.y2 + dy,
    };
  if (o.type === "arrow")
    return {
      ...o,
      x1: o.x1 + dx,
      y1: o.y1 + dy,
      x2: o.x2 + dx,
      y2: o.y2 + dy,
      cx: o.cx + dx,
      cy: o.cy + dy,
    };
  if (o.type === "pen")
    return {
      ...o,
      points: o.points.map((p) => ({ x: p.x + dx, y: p.y + dy })),
    };
  if (o.type === "magnifier")
    return { ...o, sx: o.sx + dx, sy: o.sy + dy, lx: o.lx + dx, ly: o.ly + dy };
  return { ...o, x: o.x + dx, y: o.y + dy };
}
/** Dragging a magnifier moves its lens; the guide lines follow. An in-place lens moves with its area. */
function dragObject(o: Annotation, dx: number, dy: number): Annotation {
  if (o.type === "magnifier" && o.style !== "inplace") return { ...o, lx: o.lx + dx, ly: o.ly + dy };
  return move(o, dx, dy);
}
function pixelate(ctx: CanvasRenderingContext2D, o: BoxObject, block: number) {
  const x = Math.max(0, Math.floor(o.x)),
    y = Math.max(0, Math.floor(o.y)),
    w = Math.min(ctx.canvas.width - x, Math.max(1, Math.floor(o.width))),
    h = Math.min(ctx.canvas.height - y, Math.max(1, Math.floor(o.height)));
  if (w <= 0 || h <= 0) return;
  const data = ctx.getImageData(x, y, w, h);
  for (let by = 0; by < h; by += block)
    for (let bx = 0; bx < w; bx += block) {
      let r = 0,
        g = 0,
        b = 0,
        a = 0,
        n = 0;
      for (let py = by; py < Math.min(h, by + block); py++)
        for (let px = bx; px < Math.min(w, bx + block); px++) {
          const i = (py * w + px) * 4;
          r += data.data[i];
          g += data.data[i + 1];
          b += data.data[i + 2];
          a += data.data[i + 3];
          n++;
        }
      for (let py = by; py < Math.min(h, by + block); py++)
        for (let px = bx; px < Math.min(w, bx + block); px++) {
          const i = (py * w + px) * 4;
          data.data[i] = r / n;
          data.data[i + 1] = g / n;
          data.data[i + 2] = b / n;
          data.data[i + 3] = a / n;
        }
    }
  ctx.putImageData(data, x, y);
}

export default function AnnotationEditor({
  ref,
  historyProjectPath,
  imagePath: initialImagePath,
  width: initialWidth,
  height: initialHeight,
  initialObjects = [],
  onCopy,
  onSave,
  onSticker,
  editingSticker = false,
  onDocumentChange,
  onClose,
  onStatus,
  language = "zh-TW",
}: Props) {
  const [source, setSource] = useState({
    imagePath: initialImagePath, width: initialWidth, height: initialHeight, offsetX: 0, offsetY: 0,
  });
  const { imagePath, width, height } = source;
  const labels = language === "en" ? labelsEn : labelsZh;
  const canvasRef = useRef<HTMLCanvasElement>(null),
    previewRef = useRef<HTMLCanvasElement>(null),
    minimapRef = useRef<HTMLCanvasElement>(null),
    svgRef = useRef<SVGSVGElement>(null),
    inputRef = useRef<HTMLInputElement>(null),
    stageRef = useRef<HTMLDivElement>(null),
    scrollRef = useRef<HTMLDivElement>(null);
  const [tool, setTool] = useState<Tool>("rectangle"),
    [color, setColor] = useState(colors[0]),
    [strokeWidth, setStrokeWidth] = useState(4),
    [lineStyle, setLineStyle] = useState<LineStyle>("solid"),
    [objects, setObjects] = useState<Annotation[]>(initialObjects),
    [undoStack, setUndo] = useState<DocumentSnapshot[]>([]),
    [redoStack, setRedo] = useState<DocumentSnapshot[]>([]),
    [selectedId, setSelected] = useState<string | null>(null),
    [hoveredId, setHovered] = useState<string | null>(null);
  const [paletteOpen, setPaletteOpen] = useState(false);
  const [start, setStart] = useState<Point | null>(null),
    [current, setCurrent] = useState<Point | null>(null),
    [penPoints, setPenPoints] = useState<Point[]>([]),
    [moving, setMoving] = useState<{
      id: string;
      origin: Point;
      object: Annotation;
    } | null>(null),
    [editing, setEditing] = useState<{
      id: string;
      x: number;
      y: number;
      value: string;
      original: TextObject | null;
      historyCaptured: boolean;
    } | null>(null);
  const [fontFamily, setFontFamily] = useState(fonts[0]),
    [fontSize, setFontSize] = useState(32),
    [bold, setBold] = useState(false),
    [italic, setItalic] = useState(false),
    [outlineColor, setOutlineColor] = useState("#ffffff"),
    [outlineWidth, setOutlineWidth] = useState(1),
    [nextNumber, setNextNumber] = useState(() =>
      initialObjects.reduce((next, object) => object.type === "number" ? Math.max(next, object.number + 1) : next, 1)),
    [numberSize, setNumberSize] = useState(40),
    [numberBackground, setNumberBackground] = useState("#ff3b30"),
    [numberLabelColor, setNumberLabelColor] = useState<string | null>("#ffffff"),
    [mosaicBlock, setMosaicBlock] = useState(18),
    [stampChoice, setStampChoice] = useState<StampChoice>({ kind: "number", color: numberStampColors[0] }),
    [stampSize, setStampSize] = useState(40),
    [stampPanelOpen, setStampPanelOpen] = useState(false),
    [magnifierStyle, setMagnifierStyle] = useState<MagnifierStyle>("cone"),
    [magnifierScale, setMagnifierScale] = useState(2),
    [magnifierBadge, setMagnifierBadge] = useState(true),
    [magnifierShadow, setMagnifierShadow] = useState(true),
    [lensImage, setLensImage] = useState<string | null>(null),
    [loading, setLoading] = useState(true),
    [saving, setSaving] = useState(false),
    [message, setMessage] = useState(""),
    [error, setError] = useState(""),
    [visualBounds, setVisualBounds] = useState<{
      x: number;
      y: number;
      width: number;
      height: number;
    } | null>(null);
  const [stageScale, setStageScale] = useState(1);
  const [cropRect, setCropRect] = useState<{
    x: number;
    y: number;
    width: number;
    height: number;
  } | null>(null);
  const [zoom, setZoom] = useState(100);
  // Keep crop controls at 12 CSS pixels even when the image is zoomed out.
  const cropHandleSize = 12 / (zoom / 100);
  const [zoomMenuOpen, setZoomMenuOpen] = useState(false);
  const [minimapOpen, setMinimapOpen] = useState(false);
  const [viewport, setViewport] = useState({ x: 0, y: 0, width: 100, height: 100 });
  const minimapScale = Math.min(210 / Math.max(1, width), 150 / Math.max(1, height));
  const minimapWidth = Math.max(1, Math.round(width * minimapScale));
  const minimapHeight = Math.max(1, Math.round(height * minimapScale));
  const selected = objects.find((o) => o.id === selectedId),
    hover = objects.find((o) => o.id === (selectedId || hoveredId));
  const activeNumberBackground = selected?.type === "number" ? selected.color : numberBackground;
  const activeNumberLabel = selected?.type === "number" ? selected.labelColor ?? null : numberLabelColor;
  const draft =
    start && current
      ? {
          x: Math.min(start.x, current.x),
          y: Math.min(start.y, current.y),
          width: Math.abs(current.x - start.x),
          height: Math.abs(current.y - start.y),
        }
      : null;
  const cropPreview = tool === "crop" ? (draft ?? cropRect) : null;
  const editingWidth = useMemo(() => {
    if (!editing) return 2;
    const canvas = document.createElement("canvas"),
      context = canvas.getContext("2d");
    if (!context) return fontSize;
    context.font = `${italic ? "italic " : ""}${bold ? "700 " : "400 "}${fontSize}px "${fontFamily}"`;
    return Math.max(
      fontSize * 0.45,
      context.measureText(editing.value || " ").width + 4,
    );
  }, [editing, fontFamily, fontSize, bold, italic]);
  const currentDocument = (): DocumentSnapshot => ({ ...source, objects });
  const snapshot = () => {
    setUndo((s) => [...s, currentDocument()]);
    setRedo([]);
  };
  const pointFrom = (e: React.PointerEvent<SVGSVGElement>): Point => {
    const r = e.currentTarget.getBoundingClientRect();
    return {
      x: ((e.clientX - r.left) * width) / r.width,
      y: ((e.clientY - r.top) * height) / r.height,
    };
  };

  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    (async () => {
      let image: Image | undefined;
      try {
        image = await Image.fromPath(imagePath);
        const rgba = await image.rgba();
        if (!cancelled)
          canvasRef.current
            ?.getContext("2d")
            ?.putImageData(
              new ImageData(new Uint8ClampedArray(rgba), width, height),
              0,
              0,
            );
      } catch (e) {
        if (!cancelled) setError(String(e));
      } finally {
        await image?.close();
        if (!cancelled) setLoading(false);
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [imagePath, width, height]);
  useEffect(() => {
    const c = previewRef.current,
      base = canvasRef.current;
    if (!c || !base || loading) return;
    const ctx = c.getContext("2d");
    if (!ctx) return;
    ctx.clearRect(0, 0, width, height);
    ctx.drawImage(base, 0, 0);
    objects
      .filter((o): o is BoxObject => o.type === "mosaic")
      .forEach((o) => pixelate(ctx, o, o.blockSize ?? 18));
    if (draft && tool === "mosaic")
      pixelate(
        ctx,
        {
          id: "draft",
          type: "mosaic",
          color,
          strokeWidth,
          blockSize: mosaicBlock,
          ...draft,
        },
        mosaicBlock,
      );
  }, [
    objects,
    draft,
    tool,
    mosaicBlock,
    loading,
    width,
    height,
    color,
    strokeWidth,
  ]);
  const needsLensImage = tool === "magnifier" || objects.some((o) => o.type === "magnifier");
  const mosaicKey = useMemo(
    () => JSON.stringify(objects.filter((o) => o.type === "mosaic")),
    [objects],
  );
  useEffect(() => {
    if (!needsLensImage || loading) return;
    // The lens shows the picture (with mosaics) as an embedded image so that saving the
    // annotation layer also saves the magnified content.
    const frame = requestAnimationFrame(() => {
      try {
        const preview = previewRef.current;
        if (preview) setLensImage(preview.toDataURL("image/png"));
      } catch (reason) {
        setError(String(reason));
      }
    });
    return () => cancelAnimationFrame(frame);
  }, [needsLensImage, loading, mosaicKey, imagePath, width, height]);
  useEffect(() => {
    const id = selectedId || hoveredId;
    // A magnifier's lens holds the whole picture clipped to the lens, and getBBox
    // ignores clipping, so its frame comes from its geometry instead.
    if (!id || !svgRef.current || objects.find((o) => o.id === id)?.type === "magnifier") {
      setVisualBounds(null);
      return;
    }
    const frame = requestAnimationFrame(() => {
      const node = svgRef.current?.querySelector(
        `[data-object-id="${id}"]`,
      ) as SVGGraphicsElement | null;
      if (node) {
        const b = node.getBBox();
        setVisualBounds({ x: b.x, y: b.y, width: b.width, height: b.height });
      }
    });
    return () => cancelAnimationFrame(frame);
  }, [selectedId, hoveredId, objects]);
  useEffect(() => {
    if (!editing) return;
    const timer = window.setTimeout(() => inputRef.current?.focus(), 0);
    const input = inputRef.current;
    const resizeText = (event: WheelEvent) => {
      event.preventDefault();
      event.stopPropagation();
      setFontSize((size) => {
        const next = Math.max(
          8,
          Math.min(240, size + (event.deltaY < 0 ? 2 : -2)),
        );
        setObjects((items) =>
          items.map((object) =>
            object.id === editing.id && object.type === "text"
              ? { ...object, fontSize: next }
              : object,
          ),
        );
        return next;
      });
    };
    input?.addEventListener("wheel", resizeText, { passive: false });
    return () => {
      window.clearTimeout(timer);
      input?.removeEventListener("wheel", resizeText);
    };
  }, [editing]);
  useEffect(() => {
    const stage = stageRef.current;
    if (!stage) return;
    const update = () =>
      setStageScale(stage.getBoundingClientRect().width / width);
    update();
    const observer = new ResizeObserver(update);
    observer.observe(stage);
    return () => observer.disconnect();
  }, [width]);
  function fitZoomToEditor() {
    const editorWidth = scrollRef.current?.clientWidth;
    if (!editorWidth || width <= 0) return;
    setZoom(Math.max(25, Math.min(300, Math.round((editorWidth / width) * 100))));
  }
  useEffect(() => {
    if (loading) return;
    const frame = requestAnimationFrame(fitZoomToEditor);
    return () => cancelAnimationFrame(frame);
  }, [loading, imagePath, width, height]);
  useEffect(() => {
    const base = canvasRef.current;
    const minimap = minimapRef.current;
    if (!base || !minimap || loading) return;
    const frame = requestAnimationFrame(() => {
      const context = minimap.getContext("2d");
      context?.clearRect(0, 0, width, height);
      context?.drawImage(base, 0, 0, width, height);
    });
    return () => cancelAnimationFrame(frame);
  }, [loading, imagePath, width, height]);
  useEffect(() => {
    const scroll = scrollRef.current;
    const stage = stageRef.current;
    if (!scroll || !stage) return;
    const updateViewport = () => {
      const scrollWidth = Math.max(1, scroll.scrollWidth);
      const scrollHeight = Math.max(1, scroll.scrollHeight);
      setViewport({
        x: (scroll.scrollLeft / scrollWidth) * 100,
        y: (scroll.scrollTop / scrollHeight) * 100,
        width: Math.min(100, (scroll.clientWidth / scrollWidth) * 100),
        height: Math.min(100, (scroll.clientHeight / scrollHeight) * 100),
      });
    };
    updateViewport();
    scroll.addEventListener("scroll", updateViewport, { passive: true });
    const observer = new ResizeObserver(updateViewport);
    observer.observe(scroll);
    observer.observe(stage);
    return () => {
      scroll.removeEventListener("scroll", updateViewport);
      observer.disconnect();
    };
  }, [zoom, width, height]);
  function panFromNavigator(event: React.PointerEvent<HTMLDivElement>) {
    const scroll = scrollRef.current;
    if (!scroll) return;
    const bounds = event.currentTarget.getBoundingClientRect();
    const x = Math.max(0, Math.min(1, (event.clientX - bounds.left) / bounds.width));
    const y = Math.max(0, Math.min(1, (event.clientY - bounds.top) / bounds.height));
    scroll.scrollLeft = Math.max(
      0,
      Math.min(scroll.scrollWidth - scroll.clientWidth, x * scroll.scrollWidth - scroll.clientWidth / 2),
    );
    scroll.scrollTop = Math.max(
      0,
      Math.min(scroll.scrollHeight - scroll.clientHeight, y * scroll.scrollHeight - scroll.clientHeight / 2),
    );
  }
  useEffect(() => {
    if (error) onStatus(error, true);
    else if (message) onStatus(message);
  }, [error, message]);
  const [saveState, setSaveState] = useState<SaveState>("pending");
  const [saveError, setSaveError] = useState("");
  const [autoSave] = useState(() => new AutoSaveQueue<DocumentSnapshot>(
    (document) => invoke("auto_save_annotation_project", {
      imagePath: document.imagePath,
      historyImagePath: initialImagePath,
      historyProjectPath,
      canvasWidth: document.width,
      canvasHeight: document.height,
      objects: document.objects,
    }),
    (state, reason) => {
      setSaveState(state);
      setSaveError(state === "error" ? String(reason) : "");
    },
  ));
  useLayoutEffect(() => {
    autoSave.schedule(currentDocument());
    onDocumentChange(currentDocument());
  }, [source, objects]);
  useEffect(() => () => autoSave.cancelTimer(), [autoSave]);
  useImperativeHandle(ref, () => ({
    async flush() {
      if (saving || moving || start) throw new Error("請先完成目前的編輯操作，再切換圖片。");
      await autoSave.flush();
    },
  }));
  useEffect(() => {
    const fn = (e: KeyboardEvent) => {
      if (editing || loading || saving || e.isComposing || ownsEditingKeys(e.target)) return;
      if ((e.ctrlKey || (isMac && e.metaKey)) && e.key.toLowerCase() === "z") {
        e.preventDefault();
        e.shiftKey ? redo() : undo();
      } else if ((e.ctrlKey || (isMac && e.metaKey)) && e.key.toLowerCase() === "y") {
        e.preventDefault();
        redo();
      } else if ((e.key === "Delete" || e.key === "Backspace") && selectedId) {
        e.preventDefault();
        removeSelected();
      }
    };
    window.addEventListener("keydown", fn);
    return () => window.removeEventListener("keydown", fn);
  });
  useEffect(() => {
    const svg = svgRef.current;
    if (!svg) return;
    const handleWheel = (event: WheelEvent) => {
      if (!hoveredId) return;
      event.preventDefault();
      event.stopPropagation();
      const step = event.deltaY < 0 ? 1 : -1;
      const target = objects.find((object) => object.id === hoveredId);
      if (!target) return;
      if (target.type === "number") {
        setNumberSize(
          Math.max(16, Math.min(240, target.size + step * 2)),
        );
      } else if (target.type === "stamp") {
        setStampSize(Math.max(16, Math.min(240, target.size + step * 2)));
      } else if (target.type === "text") {
        setFontSize(
          Math.max(8, Math.min(240, Math.round(target.fontSize + step * 2))),
        );
      } else if (target.type !== "mosaic") {
        setStrokeWidth(
          Math.max(1, Math.min(32, target.strokeWidth + step)),
        );
      }
      setUndo((stack) => [...stack, currentDocument()]);
      setRedo([]);
      setObjects((items) =>
        items.map((object) =>
          object.id !== hoveredId
            ? object
            : object.type === "text"
              ? {
                  ...object,
                  fontSize: Math.max(
                    8,
                    Math.min(240, object.fontSize + step * 2),
                  ),
                }
              : object.type === "number" || object.type === "stamp"
                ? {
                    ...object,
                    size: Math.max(16, Math.min(240, object.size + step * 2)),
                  }
                : object.type === "mosaic"
                  ? {
                      ...object,
                      blockSize: Math.max(
                        4,
                        Math.min(60, (object.blockSize ?? 18) + step * 2),
                      ),
                    }
                  : {
                      ...object,
                      strokeWidth: Math.max(
                        1,
                        Math.min(32, object.strokeWidth + step),
                      ),
                    },
        ),
      );
    };
    svg.addEventListener("wheel", handleWheel, { passive: false });
    return () => svg.removeEventListener("wheel", handleWheel);
  }, [hoveredId, objects]);
  function restoreDocument(document: DocumentSnapshot) {
    if (document.imagePath !== imagePath) setLoading(true);
    setSource({ imagePath: document.imagePath, width: document.width, height: document.height,
      offsetX: document.offsetX, offsetY: document.offsetY });
    setObjects(document.objects);
    setSelected(null);
    setHovered(null);
    setEditing(null);
    setCropRect(null);
  }
  function undo() {
    const p = undoStack[undoStack.length - 1];
    if (!p) return;
    setRedo((s) => [...s, currentDocument()]);
    restoreDocument(p);
    setUndo((s) => s.slice(0, -1));
    setSelected(null);
  }
  function redo() {
    const n = redoStack[redoStack.length - 1];
    if (!n) return;
    setUndo((s) => [...s, currentDocument()]);
    restoreDocument(n);
    setRedo((s) => s.slice(0, -1));
    setSelected(null);
  }
  function removeSelected() {
    if (!selectedId) return;
    snapshot();
    setObjects((a) => a.filter((o) => o.id !== selectedId));
    setSelected(null);
  }
  function cropHandleDown(
    event: React.PointerEvent<SVGRectElement>,
    handle: CropHandle,
  ) {
    if (!cropRect) return;
    event.preventDefault();
    event.stopPropagation();
    const svg = event.currentTarget.ownerSVGElement;
    if (!svg) return;
    const original = cropRect;
    const resize = (pointer: PointerEvent) => {
      const frame = svg.getBoundingClientRect();
      const point = {
        x: Math.max(
          0,
          Math.min(width, ((pointer.clientX - frame.left) * width) / frame.width),
        ),
        y: Math.max(
          0,
          Math.min(height, ((pointer.clientY - frame.top) * height) / frame.height),
        ),
      };
      let left = original.x;
      let top = original.y;
      let right = original.x + original.width;
      let bottom = original.y + original.height;
      if (handle.includes("w")) left = Math.min(point.x, right - 8);
      if (handle.includes("e")) right = Math.max(point.x, left + 8);
      if (handle.includes("n")) top = Math.min(point.y, bottom - 8);
      if (handle.includes("s")) bottom = Math.max(point.y, top + 8);
      setCropRect({
        x: left,
        y: top,
        width: right - left,
        height: bottom - top,
      });
    };
    const finish = () => {
      window.removeEventListener("pointermove", resize);
      window.removeEventListener("pointerup", finish);
    };
    window.addEventListener("pointermove", resize);
    window.addEventListener("pointerup", finish);
  }
  async function applyCrop() {
    if (loading || saving || !cropRect || !canvasRef.current) return;
    const x = Math.max(0, Math.floor(cropRect.x));
    const y = Math.max(0, Math.floor(cropRect.y));
    const cropWidth = Math.min(width - x, Math.max(1, Math.round(cropRect.width)));
    const cropHeight = Math.min(height - y, Math.max(1, Math.round(cropRect.height)));
    if (cropWidth < 8 || cropHeight < 8) {
      onStatus(language === "en" ? "The crop area is too small." : "裁切範圍太小。", true);
      return;
    }
    setSaving(true);
    try {
      const context = canvasRef.current.getContext("2d");
      if (!context) throw new Error("Canvas is unavailable");
      const pixels = context.getImageData(x, y, cropWidth, cropHeight);
      const croppedPath = await invoke<string>("save_composited_image", {
        width: cropWidth,
        height: cropHeight,
        rgba: Array.from(pixels.data),
      });
      const intersectsCrop = (object: Annotation) => {
        const frame = bounds(object);
        return (
          frame.x + frame.width >= x &&
          frame.y + frame.height >= y &&
          frame.x <= x + cropWidth &&
          frame.y <= y + cropHeight
        );
      };
      const shiftedObjects = objects
        .filter(intersectsCrop)
        .map((object) => move(object, -x, -y));
      snapshot();
      restoreDocument({
        imagePath: croppedPath,
        offsetX: source.offsetX + x,
        offsetY: source.offsetY + y,
        width: cropWidth,
        height: cropHeight,
        objects: shiftedObjects,
      });
      onStatus(language === "en" ? "Image crop applied." : "已套用影像裁切。", false);
    } catch (reason) {
      onStatus(String(reason), true);
    } finally {
      setSaving(false);
    }
  }
  function down(e: React.PointerEvent<SVGSVGElement>) {
    if (loading || saving) return;
    if ((e.target as Element).closest("[data-object-id],.control-point"))
      return;
    const p = pointFrom(e);
    setSelected(null);
    if (tool === "text") {
      const id = crypto.randomUUID();
      setEditing({
        id,
        x: p.x,
        y: p.y,
        value: "",
        original: null,
        historyCaptured: false,
      });
      return;
    }
    if (tool === "stamp") {
      snapshot();
      const id = crypto.randomUUID();
      if (stampChoice.kind === "number" && "color" in stampChoice) {
        const o: NumberObject = {
          id,
          type: "number",
          shape: "stamp",
          labelColor: null,
          x: p.x,
          y: p.y,
          number: nextNumber,
          size: stampSize,
          color: stampChoice.color,
          strokeWidth,
        };
        setObjects((a) => [...a, o]);
        setNextNumber((n) => n + 1);
      } else {
        const o: StampObject = { id, type: "stamp", kind: stampChoice.kind, x: p.x, y: p.y, size: stampSize, color, strokeWidth };
        setObjects((a) => [...a, o]);
      }
      setSelected(id);
      return;
    }
    if (tool === "number" || tool === "rounded-number") {
      snapshot();
      const o: NumberObject = {
        id: crypto.randomUUID(),
        type: "number",
        shape: tool === "rounded-number" ? "roundedRectangle" : "circle",
        labelColor: numberLabelColor,
        x: p.x,
        y: p.y,
        number: nextNumber,
        size: numberSize,
        color: numberBackground,
        strokeWidth,
      };
      setObjects((a) => [...a, o]);
      setSelected(o.id);
      setNextNumber((n) => n + 1);
      return;
    }
    setStart(p);
    setCurrent(p);
    if (tool === "pen") setPenPoints([p]);
    e.currentTarget.setPointerCapture(e.pointerId);
  }
  function motion(e: React.PointerEvent<SVGSVGElement>) {
    const p = pointFrom(e);
    if (moving) {
      setObjects((a) =>
        a.map((o) =>
          o.id === moving.id
            ? dragObject(moving.object, p.x - moving.origin.x, p.y - moving.origin.y)
            : o,
        ),
      );
      return;
    }
    if (!start) return;
    setCurrent(p);
    if (tool === "pen") setPenPoints((a) => [...a, p]);
  }
  function up(e: React.PointerEvent<SVGSVGElement>) {
    if (moving) {
      setUndo((s) => [
        ...s,
        { ...source, objects: objects.map((o) => (o.id === moving.id ? moving.object : o)) },
      ]);
      setRedo([]);
      setMoving(null);
      return;
    }
    if (!start) return;
    const end = pointFrom(e);
    if (tool === "crop") {
      const nextCrop = {
        x: Math.max(0, Math.min(start.x, end.x)),
        y: Math.max(0, Math.min(start.y, end.y)),
        width: Math.min(width, Math.abs(end.x - start.x)),
        height: Math.min(height, Math.abs(end.y - start.y)),
      };
      if (nextCrop.width >= 8 && nextCrop.height >= 8) setCropRect(nextCrop);
      setStart(null);
      setCurrent(null);
      return;
    }
    const id = crypto.randomUUID();
    let o: Annotation | null = null;
    if (tool === "rectangle" || tool === "ellipse" || tool === "mosaic")
      o = {
        id,
        type: tool,
        color,
        strokeWidth,
        lineStyle,
        blockSize: tool === "mosaic" ? mosaicBlock : undefined,
        x: Math.min(start.x, end.x),
        y: Math.min(start.y, end.y),
        width: Math.abs(end.x - start.x),
        height: Math.abs(end.y - start.y),
      };
    else if (tool === "arrow")
      o = {
        id,
        type: "arrow",
        color,
        strokeWidth,
        x1: start.x,
        y1: start.y,
        x2: end.x,
        y2: end.y,
        cx: (start.x + end.x) / 2,
        cy: (start.y + end.y) / 2,
        lineStyle,
      };
    else if (tool === "line")
      o = {
        id,
        type: "line",
        color,
        strokeWidth,
        lineStyle,
        x1: start.x,
        y1: start.y,
        x2: end.x,
        y2: end.y,
      };
    else if (tool === "pen" && penPoints.length > 1)
      o = { id, type: "pen", color, strokeWidth, points: penPoints };
    else if (tool === "magnifier") {
      const area = {
        style: magnifierStyle,
        sx: (start.x + end.x) / 2,
        sy: (start.y + end.y) / 2,
        sw: Math.max(8, Math.abs(end.x - start.x)),
        sh: Math.max(8, Math.abs(end.y - start.y)),
        scale: magnifierScale,
        badge: magnifierBadge,
        shadow: magnifierShadow,
      };
      const lens = placeLens(area, width, height);
      o = { id, type: "magnifier", color, strokeWidth, ...area, lx: lens.x, ly: lens.y };
    }
    if (
      o &&
      (tool === "pen" || Math.hypot(end.x - start.x, end.y - start.y) > 3)
    ) {
      snapshot();
      setObjects((a) => [...a, o!]);
      setSelected(id);
    }
    setStart(null);
    setCurrent(null);
    setPenPoints([]);
  }
  function objectDown(e: React.PointerEvent<SVGElement>, o: Annotation) {
    e.preventDefault();
    e.stopPropagation();
    window.getSelection()?.removeAllRanges();
    if (tool === "eraser") {
      snapshot();
      setObjects((a) => a.filter((x) => x.id !== o.id));
      return;
    }
    if (tool === "text" && o.type === "text") {
      setSelected(o.id);
      setColor(o.color);
      setStrokeWidth(o.strokeWidth);
      setFontFamily(o.fontFamily);
      setFontSize(o.fontSize);
      setBold(o.bold);
      setItalic(o.italic);
      setOutlineColor(o.outlineColor);
      setOutlineWidth(o.outlineWidth);
      setEditing({
        id: o.id,
        x: o.x,
        y: o.y - o.fontSize,
        value: o.text,
        original: { ...o },
        historyCaptured: false,
      });
      return;
    }
    const svg = e.currentTarget.ownerSVGElement;
    if (!svg) return;
    const r = svg.getBoundingClientRect(),
      origin = {
        x: ((e.clientX - r.left) * width) / r.width,
        y: ((e.clientY - r.top) * height) / r.height,
      };
    svg.setPointerCapture(e.pointerId);
    setSelected(o.id);
    setTool(
      o.type === "number" && o.shape === "roundedRectangle"
        ? "rounded-number"
        : o.type === "number" && o.shape === "stamp"
          ? "stamp"
          : o.type,
    );
    setStampPanelOpen(false);
    if (o.type === "number" && o.shape === "stamp") {
      setStampChoice({ kind: "number", color: o.color });
      setStampSize(o.size);
    }
    if (o.type === "stamp") {
      setStampChoice({ kind: o.kind });
      setStampSize(o.size);
    }
    if (o.type === "magnifier") {
      setMagnifierStyle(o.style);
      setMagnifierScale(o.scale);
      setMagnifierBadge(o.badge);
      setMagnifierShadow(o.shadow);
    }
    if (o.type !== "number") setColor(o.color);
    setStrokeWidth(o.strokeWidth);
    if (o.type === "number") {
      setNumberSize(o.size);
      setNumberBackground(o.color);
      setNumberLabelColor(o.labelColor ?? null);
    }
    if (
      o.type === "rectangle" ||
      o.type === "ellipse" ||
      o.type === "line" ||
      o.type === "arrow"
    )
      setLineStyle(o.lineStyle ?? "solid");
    setMoving({ id: o.id, origin, object: o });
  }
  function curveDown(e: React.PointerEvent<SVGCircleElement>, o: ArrowObject) {
    e.stopPropagation();
    const svg = e.currentTarget.ownerSVGElement;
    if (!svg) return;
    snapshot();
    const moveCurve = (ev: PointerEvent) => {
      const r = svg.getBoundingClientRect(),
        p = {
          x: ((ev.clientX - r.left) * width) / r.width,
          y: ((ev.clientY - r.top) * height) / r.height,
        };
      setObjects((a) =>
        a.map((x) =>
          x.id === o.id && x.type === "arrow" ? { ...x, cx: p.x, cy: p.y } : x,
        ),
      );
    };
    const done = () => {
      window.removeEventListener("pointermove", moveCurve);
      window.removeEventListener("pointerup", done);
    };
    window.addEventListener("pointermove", moveCurve);
    window.addEventListener("pointerup", done);
  }
  function magnifierHandleDown(
    e: React.PointerEvent<SVGElement>,
    o: MagnifierObject,
    mode: "source" | "resize",
  ) {
    e.preventDefault();
    e.stopPropagation();
    const svg = e.currentTarget.ownerSVGElement;
    if (!svg) return;
    snapshot();
    const lens = magnifierLensSize(o);
    const lensCenter = o.style === "inplace" ? { x: o.sx, y: o.sy } : { x: o.lx, y: o.ly };
    const startDistance = Math.max(4, lens.w / 2);
    const dragHandle = (ev: PointerEvent) => {
      const r = svg.getBoundingClientRect(),
        p = {
          x: ((ev.clientX - r.left) * width) / r.width,
          y: ((ev.clientY - r.top) * height) / r.height,
        };
      setObjects((items) =>
        items.map((item) => {
          if (item.id !== o.id || item.type !== "magnifier") return item;
          if (mode === "source")
            return item.style === "inplace"
              ? { ...item, sx: p.x, sy: p.y, lx: p.x, ly: p.y }
              : { ...item, sx: p.x, sy: p.y };
          // Resizing the lens keeps the magnification and changes the magnified area.
          const ratio = Math.max(0.2, Math.abs(p.x - lensCenter.x) / startDistance);
          return { ...item, sw: Math.max(8, o.sw * ratio), sh: Math.max(8, o.sh * ratio) };
        }),
      );
    };
    const done = () => {
      window.removeEventListener("pointermove", dragHandle);
      window.removeEventListener("pointerup", done);
    };
    window.addEventListener("pointermove", dragHandle);
    window.addEventListener("pointerup", done);
  }
  function updateMagnifier(patch: Partial<MagnifierFields>) {
    if (patch.style) setMagnifierStyle(patch.style);
    if (patch.scale) setMagnifierScale(patch.scale);
    if (patch.badge !== undefined) setMagnifierBadge(patch.badge);
    if (patch.shadow !== undefined) setMagnifierShadow(patch.shadow);
    if (selected?.type !== "magnifier") return;
    const next = { ...selected, ...patch };
    // Switching to or from the in-place style needs a new lens position.
    if (patch.style && (patch.style === "inplace") !== (selected.style === "inplace")) {
      const lens = placeLens(next, width, height);
      next.lx = lens.x;
      next.ly = lens.y;
    }
    updateSelected(next);
  }
  function chooseStamp(choice: StampChoice) {
    setStampChoice(choice);
    setStampPanelOpen(false);
    setTool("stamp");
    // A choice from the panel is for the next stamp, not the one that was just placed.
    setSelected(null);
  }
  function textObjectFromEditing(value: string): TextObject {
    if (!editing) throw new Error("Text editing is not active");
    return {
      id: editing.id,
      type: "text",
      x: editing.x,
      y: editing.y + fontSize,
      text: value,
      color,
      strokeWidth,
      fontSize,
      fontFamily,
      bold,
      italic,
      outlineColor,
      outlineWidth,
    };
  }
  function changeEditingText(value: string) {
    if (!editing) return;
    if (!editing.historyCaptured) {
      setUndo((stack) => [...stack, currentDocument()]);
      setRedo([]);
    }
    const existing = objects.some((object) => object.id === editing.id);
    if (existing) {
      setObjects((items) =>
        items.map((object) =>
          object.id === editing.id && object.type === "text"
            ? { ...object, text: value }
            : object,
        ),
      );
    } else if (value.length > 0) {
      setObjects((items) => [...items, textObjectFromEditing(value)]);
      setSelected(editing.id);
    }
    setEditing({ ...editing, value, historyCaptured: true });
  }
  function commitText() {
    if (!editing) return;
    const exists = objects.some((object) => object.id === editing.id);
    if (!editing.value.trim()) {
      if (exists) setObjects((items) => items.filter((object) => object.id !== editing.id));
      setSelected(null);
    } else if (!exists) {
      setUndo((stack) => [...stack, currentDocument()]);
      setRedo([]);
      setObjects((items) => [...items, textObjectFromEditing(editing.value)]);
      setSelected(editing.id);
    }
    setEditing(null);
  }
  function cancelText() {
    if (!editing) return;
    if (editing.original) {
      const original = editing.original;
      setObjects((items) =>
        items.map((object) => (object.id === original.id ? original : object)),
      );
      setSelected(original.id);
    } else {
      setObjects((items) => items.filter((object) => object.id !== editing.id));
      setSelected(null);
    }
    setEditing(null);
  }
  function textResizeDown(
    event: React.PointerEvent<SVGCircleElement>,
    object: TextObject,
    corner: "nw" | "ne" | "sw" | "se",
  ) {
    event.preventDefault();
    event.stopPropagation();
    const svg = event.currentTarget.ownerSVGElement;
    if (!svg) return;
    const frame = visualBounds ?? bounds(object);
    const center = {
      x: frame.x + frame.width / 2,
      y: frame.y + frame.height / 2,
    };
    const cornerPoint = {
      x: corner.endsWith("e") ? frame.x + frame.width : frame.x,
      y: corner.startsWith("s") ? frame.y + frame.height : frame.y,
    };
    const initialDistance = Math.max(
      1,
      Math.hypot(cornerPoint.x - center.x, cornerPoint.y - center.y),
    );
    snapshot();
    const resize = (pointer: PointerEvent) => {
      const rect = svg.getBoundingClientRect();
      const point = {
        x: ((pointer.clientX - rect.left) * width) / rect.width,
        y: ((pointer.clientY - rect.top) * height) / rect.height,
      };
      const scale = Math.hypot(point.x - center.x, point.y - center.y) / initialDistance;
      const nextSize = Math.round(
        Math.max(8, Math.min(240, object.fontSize * scale)),
      );
      const appliedScale = nextSize / object.fontSize;
      setFontSize(nextSize);
      setObjects((items) =>
        items.map((item) =>
          item.id === object.id && item.type === "text"
            ? {
                ...item,
                x: center.x + (object.x - center.x) * appliedScale,
                y: center.y + (object.y - center.y) * appliedScale,
                fontSize: nextSize,
              }
            : item,
        ),
      );
    };
    const finish = () => {
      window.removeEventListener("pointermove", resize);
      window.removeEventListener("pointerup", finish);
    };
    window.addEventListener("pointermove", resize);
    window.addEventListener("pointerup", finish);
  }
  function textMoveFrameDown(
    event: React.PointerEvent<SVGRectElement>,
    object: TextObject,
  ) {
    event.preventDefault();
    event.stopPropagation();
    const svg = event.currentTarget.ownerSVGElement;
    if (!svg) return;
    const rect = svg.getBoundingClientRect();
    const origin = {
      x: ((event.clientX - rect.left) * width) / rect.width,
      y: ((event.clientY - rect.top) * height) / rect.height,
    };
    const originalEditing =
      editing?.id === object.id ? { x: editing.x, y: editing.y } : null;
    snapshot();
    const moveFrame = (pointer: PointerEvent) => {
      const point = {
        x: ((pointer.clientX - rect.left) * width) / rect.width,
        y: ((pointer.clientY - rect.top) * height) / rect.height,
      };
      const dx = point.x - origin.x;
      const dy = point.y - origin.y;
      setObjects((items) =>
        items.map((item) =>
          item.id === object.id && item.type === "text"
            ? { ...item, x: object.x + dx, y: object.y + dy }
            : item,
        ),
      );
      if (originalEditing) {
        setEditing((current) =>
          current?.id === object.id
            ? {
                ...current,
                x: originalEditing.x + dx,
                y: originalEditing.y + dy,
              }
            : current,
        );
      }
    };
    const finish = () => {
      window.removeEventListener("pointermove", moveFrame);
      window.removeEventListener("pointerup", finish);
    };
    window.addEventListener("pointermove", moveFrame);
    window.addEventListener("pointerup", finish);
  }
  function updateSelected(patch: Record<string, unknown>) {
    if (!selectedId) return;
    snapshot();
    setObjects((a) =>
      a.map((o) =>
        o.id === selectedId ? ({ ...o, ...patch } as Annotation) : o,
      ),
    );
  }
  function updateNumberColors(background: string, foreground: string | null) {
    setNumberBackground(background);
    setNumberLabelColor(foreground);
    if (selected?.type === "number") {
      updateSelected({ color: background, labelColor: foreground });
    }
  }
  async function saveProject() {
    setSaving(true);
    try {
      const folder = await downloadDir();
      const destination = await save({
        title: "儲存 CaptureFlow 可編輯專案",
        defaultPath: await join(folder, "CaptureFlow-project.json"),
        filters: [{ name: "CaptureFlow JSON 專案", extensions: ["json"] }],
      });
      if (!destination) return;
      const p = await invoke<string>("save_annotation_project", {
        imagePath,
        canvasWidth: width,
        canvasHeight: height,
        objects,
        destination,
      });
      setMessage(`可編輯專案已儲存：${p}`);
    } catch (e) {
      setError(String(e));
    } finally {
      setSaving(false);
    }
  }
  function loadProject() {
    /* 專案開啟入口已移至左側選單。 */
  }
  async function createComposite() {
    if (!canvasRef.current || !svgRef.current) return null;
    setSaving(true);
    const out = document.createElement("canvas");
    out.width = width;
    out.height = height;
    const ctx = out.getContext("2d");
    if (!ctx) {
      setSaving(false);
      return null;
    }
    ctx.drawImage(canvasRef.current, 0, 0);
    objects
      .filter((o): o is BoxObject => o.type === "mosaic")
      .forEach((o) => pixelate(ctx, o, o.blockSize ?? 18));
    const svg = svgRef.current.cloneNode(true) as SVGSVGElement;
    svg
      .querySelectorAll(".selection-ui,[data-object-type='mosaic']")
      .forEach((n) => n.remove());
    const url = URL.createObjectURL(
      new Blob([new XMLSerializer().serializeToString(svg)], {
        type: "image/svg+xml",
      }),
    );
    try {
      const img = new window.Image();
      await new Promise<void>((ok, no) => {
        img.onload = () => ok();
        img.onerror = () => no(new Error("無法合成標註"));
        img.src = url;
      });
      ctx.drawImage(img, 0, 0, width, height);
      const compositePath = await invoke<string>("save_composited_image", {
        width,
        height,
        rgba: Array.from(ctx.getImageData(0, 0, width, height).data),
      });
      setMessage("已建立輸出圖片；標註物件仍可繼續編輯");
      return compositePath;
    } catch (e) {
      setError(String(e));
      return null;
    } finally {
      URL.revokeObjectURL(url);
      setSaving(false);
    }
  }
  async function applyAndSave() {
    const path = await createComposite();
    if (path) await onSave(path);
  }
  async function applyAndCopy() {
    const path = await createComposite();
    if (path) await onCopy(path);
  }
  async function applyAndSticker() {
    const document = currentDocument();
    const path = await createComposite();
    if (path) await onSticker(path, {
      sourceImage: document.imagePath,
      canvasWidth: document.width,
      canvasHeight: document.height,
      objects: document.objects,
    });
  }
  const stickerLabel = editingSticker
    ? (language === "en" ? "Update pinned sticker" : "更新置頂貼圖")
    : (language === "en" ? "Pin annotated image" : "套用標註並建立置頂貼圖");
  const shownObjects = useMemo(() => objects, [objects]);
  return (
    <section className="annotation-editor" inert={saving} aria-busy={saving || loading}>
      <div className="annotation-heading">
        <div>
          <span>物件式編輯</span>
          <h2>標註圖片</h2>
        </div>
        <div
          className="editor-action-toolbar"
          role="toolbar"
          aria-label="圖片與專案動作"
        >
          <button
            className="action-icon"
            onClick={loadProject}
            title="開啟 JSON 專案"
            aria-label="開啟 JSON 專案"
          >
            <ActionIcon type="open" />
          </button>
          <button
            className="action-icon"
            onClick={saveProject}
            title="儲存 JSON 專案"
            aria-label="儲存 JSON 專案"
          >
            <ActionIcon type="project" />
          </button>
          <button
            className="action-icon"
            onClick={applyAndCopy}
            disabled={saving || loading}
            title="套用標註並複製圖片"
            aria-label="套用標註並複製圖片"
          >
            <ActionIcon type="copy" />
          </button>
          <button
            className="action-icon primary-action"
            onClick={applyAndSave}
            disabled={saving || loading}
            title="套用標註並另存圖片"
            aria-label="套用標註並另存圖片"
          >
            <ActionIcon type="download" />
          </button>
          <button
            className="action-icon"
            onClick={applyAndSticker}
            disabled={saving || loading}
            title={stickerLabel}
            aria-label={stickerLabel}
          >
            <ActionIcon type="pin" />
          </button>
          <button
            className="action-icon"
            onClick={onClose}
            title="關閉圖片"
            aria-label="關閉圖片"
          >
            <ActionIcon type="close" />
          </button>
        </div>
      </div>
      <div className="annotation-toolbar-wrap">
        <div
          className="annotation-toolbar"
          role="toolbar"
          aria-label="圖片標註工具"
        >
          <div className="tool-group">
            {(Object.keys(labels) as Tool[]).map((t) => (
              <button
                key={t}
                className={tool === t ? "selected icon-tool" : "icon-tool"}
                title={labels[t]}
                aria-label={labels[t]}
                  aria-pressed={tool === t}
                aria-expanded={t === "stamp" ? stampPanelOpen : undefined}
                onClick={() => {
                  setTool(t);
                  setPaletteOpen(false);
                  setStampPanelOpen(t === "stamp" ? !(tool === "stamp" && stampPanelOpen) : false);
                  if (t === "stamp" || t === "magnifier") setSelected(null);
                  if (t === "number" || t === "rounded-number") {
                    setSelected(null);
                  }
                  if (t !== "crop") setCropRect(null);
                }}
              >
                <Icon type={t} />
              </button>
            ))}
          </div>
          <div className="toolbar-divider" />
          {tool !== "number" && tool !== "rounded-number" && !(tool === "stamp" && stampChoice.kind === "number") && <button
            className="current-color"
            style={{ background: color }}
            title="選擇顏色"
            aria-label="選擇顏色"
            aria-expanded={paletteOpen}
            onClick={() => setPaletteOpen((open) => !open)}
          />}
          {tool !== "stamp" && <label className="stroke-control">
            粗細
            <input
              type="range"
              min="1"
              max="32"
              value={strokeWidth}
              onChange={(e) => {
                const n = +e.target.value;
                setStrokeWidth(n);
                if (selected) updateSelected({ strokeWidth: n });
              }}
            />
            <output>{strokeWidth}</output>
          </label>}
          {(tool === "rectangle" ||
            tool === "ellipse" ||
            tool === "line" ||
            tool === "arrow" ||
            selected?.type === "rectangle" ||
            selected?.type === "ellipse" ||
            selected?.type === "line" ||
            selected?.type === "arrow") && (
            <label className="line-style-control" title="線條樣式">
              樣式
              <select
                value={
                  selected && "lineStyle" in selected
                    ? (selected.lineStyle ?? "solid")
                    : lineStyle
                }
                onChange={(event) => {
                  const next = event.target.value as LineStyle;
                  setLineStyle(next);
                  if (selected) updateSelected({ lineStyle: next });
                }}
              >
                <option value="solid">━━━━ 實線</option>
                <option value="dashed">－－－－ 虛線</option>
                <option value="dotted">•••••• 點線</option>
                <option value="dashDot">—·—·— 點劃線</option>
              </select>
            </label>
          )}
          <button
            aria-label="復原"
            title="復原"
            onClick={undo}
            disabled={!undoStack.length || saving || loading}
          >
            ↶
          </button>
          <button
            aria-label="重做"
            title="重做"
            onClick={redo}
            disabled={!redoStack.length || saving || loading}
          >
            ↷
          </button>
          <button
            className="icon-tool delete-object-button"
            aria-label="刪除物件"
            title="刪除物件"
            onClick={removeSelected}
            disabled={!selectedId}
          >
            <ActionIcon type="delete" />
            <span>刪除物件</span>
          </button>
        </div>
        {paletteOpen && (
          <div
            className="floating-color-palette"
            role="group"
            aria-label="標註顏色"
          >
            {colors.map((c) => (
              <button
                key={c}
                className={color === c ? "active" : ""}
                style={{ background: c }}
                aria-label={`顏色 ${c}`}
                onClick={() => {
                  setPaletteOpen(false);
                  if (selected?.type === "number") updateNumberColors(c, selected.labelColor ?? null);
                  else {
                    setColor(c);
                    if (selected) updateSelected({ color: c });
                  }
                }}
              />
            ))}
          </div>
        )}
        {stampPanelOpen && (
          <div className="stamp-panel" role="dialog" aria-label={language === "en" ? "Stamps" : "圖章"}>
            <div className="stamp-section-title">{language === "en" ? "Number stamps" : "數字圖章"}</div>
            <div className="stamp-grid">
              {numberStampColors.map((c, index) => (
                <button
                  key={c}
                  className={stampChoice.kind === "number" && "color" in stampChoice && stampChoice.color === c ? "active" : ""}
                  title={language === "en" ? `Number stamp, color ${index + 1}` : `數字圖章，第 ${index + 1} 色`}
                  aria-label={language === "en" ? `Number stamp, color ${index + 1}` : `數字圖章，第 ${index + 1} 色`}
                  onClick={() => chooseStamp({ kind: "number", color: c })}
                >
                  <svg viewBox="0 0 24 24" aria-hidden="true"><NumberStampPreview color={c} /></svg>
                </button>
              ))}
            </div>
            <div className="stamp-section-title">{language === "en" ? "Cursor stamps" : "游標圖章"}</div>
            <div className="stamp-grid">
              {cursorStamps.map((stamp) => (
                <button
                  key={stamp.id}
                  className={stampChoice.kind === stamp.id ? "active" : ""}
                  title={language === "en" ? stamp.en : stamp.zh}
                  aria-label={language === "en" ? stamp.en : stamp.zh}
                  onClick={() => chooseStamp({ kind: stamp.id })}
                >
                  <svg viewBox="0 0 24 24" aria-hidden="true"><StampGlyph kind={stamp.id} color={color} /></svg>
                </button>
              ))}
            </div>
            <div className="stamp-section-title">{language === "en" ? "General stamps" : "一般圖章"}</div>
            <div className="stamp-grid">
              {generalStamps.map((stamp) => (
                <button
                  key={stamp.id}
                  className={stampChoice.kind === stamp.id ? "active" : ""}
                  title={language === "en" ? stamp.en : stamp.zh}
                  aria-label={language === "en" ? stamp.en : stamp.zh}
                  onClick={() => chooseStamp({ kind: stamp.id })}
                >
                  <svg viewBox="0 0 24 24" aria-hidden="true"><StampGlyph kind={stamp.id} color={color} /></svg>
                </button>
              ))}
            </div>
          </div>
        )}
      </div>
      {tool === "stamp" && (
        <div className="property-bar stamp-property-bar">
          <button
            type="button"
            className="stamp-current"
            aria-expanded={stampPanelOpen}
            onClick={() => setStampPanelOpen((open) => !open)}
          >
            <svg viewBox="0 0 24 24" aria-hidden="true">
              {stampChoice.kind === "number" && "color" in stampChoice
                ? <NumberStampPreview color={stampChoice.color} />
                : <StampGlyph kind={stampChoice.kind} color={color} />}
            </svg>
            {language === "en" ? "Choose stamp" : "選擇圖章"}
          </button>
          <label>
            {language === "en" ? "Size" : "大小"}
            <input
              type="range"
              min="16"
              max="240"
              value={selected?.type === "stamp" || selected?.type === "number" ? selected.size : stampSize}
              onChange={(e) => {
                const n = +e.target.value;
                setStampSize(n);
                if (selected?.type === "stamp" || selected?.type === "number") updateSelected({ size: n });
              }}
            />
            <output>{selected?.type === "stamp" || selected?.type === "number" ? selected.size : stampSize}</output>
          </label>
          <span>{language === "en" ? "Click the picture to place the stamp." : "在圖片上點一下即可放上圖章。"}</span>
        </div>
      )}
      {tool === "magnifier" && (
        <div className="property-bar magnifier-property-bar">
          <span className="property-label">{language === "en" ? "Style" : "樣式"}</span>
          <div className="magnifier-styles" role="group" aria-label={language === "en" ? "Magnifier style" : "放大鏡樣式"}>
            {magnifierStyles.map((style) => {
              const active = (selected?.type === "magnifier" ? selected.style : magnifierStyle) === style.id;
              return (
                <button
                  key={style.id}
                  type="button"
                  className={active ? "active" : undefined}
                  aria-pressed={active}
                  title={language === "en" ? style.en : style.zh}
                  aria-label={language === "en" ? style.en : style.zh}
                  onClick={() => updateMagnifier({ style: style.id })}
                >
                  <MagnifierStyleIcon style={style.id} />
                </button>
              );
            })}
          </div>
          <span className="property-label">{language === "en" ? "Zoom" : "倍率"}</span>
          <div className="magnifier-scales" role="group" aria-label={language === "en" ? "Magnification" : "放大倍率"}>
            {magnifierScales.map((scale) => {
              const active = (selected?.type === "magnifier" ? selected.scale : magnifierScale) === scale;
              return (
                <button
                  key={scale}
                  type="button"
                  className={active ? "active" : undefined}
                  aria-pressed={active}
                  onClick={() => updateMagnifier({ scale })}
                >
                  {formatScale(scale)}
                </button>
              );
            })}
          </div>
          <label>
            <input
              type="checkbox"
              checked={selected?.type === "magnifier" ? selected.badge : magnifierBadge}
              onChange={(e) => updateMagnifier({ badge: e.target.checked })}
            />
            {language === "en" ? "Zoom label" : "倍率標籤"}
          </label>
          <label>
            <input
              type="checkbox"
              checked={selected?.type === "magnifier" ? selected.shadow : magnifierShadow}
              onChange={(e) => updateMagnifier({ shadow: e.target.checked })}
            />
            {language === "en" ? "Shadow" : "陰影"}
          </label>
          <span>
            {language === "en"
              ? "Drag over the area to magnify. Drag the lens to move it; drag the small handles to move the area or resize."
              : "在圖片上框選要放大的地方。拖曳放大圖可移動位置；拖曳小圓點可移動放大範圍或調整大小。"}
          </span>
        </div>
      )}
      {tool === "crop" && (
        <div className="property-bar crop-property-bar" role="status">
          <span>
            {language === "en"
              ? "Drag on the image to choose the new image area."
              : "在圖片上拖曳以選擇新的影像範圍。"}
          </span>
          <button
            className="primary"
            disabled={!cropRect || saving}
            onClick={() => void applyCrop()}
          >
            {language === "en" ? "Apply Crop" : "套用裁切"}
          </button>
          <button
            disabled={!cropRect || saving}
            onClick={() => setCropRect(null)}
          >
            {language === "en" ? "Reset" : "重新選取"}
          </button>
        </div>
      )}
      {(tool === "text" || selected?.type === "text") && (
        <div className="property-bar">
          <label>
            字型
            <select
              value={
                selected?.type === "text" ? selected.fontFamily : fontFamily
              }
              onChange={(e) => {
                setFontFamily(e.target.value);
                if (selected?.type === "text")
                  updateSelected({ fontFamily: e.target.value });
              }}
            >
              {fonts.map((f) => (
                <option key={f}>{f}</option>
              ))}
            </select>
          </label>
          <label>
            大小
            <input
              type="number"
              min="8"
              max="240"
              value={selected?.type === "text" ? selected.fontSize : fontSize}
              onChange={(e) => {
                setFontSize(+e.target.value);
                if (selected?.type === "text")
                  updateSelected({ fontSize: +e.target.value });
              }}
            />
          </label>
          <button
            className={
              (selected?.type === "text" ? selected.bold : bold)
                ? "active text-style"
                : "text-style"
            }
            title="粗體"
            aria-label="粗體"
            onClick={() => {
              const next = !(selected?.type === "text" ? selected.bold : bold);
              setBold(next);
              if (selected?.type === "text") updateSelected({ bold: next });
            }}
          >
            <TextStyleIcon />
          </button>
          <button
            className={
              (selected?.type === "text" ? selected.italic : italic)
                ? "active text-style"
                : "text-style"
            }
            title="斜體"
            aria-label="斜體"
            onClick={() => {
              const next = !(selected?.type === "text"
                ? selected.italic
                : italic);
              setItalic(next);
              if (selected?.type === "text") updateSelected({ italic: next });
            }}
          >
            <TextStyleIcon italic />
          </button>
          <label>
            外框色
            <input
              type="color"
              value={outlineColor}
              onChange={(e) => {
                setOutlineColor(e.target.value);
                if (selected?.type === "text")
                  updateSelected({ outlineColor: e.target.value });
              }}
            />
          </label>
          <label>
            外框
            <input
              type="range"
              min="0"
              max="12"
              value={
                selected?.type === "text" ? selected.outlineWidth : outlineWidth
              }
              onChange={(e) => {
                setOutlineWidth(+e.target.value);
                if (selected?.type === "text")
                  updateSelected({ outlineWidth: +e.target.value });
              }}
            />
          </label>
        </div>
      )}
      {(tool === "number" || tool === "rounded-number" || selected?.type === "number" ||
        (tool === "stamp" && stampChoice.kind === "number")) && (
        <div className="property-bar">
          <label>
            {selected?.type === "number" ? "修改序號" : "下一個序號"}
            <input
              type="number"
              min="0"
              max="9999"
              value={selected?.type === "number" ? selected.number : nextNumber}
              onChange={(e) => {
                const n = +e.target.value;
                setNextNumber(n);
                if (selected?.type === "number") updateSelected({ number: n });
              }}
            />
          </label>
          <label>
            {language === "en" ? "Background" : "背景色"}
            <input
              type="color"
              value={activeNumberBackground}
              onChange={(e) => updateNumberColors(e.target.value, activeNumberLabel)}
            />
          </label>
          <label>
            {language === "en" ? "Text color" : "文字色"}
            <input
              type="color"
              value={activeNumberLabel ?? autoNumberColor(activeNumberBackground)}
              onChange={(e) => updateNumberColors(activeNumberBackground, e.target.value)}
            />
          </label>
          <button
            type="button"
            aria-pressed={activeNumberLabel === null}
            className={activeNumberLabel === null ? "active" : undefined}
            onClick={() => updateNumberColors(activeNumberBackground, null)}
          >
            {language === "en" ? "Automatic text color" : "自動文字色"}
          </button>
        </div>
      )}
      {tool === "mosaic" && (
        <div className="property-bar">
          <label>
            像素大小
            <input
              type="range"
              min="4"
              max="60"
              value={
                selected?.type === "mosaic"
                  ? (selected.blockSize ?? 18)
                  : mosaicBlock
              }
              onChange={(e) => {
                const n = +e.target.value;
                setMosaicBlock(n);
                if (selected?.type === "mosaic")
                  updateSelected({ blockSize: n });
              }}
            />
            <output>
              {selected?.type === "mosaic"
                ? (selected.blockSize ?? 18)
                : mosaicBlock}
            </output>
          </label>
          <span>滑過馬賽克物件並滾動滑鼠滾輪也能調整</span>
        </div>
      )}
      <p className="annotation-help">
        {labels[tool]}工具 · 滑過或選取物件後可用滾輪調整粗細或大小 ·
        箭頭中央節點可調整彎曲 · {isMac ? "⌘Z" : "Ctrl+Z"} 復原
      </p>
      <div className={`autosave-status ${saveState === "error" ? "error" : ""}`} role="status" aria-live="polite">
        {saveState === "saved" ? (language === "en" ? "✓ Saved to history" : "✓ 已儲存至歷史")
          : saveState === "error" ? (language === "en" ? "⚠ Save failed; keep this image open." : "⚠ 保存失敗，請先保留目前圖片。")
          : (language === "en" ? "Saving…" : "儲存中…")}
        {saveError && <span>{saveError}</span>}
        {saveState === "error" && <button onClick={() => void autoSave.flush().catch(() => {})}>{language === "en" ? "Retry" : "重試保存"}</button>}
      </div>
      <div className="annotation-canvas-shell">
        <div
          ref={scrollRef}
          className="annotation-scroll"
          style={{ aspectRatio: `${width}/${height}` }}
        >
        <div
          ref={stageRef}
          className="annotation-stage"
          style={{
            aspectRatio: `${width}/${height}`,
            width: `${Math.max(1, (width * zoom) / 100)}px`,
          }}
        >
          <canvas ref={canvasRef} width={width} height={height} />
          <canvas
            ref={previewRef}
            width={width}
            height={height}
            className="mosaic-preview"
          />
          {!loading && (
            <svg
              ref={svgRef}
              viewBox={`0 0 ${width} ${height}`}
              preserveAspectRatio="none"
              className={`drawing tool-${tool}`}
              onPointerDown={down}
              onPointerMove={motion}
              onPointerUp={up}
              onPointerLeave={() => setHovered(null)}
            >
              {shownObjects.map((o) => {
                const common = {
                  "data-object-id": o.id,
                  "data-object-type": o.type,
                  pointerEvents: tool === "crop" ? ("none" as const) : undefined,
                  onPointerEnter: () => setHovered(o.id),
                  onPointerLeave: () => setHovered(null),
                  onPointerDown: (e: React.PointerEvent<SVGElement>) =>
                    objectDown(e, o),
                };
                if (o.type === "rectangle")
                  return (
                    <rect
                      key={o.id}
                      {...common}
                      x={o.x}
                      y={o.y}
                      width={o.width}
                      height={o.height}
                      fill="none"
                      stroke={o.color}
                      strokeWidth={o.strokeWidth}
                      strokeDasharray={dashArray(o.lineStyle, o.strokeWidth)}
                      strokeLinecap="round"
                    />
                  );
                if (o.type === "ellipse")
                  return (
                    <ellipse
                      key={o.id}
                      {...common}
                      cx={o.x + o.width / 2}
                      cy={o.y + o.height / 2}
                      rx={o.width / 2}
                      ry={o.height / 2}
                      fill="none"
                      stroke={o.color}
                      strokeWidth={o.strokeWidth}
                      strokeDasharray={dashArray(o.lineStyle, o.strokeWidth)}
                      strokeLinecap="round"
                    />
                  );
                if (o.type === "line")
                  return (
                    <line
                      key={o.id}
                      {...common}
                      x1={o.x1}
                      y1={o.y1}
                      x2={o.x2}
                      y2={o.y2}
                      stroke={o.color}
                      strokeWidth={o.strokeWidth}
                      strokeDasharray={dashArray(o.lineStyle, o.strokeWidth)}
                      strokeLinecap="round"
                    />
                  );
                if (o.type === "arrow")
                  return o.lineStyle && o.lineStyle !== "solid" ? (
                    <g key={o.id} {...common}>
                      <path
                        d={`M ${o.x1} ${o.y1} Q ${o.cx} ${o.cy} ${o.x2} ${o.y2}`}
                        fill="none"
                        stroke={o.color}
                        strokeWidth={o.strokeWidth}
                        strokeDasharray={dashArray(o.lineStyle, o.strokeWidth)}
                        strokeLinecap="round"
                      />
                      <polygon points={arrowHeadPolygon(o)} fill={o.color} />
                    </g>
                  ) : (
                    <polygon
                      key={o.id}
                      {...common}
                      points={arrowPolygon(o)}
                      fill={o.color}
                    />
                  );
                if (o.type === "pen")
                  return (
                    <path
                      key={o.id}
                      {...common}
                      d={penPath(o.points)}
                      fill="none"
                      stroke={o.color}
                      strokeWidth={o.strokeWidth}
                      strokeDasharray={dashArray(o.lineStyle, o.strokeWidth)}
                      strokeLinecap="round"
                      strokeLinejoin="round"
                    />
                  );
                if (o.type === "text")
                  return (
                    <g key={o.id} {...common}>
                      <text
                        x={o.x}
                        y={o.y}
                        opacity={editing?.id === o.id ? 0 : 1}
                        transform={
                          o.italic
                            ? `translate(${o.x} ${o.y}) skewX(-12) translate(${-o.x} ${-o.y})`
                            : undefined
                        }
                        fill={o.color}
                        stroke={o.outlineColor}
                        strokeWidth={o.outlineWidth}
                        paintOrder="stroke"
                        fontSize={o.fontSize}
                        fontFamily={o.fontFamily}
                        fontWeight={o.bold ? 700 : 400}
                      >
                        {o.text}
                      </text>
                    </g>
                  );
                if (o.type === "number")
                  return (
                    <g key={o.id} {...common}>
                      <NumberBadge object={o} />
                    </g>
                  );
                if (o.type === "stamp")
                  return (
                    <g key={o.id} {...common}>
                      <rect x={o.x - o.size / 2} y={o.y - o.size / 2} width={o.size} height={o.size} fill="transparent" />
                      <g transform={`translate(${o.x - o.size / 2} ${o.y - o.size / 2}) scale(${o.size / 24})`}>
                        <StampGlyph kind={o.kind} color={o.color} />
                      </g>
                    </g>
                  );
                if (o.type === "magnifier")
                  return (
                    <g key={o.id} {...common}>
                      <MagnifierGraphic
                        object={o}
                        color={o.color}
                        strokeWidth={o.strokeWidth}
                        imageUrl={lensImage}
                        imageWidth={width}
                        imageHeight={height}
                      />
                    </g>
                  );
                return (
                  <rect
                    key={o.id}
                    {...common}
                    x={o.x}
                    y={o.y}
                    width={o.width}
                    height={o.height}
                    fill="transparent"
                  />
                );
              })}
              {hover && (
                <g className="selection-ui">
                  {(() => {
                    const b = visualBounds ?? bounds(hover);
                    return (
                      <rect
                        className="annotation-hover"
                        x={b.x - 4}
                        y={b.y - 4}
                        width={b.width + 8}
                        height={b.height + 8}
                      />
                    );
                  })()}
                  {hover.type === "text" && selectedId === hover.id &&
                    (() => {
                      const frame = visualBounds ?? bounds(hover);
                      return (
                        <rect
                          className="text-move-frame"
                          x={frame.x - 4}
                          y={frame.y - 4}
                          width={frame.width + 8}
                          height={frame.height + 8}
                          onPointerDown={(event) =>
                            textMoveFrameDown(event, hover)
                          }
                        />
                      );
                    })()}
                  {hover.type === "magnifier" && selectedId === hover.id && (() => {
                    const lens = magnifierLensSize(hover);
                    const cx = hover.style === "inplace" ? hover.sx : hover.lx;
                    const cy = hover.style === "inplace" ? hover.sy : hover.ly;
                    const r = Math.max(5, 7 / (zoom / 100));
                    return (
                      <>
                        {hover.style !== "inplace" && (
                          <circle
                            className="control-point magnifier-source-point"
                            cx={hover.sx}
                            cy={hover.sy}
                            r={r}
                            onPointerDown={(e) => magnifierHandleDown(e, hover, "source")}
                          />
                        )}
                        <circle
                          className="control-point magnifier-resize-point"
                          cx={cx + lens.w / 2}
                          cy={cy}
                          r={r}
                          onPointerDown={(e) => magnifierHandleDown(e, hover, "resize")}
                        />
                      </>
                    );
                  })()}
                  {hover.type === "arrow" && (
                    <circle
                      className="control-point curve-point"
                      cx={hover.cx}
                      cy={hover.cy}
                      r="7"
                      onPointerDown={(e) => curveDown(e, hover)}
                    />
                  )}
                  {hover.type === "text" && selectedId === hover.id && !editing &&
                    (() => {
                      const frame = visualBounds ?? bounds(hover);
                      const points = [
                        { corner: "nw" as const, x: frame.x, y: frame.y },
                        { corner: "ne" as const, x: frame.x + frame.width, y: frame.y },
                        { corner: "sw" as const, x: frame.x, y: frame.y + frame.height },
                        {
                          corner: "se" as const,
                          x: frame.x + frame.width,
                          y: frame.y + frame.height,
                        },
                      ];
                      return points.map((point) => (
                        <circle
                          key={point.corner}
                          className={`control-point text-resize-${point.corner}`}
                          cx={point.x}
                          cy={point.y}
                          r="6"
                          onPointerDown={(event) =>
                            textResizeDown(event, hover, point.corner)
                          }
                        />
                      ));
                    })()}
                </g>
              )}
              {draft && tool === "magnifier" && (
                <rect
                  className="magnifier-draft"
                  {...draft}
                  fill="rgba(23, 105, 170, 0.08)"
                  stroke="#1769aa"
                  strokeWidth={Math.max(1, 1.5 / (zoom / 100))}
                  strokeDasharray={`${6 / (zoom / 100)} ${4 / (zoom / 100)}`}
                />
              )}
              {draft && tool === "rectangle" && (
                <rect
                  {...draft}
                  fill="none"
                  stroke={color}
                  strokeWidth={strokeWidth}
                  strokeDasharray={dashArray(lineStyle, strokeWidth)}
                  strokeLinecap="round"
                />
              )}{" "}
              {draft && tool === "ellipse" && (
                <ellipse
                  cx={draft.x + draft.width / 2}
                  cy={draft.y + draft.height / 2}
                  rx={draft.width / 2}
                  ry={draft.height / 2}
                  fill="none"
                  stroke={color}
                  strokeWidth={strokeWidth}
                  strokeDasharray={dashArray(lineStyle, strokeWidth)}
                  strokeLinecap="round"
                />
              )}{" "}
              {start && current && tool === "line" && (
                <line
                  x1={start.x}
                  y1={start.y}
                  x2={current.x}
                  y2={current.y}
                  stroke={color}
                  strokeWidth={strokeWidth}
                  strokeDasharray={dashArray(lineStyle, strokeWidth)}
                  strokeLinecap="round"
                />
              )}{" "}
              {start && current && tool === "arrow" && (
                lineStyle === "solid" ? <polygon
                  points={arrowPolygon({
                    id: "d",
                    type: "arrow",
                    x1: start.x,
                    y1: start.y,
                    x2: current.x,
                    y2: current.y,
                    cx: (start.x + current.x) / 2,
                    cy: (start.y + current.y) / 2,
                    color,
                    strokeWidth,
                  })}
                  fill={color}
                /> : <g>
                  <path d={`M ${start.x} ${start.y} Q ${(start.x + current.x) / 2} ${(start.y + current.y) / 2} ${current.x} ${current.y}`} fill="none" stroke={color} strokeWidth={strokeWidth} strokeDasharray={dashArray(lineStyle, strokeWidth)} strokeLinecap="round" />
                  <polygon points={arrowHeadPolygon({ id: "d", type: "arrow", x1: start.x, y1: start.y, x2: current.x, y2: current.y, cx: (start.x + current.x) / 2, cy: (start.y + current.y) / 2, color, strokeWidth, lineStyle })} fill={color} />
                </g>
              )}{" "}
              {penPoints.length > 1 && (
                <path
                  d={penPath(penPoints)}
                  fill="none"
                  stroke={color}
                  strokeWidth={strokeWidth}
                  strokeLinecap="round"
                />
              )}
              {cropPreview && (
                <g className="crop-overlay">
                  <path
                    d={`M 0 0 H ${width} V ${height} H 0 Z M ${cropPreview.x} ${cropPreview.y} H ${cropPreview.x + cropPreview.width} V ${cropPreview.y + cropPreview.height} H ${cropPreview.x} Z`}
                    fill="rgba(0, 0, 0, 0.55)"
                    fillRule="evenodd"
                  />
                  <rect
                    className="crop-frame"
                    vectorEffect="non-scaling-stroke"
                    x={cropPreview.x}
                    y={cropPreview.y}
                    width={cropPreview.width}
                    height={cropPreview.height}
                  />
                  {[1 / 3, 2 / 3].map((ratio) => (
                    <g key={ratio} className="crop-grid">
                      <line
                        x1={cropPreview.x + cropPreview.width * ratio}
                        y1={cropPreview.y}
                        x2={cropPreview.x + cropPreview.width * ratio}
                        y2={cropPreview.y + cropPreview.height}
                      />
                      <line
                        x1={cropPreview.x}
                        y1={cropPreview.y + cropPreview.height * ratio}
                        x2={cropPreview.x + cropPreview.width}
                        y2={cropPreview.y + cropPreview.height * ratio}
                      />
                    </g>
                  ))}
                  {cropRect &&
                    !draft &&
                    ([
                      ["nw", cropRect.x, cropRect.y],
                      ["n", cropRect.x + cropRect.width / 2, cropRect.y],
                      ["ne", cropRect.x + cropRect.width, cropRect.y],
                      ["e", cropRect.x + cropRect.width, cropRect.y + cropRect.height / 2],
                      ["se", cropRect.x + cropRect.width, cropRect.y + cropRect.height],
                      ["s", cropRect.x + cropRect.width / 2, cropRect.y + cropRect.height],
                      ["sw", cropRect.x, cropRect.y + cropRect.height],
                      ["w", cropRect.x, cropRect.y + cropRect.height / 2],
                    ] as [CropHandle, number, number][]).map(([handle, x, y]) => (
                      <rect
                        key={handle}
                        className={`crop-handle crop-handle-${handle}`}
                        x={x - cropHandleSize / 2}
                        y={y - cropHandleSize / 2}
                        width={cropHandleSize}
                        height={cropHandleSize}
                        vectorEffect="non-scaling-stroke"
                        onPointerDown={(event) => cropHandleDown(event, handle)}
                      />
                    ))}
                </g>
              )}
            </svg>
          )}
          {editing && (
            <input
              ref={inputRef}
              className="inline-text-input"
              style={{
                left: `${(editing.x / width) * 100}%`,
                top: `${(editing.y / height) * 100}%`,
                width: `${editingWidth * stageScale}px`,
                fontFamily,
                fontSize: `${fontSize * stageScale}px`,
                fontWeight: bold ? 700 : 400,
                fontStyle: italic ? "italic" : "normal",
                color,
                caretColor: color,
              }}
              value={editing.value}
              onChange={(e) => changeEditingText(e.target.value)}
              onBlur={commitText}
              onKeyDown={(e) => {
                if (e.key === "Enter") commitText();
                if (e.key === "Escape") cancelText();
              }}
              aria-label="輸入標註文字"
            />
          )}
        </div>
        </div>
        <div className={`zoom-dock${minimapOpen ? "" : " collapsed"}`}>
          {zoomMenuOpen && <div className="zoom-menu"><button onClick={() => setZoom((value) => Math.min(300, value + 10))} disabled={zoom >= 300}>放大 <kbd>Ctrl +</kbd></button><button onClick={() => setZoom((value) => Math.max(25, value - 10))}>縮小 <kbd>Ctrl −</kbd></button><button onClick={() => setZoom(100)}>縮放至 100%</button><button onClick={fitZoomToEditor}>縮放至適合大小</button></div>}
          <div className="zoom-control" role="group" aria-label="圖片縮放控制">
            <button onClick={() => setZoom((value) => Math.max(25, value - 10))} title="縮小圖片">−</button>
            <button className="zoom-value" onClick={() => setZoomMenuOpen((open) => !open)} aria-expanded={zoomMenuOpen}><output aria-live="polite">{zoom}%</output></button>
            <button onClick={() => setZoom((value) => Math.min(300, value + 10))} disabled={zoom >= 300} title={zoom >= 300 ? "已達最大縮放比例" : "放大圖片"}>＋</button>
            <button onClick={() => setMinimapOpen((open) => !open)} title={minimapOpen ? "收合縮圖導航" : "展開縮圖導航"} aria-expanded={minimapOpen}>{minimapOpen ? "«" : "»"}</button>
          </div>
          {minimapOpen && <div
            className="zoom-minimap"
            style={{ width: `${minimapWidth}px`, height: `${minimapHeight}px` }}
            role="application"
            aria-label="圖片縮圖導航，可點選或拖曳移動畫面"
            onPointerDown={(event) => {
              event.currentTarget.setPointerCapture(event.pointerId);
              panFromNavigator(event);
            }}
            onPointerMove={(event) => {
              if (event.buttons === 1) panFromNavigator(event);
            }}
          >
            <canvas ref={minimapRef} width={width} height={height} />
            <span
              className="zoom-minimap-viewport"
              style={{
                left: `${viewport.x}%`,
                top: `${viewport.y}%`,
                width: `${viewport.width}%`,
                height: `${viewport.height}%`,
              }}
            />
          </div>}
        </div>
      </div>
    </section>
  );
}
