import { hitTest, measureStats } from "@/lib/chart-drawings/geometry";

const opts = { handleRadius: 22, lineTolerance: 12 };

describe("rectangle", () => {
  const points = [
    { x: 50, y: 50 },
    { x: 150, y: 120 },
  ];

  it("is hit anywhere inside, and by its corners", () => {
    expect(hitTest("rectangle", points, { x: 100, y: 90 }, opts)).toEqual({ part: "body" });
    expect(hitTest("rectangle", points, { x: 148, y: 118 }, opts)).toEqual({ part: "handle", index: 1 });
    expect(hitTest("rectangle", points, { x: 220, y: 90 }, opts)).toBeNull();
  });
});

describe("measureStats", () => {
  it("measures the price change, its percent and the days between two points", () => {
    const day = 86400;
    expect(
      measureStats(
        { time: 10 * day, price: 80 },
        { time: 24 * day, price: 100 }
      )
    ).toEqual({ change: 20, percent: 25, days: 14 });
  });

  it("has no percent from a zero price", () => {
    expect(measureStats({ time: 0, price: 0 }, { time: 86400, price: 5 })).toEqual({ change: 5, percent: null, days: 1 });
  });
});
