package io.github.yeongseon.openroadeye_mobile

/**
 * Fixed-size rolling window over the most recent analyzer callbacks.
 *
 * Holds at most [capacity] pairs of (callback start time, callback processing
 * duration), both from a monotonic clock. Memory never grows. Written from the
 * analysis thread, read from the main thread, so access is synchronized.
 *
 * What it measures (and does not):
 *  - fps: callbacks delivered to the analyzer per second over the window span,
 *    i.e. (samples - 1) / (newest start - oldest start). It is the rate at
 *    which CameraX handed frames to the analyzer, not a camera receive rate.
 *  - latency: time spent inside the analyzer callback body only. It is NOT
 *    capture-to-result, NOT end-to-end and NOT model latency.
 *  - CameraX exposes no public count of frames dropped by
 *    STRATEGY_KEEP_ONLY_LATEST, so nothing here claims one.
 */
class AnalyzerStats(private val capacity: Int = DEFAULT_CAPACITY) {
    private val lock = Any()
    private val starts = LongArray(capacity)
    private val durations = LongArray(capacity)
    private var next = 0
    private var size = 0

    init {
        require(capacity >= 2) { "capacity must be >= 2" }
    }

    fun record(startNanos: Long, durationNanos: Long) {
        synchronized(lock) {
            starts[next] = startNanos
            durations[next] = durationNanos.coerceAtLeast(0)
            next = (next + 1) % capacity
            if (size < capacity) size++
        }
    }

    fun reset() {
        synchronized(lock) {
            next = 0
            size = 0
        }
    }

    /** Entries are omitted (not zero) when not computable. */
    fun snapshot(): Map<String, Any> {
        synchronized(lock) {
            val out = HashMap<String, Any>()
            out["latencySamples"] = size
            if (size == 0) return out
            var sum = 0L
            var max = 0L
            for (i in 0 until size) {
                sum += durations[i]
                if (durations[i] > max) max = durations[i]
            }
            val newest = (next - 1 + capacity) % capacity
            out["callbackLastMs"] = durations[newest] / NANOS_PER_MS
            out["callbackMeanMs"] = sum.toDouble() / size / NANOS_PER_MS
            out["callbackMaxMs"] = max / NANOS_PER_MS
            val ordered = durations.copyOf(size).apply { sort() }
            out["callbackP50Ms"] = ordered[(size * 50 + 99) / 100 - 1] / NANOS_PER_MS
            out["callbackP95Ms"] = ordered[(size * 95 + 99) / 100 - 1] / NANOS_PER_MS
            if (size >= 2) {
                val oldest = if (size < capacity) 0 else next
                val span = starts[newest] - starts[oldest]
                if (span > 0) {
                    out["analysisFps"] = (size - 1) * NANOS_PER_S / span
                }
            }
            return out
        }
    }

    companion object {
        const val DEFAULT_CAPACITY = 32
        private const val NANOS_PER_MS = 1_000_000.0
        private const val NANOS_PER_S = 1_000_000_000.0
    }
}
