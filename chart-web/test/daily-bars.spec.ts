import { dailyBars, movingAverage } from "@/lib/daily-bars";

const DAY = 86400;

describe("dailyBars", () => {
  it("holds the value on the days nothing changed", () => {
    const bars = dailyBars([
      { time: 0, value: 80, face: 2 },
      { time: 3 * DAY, value: 84, face: 4 },
    ]);
    expect(bars.map((b) => [b.time / DAY, b.value, b.face, b.changed])).toEqual([[0, 80, 2, true], [1, 80, 2, false], [2, 80, 2, false], [3, 84, 4, true]]);
  });

  it("handles none and one", () => {
    expect(dailyBars([])).toEqual([]);
    expect(dailyBars([{ time: DAY, value: 3, face: 2 }])).toEqual([{ time: DAY, value: 3, face: 2, changed: true }]);
  });
});

describe("movingAverage", () => {
  it("averages the days of the window, or those there are", () => {
    const bars = [1, 2, 3, 4, 9].map((value, i) => ({ time: i * DAY, value }));
    expect(movingAverage(bars, 3).map((b) => b.value)).toEqual([1, 1.5, 2, 3, 16 / 3]);
    expect(movingAverage([], 3)).toEqual([]);
  });
});
