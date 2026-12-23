const DAYS = 14;

export const mockTimeSeries = Array.from({ length: DAYS }, (_, index) => {
  const day = String(index + 1).padStart(2, '0');

  return {
    label: `2025-06-${day}`,
    successCount: 40 + ((index * 7) % 25),
    failedCount: 5 + ((index * 3) % 12),
    otherCount: 2 + (index % 5),
    durationStatistics: {
      p50: 300 + ((index * 41) % 180),
      p95: 900 + ((index * 97) % 600),
    },
  };
});

export const mockAggregate = {
  count: '812',
  successCount: '640',
  failedCount: '120',
  durationStatistics: { p50: 372, p95: 1260 },
};
