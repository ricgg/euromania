const DAY = 86400;

export interface Reading {
  time: number;
  value: number;
}

/** What the collection was worth from a day on, and its face value: 2 euros a coin. */
export interface ValueReading extends Reading {
  face: number;
}

/** `changed` is false on a day nothing happened: it is worth what it was the day before. */
export interface DailyBar extends ValueReading {
  changed: boolean;
}

/**
 * One bar per day from the first reading to the last. The chart spaces bars evenly, so without
 * the days in between a month's gap would look like one day.
 */
export function dailyBars(readings: readonly ValueReading[]): DailyBar[] {
  const bars: DailyBar[] = [];
  for (const [i, reading] of readings.entries()) {
    const previous = readings[i - 1];
    if (previous) {
      for (let time = previous.time + DAY; time < reading.time; time += DAY) bars.push({ ...previous, time, changed: false });
    }
    bars.push({ ...reading, changed: true });
  }
  return bars;
}

/** The mean of the value over the `days` up to each bar, or over those there are. */
export function movingAverage(bars: readonly Reading[], days: number): Reading[] {
  let sum = 0;
  return bars.map((bar, i) => {
    sum += bar.value - (i >= days ? bars[i - days].value : 0);
    return { time: bar.time, value: sum / Math.min(i + 1, days) };
  });
}
