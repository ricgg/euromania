import type { ChartDrawing } from "@/lib/chart-drawings/types";
import type { ValueReading } from "@/lib/daily-bars";

/** What the app hands the page: see `lib/full_chart_page.dart`. */
export interface ChartInput {
  title: string;
  /** Oldest first, at most one a day, at UTC midnight; the last is today. */
  points: ValueReading[];
  drawings: ChartDrawing[];
  /** The range it opens with, by its name in `RANGES`. */
  range: string;
  theme: "light" | "dark";
  lang: "es" | "en";
}

declare global {
  interface Window {
    /** Messages to the app, as JSON text. */
    Host?: { postMessage(message: string): void };
    /** The app calls it once the page says it is ready. */
    startChart?: (input: ChartInput) => void;
    /** The phone's back gesture: true when the page used it to put something away. */
    onHostBack?: () => boolean;
  }
}

const send = (message: object) => window.Host?.postMessage(JSON.stringify(message));
export const saveDrawings = (drawings: ChartDrawing[]) => send({ type: "drawings", drawings });
export const closeChart = () => send({ type: "close" });
/** Tells the app the page is up; it answers through `startChart`. */
export const ready = () => send({ type: "ready" });

export const DEMO: ChartInput = {
  title: "Demo",
  range: "MAX",
  theme: "dark",
  lang: "es",
  drawings: [],
  points: Array.from({ length: 60 }, (_, i) => ({ time: 1767225600 + i * 5 * 86400, face: 2 * (i + 1), value: Math.round(2 * (i + 1) * (1.4 + i / 40) * 100) / 100 })),
};
