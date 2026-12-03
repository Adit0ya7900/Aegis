/** In-memory sliding-window limiter (single-process deployment). */
function createRateLimiter({ windowMs = 60_000, max, now = Date.now }) {
  const hits = new Map();
  return {
    take(key) {
      const t = now();
      const recent = (hits.get(key) || []).filter((ts) => t - ts < windowMs);
      if (recent.length >= max) {
        hits.set(key, recent);
        return false;
      }
      recent.push(t);
      hits.set(key, recent);
      return true;
    },
    reset() {
      hits.clear();
    },
  };
}

module.exports = { createRateLimiter };
