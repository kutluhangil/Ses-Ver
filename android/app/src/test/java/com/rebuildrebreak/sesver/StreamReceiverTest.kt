package com.rebuildrebreak.sesver

import com.rebuildrebreak.sesver.core.*
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class StreamReceiverTest {
    private val payload = PayloadV1(0xABC)
    private val frame = FrameEncoder.encode(payload)

    @Test fun splitFrameAndIndependentConfirmation() {
        val receiver = StreamReceiver()
        val data = FloatArray(173) + frame
        val found = data.indices.step(731).flatMap {
            receiver.accept(data.copyOfRange(it, minOf(data.size, it + 731)))
        }
        assertEquals(listOf(StreamReceiver.Detection(payload, false)), found)
        assertTrue(receiver.accept(frame).isEmpty())
        assertTrue(receiver.accept(FloatArray(480_000 - 2 * frame.size)).isEmpty())
        val updated = payload.copy(lifeAge = 0)
        assertEquals(StreamReceiver.Detection(updated, true), receiver.accept(FrameEncoder.encode(updated)).single())
        assertTrue(!receiver.accept(FrameEncoder.encode(PayloadV1(2))).single().verified)
        assertTrue(receiver.accept(frame).isEmpty())
    }

    @Test fun separateIdsAndReset() {
        val receiver = StreamReceiver()
        val frames = (1..3).map { FrameEncoder.encode(PayloadV1(it)) }
        for (f in frames) assertTrue(!receiver.accept(f).single().verified)
        receiver.accept(FloatArray(480_000 - 3 * frame.size))
        for (f in frames) assertTrue(!receiver.accept(f).single().verified)
        receiver.accept(floatArrayOf(Float.NaN))
        assertTrue(!receiver.accept(frames.first()).single().verified)
    }

    @Test fun onlyConsecutiveFramesCanEstablishVerification() {
        val receiver = StreamReceiver()
        val other = FrameEncoder.encode(PayloadV1(2))
        val gap = FloatArray(480_000 - frame.size)
        fun verified(samples: FloatArray): Boolean {
            val result = receiver.accept(samples).single()
            assertTrue(receiver.accept(gap).isEmpty())
            return result.verified
        }
        assertTrue(!verified(frame))
        assertTrue(!verified(other))
        assertTrue(!verified(frame))
        assertTrue(verified(frame))
        assertTrue(!verified(other))
        assertTrue(verified(frame))
        receiver.accept(floatArrayOf(Float.NaN))
        assertTrue(!verified(frame))
    }

    @Test fun staleFrameDoesNotConfirm() {
        val receiver = StreamReceiver()
        assertTrue(!receiver.accept(frame).single().verified)
        receiver.accept(FloatArray(480_000 - frame.size))
        assertTrue(receiver.accept(frame).single().verified)
        val silence = FloatArray(48_000)
        repeat(210) { assertTrue(receiver.accept(silence).isEmpty()) }
        assertTrue(!receiver.accept(frame).single().verified)
    }

    @Test fun invalidAudio() {
        val receiver = StreamReceiver()
        val random = Random(81)
        assertTrue(receiver.accept(FloatArray(96_000) { random.nextFloat() - 0.5f }).isEmpty())
        assertTrue(receiver.accept(FloatArray(48_000)).isEmpty())
        val broken = frame.copyOf()
        broken.fill(Float.NaN, 0, SignalSpec.V1.nPre)
        assertTrue(receiver.accept(broken).isEmpty())
        assertTrue(receiver.accept(frame, frame.size / 2).isEmpty())
    }

    @Test fun reservedIds() {
        val spec = SignalSpec.V1
        for (nibble in listOf(0, 15)) {
            val reserved = frame.copyOf()
            RS16.encode(intArrayOf(nibble, nibble, nibble, 0, 0, 0)).forEachIndexed { i, n ->
                FrameEncoder.generateCSSSymbol(GrayCode.decode(n), spec, 1f)
                    .copyInto(reserved, spec.symbolStart(i))
            }
            assertTrue(StreamReceiver().accept(reserved).isEmpty())
        }
    }
}
