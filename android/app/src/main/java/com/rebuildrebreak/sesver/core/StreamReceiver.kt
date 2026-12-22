package com.rebuildrebreak.sesver.core

import kotlin.math.abs
import kotlin.math.sqrt

/** Tek iş parçacığında, sürekli 48 kHz mono PCM akışı için. Kesintide yeni alıcı kullan. */
class StreamReceiver {
    data class Detection(val payload: PayloadV1, val verified: Boolean)

    private val spec = SignalSpec.V1
    private val up = FrameEncoder.generateUpChirp(spec, 1f)
    private val down = FrameEncoder.generateDownChirp(spec, 1f)
    private val symbols = Array(spec.alphabet) { FrameEncoder.generateCSSSymbol(it, spec, 1f) }
    private val pcm = FloatArray(spec.frameLen + 4096)
    private var size = 0
    private var consumed = 0L
    private data class Track(val start: Long, val verified: Boolean)
    private val tracks = mutableMapOf<Int, Track>()
    private var previousId: Int? = null

    fun accept(input: FloatArray, count: Int = input.size): List<Detection> {
        require(count in 0..input.size)
        if ((0 until count).any { !input[it].isFinite() }) {
            size = 0
            consumed = 0
            tracks.clear()
            previousId = null
            return emptyList()
        }
        val detections = mutableListOf<Detection>()
        var cursor = 0
        while (cursor < count) {
            val take = minOf(count - cursor, pcm.size - size)
            input.copyInto(pcm, size, cursor, cursor + take)
            cursor += take
            size += take
            var offset = 0
            val limit = size - spec.frameLen
            while (offset <= limit) {
                // shortcut: Eşikler sentetik akış içindir, saha verisiyle kalibre edilecek.
                if (match(up, offset, 6) < 0.45f) {
                    offset += 4
                    continue
                }
                val peak = (offset..offset + 24).maxBy { match(up, it) }
                if (peak > limit) break
                val payload = decode(peak)
                if (payload == null) {
                    offset += 4
                    continue
                }
                val start = consumed + peak
                val previous = tracks[payload.id]
                val delta = previous?.let { start - it.start }
                // 8,6 sn altındaki yankı veya tekrar doğrulamaya katılmaz.
                if (delta == null || delta >= spec.sampleRate * 8.6) {
                    val verified = delta != null && delta <= spec.sampleRate * 210 &&
                        (previousId == payload.id || previous.verified)
                    detections.add(Detection(payload, verified))
                    tracks[payload.id] = Track(start, verified)
                    previousId = payload.id
                }
                offset = peak + spec.frameLen
            }
            if (offset > 0) {
                pcm.copyInto(pcm, 0, offset, size)
                size -= offset
                consumed += offset
            }
        }
        return detections
    }

    private fun decode(start: Int): PayloadV1? {
        val (_, second, third) = spec.upStarts
        if (match(up, start) < 0.5f || match(up, start + second) < 0.5f ||
            match(up, start + third) < 0.5f || match(down, start + spec.downStart) < 0.5f
        ) return null
        val word = IntArray(spec.nSymbols)
        for (i in word.indices) {
            val position = start + spec.symbolStart(i)
            val best = symbols.indices.maxBy { match(symbols[it], position) }
            if (match(symbols[best], position) < 0.35f) return null
            word[i] = GrayCode.encode(best)
        }
        val result = RS16.decode(word, tMax = 1)
        if (!result.ok) return null
        val data = result.corrected
        val id = (data[0] shl 8) or (data[1] shl 4) or data[2]
        if (id !in 1..0xFFE) return null
        return PayloadV1.fromNibbles(data)
    }

    private fun match(template: FloatArray, start: Int, step: Int = 1): Float {
        var dot = 0f
        var power = 0f
        var reference = 0f
        for (i in template.indices step step) {
            val sample = pcm[start + i]
            dot += sample * template[i]
            power += sample * sample
            reference += template[i] * template[i]
        }
        if (power <= 0f || !power.isFinite()) return 0f
        return abs(dot) / sqrt(power) / sqrt(reference)
    }
}
