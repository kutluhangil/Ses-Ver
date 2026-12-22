package com.rebuildrebreak.sesver

import com.rebuildrebreak.sesver.core.BeaconSession
import com.rebuildrebreak.sesver.ui.shouldStop
import android.media.AudioDeviceInfo
import com.rebuildrebreak.sesver.service.BeaconStatus
import com.rebuildrebreak.sesver.service.outputStatus
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BeaconSessionTest {
    @Test fun outputWarning() {
        val speaker = AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
        assertEquals(BeaconStatus.ACTIVE, outputStatus(speaker, 1))
        assertEquals(BeaconStatus.CHECK_OUTPUT, outputStatus(speaker, 0))
        assertEquals(BeaconStatus.CHECK_OUTPUT, outputStatus(speaker, null))
        assertEquals(BeaconStatus.CHECK_OUTPUT, outputStatus(null, 5))
        assertEquals(BeaconStatus.CHECK_OUTPUT, outputStatus(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, 5))
    }

    @Test fun holdToStop() {
        assertTrue(!shouldStop(2_999L, false))
        assertTrue(shouldStop(3_000L, false))
        assertTrue(!shouldStop(3_001L, true))
    }

    @Test fun identityAndTouch() {
        val random = Random(42)
        val sessions = List(10) { BeaconSession(0, random) }
        val ids = sessions.map { it.frame(0, 100).id }
        assertTrue(ids.all { it in 1..0xFFE })
        assertTrue(ids.distinct().size > 1)
        val session = sessions.first()
        assertEquals(15, session.frame(0, 50).lifeAge)
        session.lastTouchMs = 100L
        assertEquals(15, session.frame(99, 50).lifeAge)
        listOf(1, 2, 5, 10, 20, 30, 60, 120, 240, 480, 720, 1440, 2160, 2880).forEachIndexed { i, min ->
            val boundary = 100L + min * 60_000L
            assertEquals(i, session.frame(boundary - 1, 50).lifeAge)
            assertEquals(i + 1, session.frame(boundary, 50).lifeAge)
            assertEquals(ids.first(), session.frame(boundary, 50).id)
        }
    }

    @Test fun batteryAndTiming() {
        val session = BeaconSession(500)
        for (percent in 0..100) {
            assertEquals(minOf(3, percent / 25), session.frame(500, percent).battery)
        }
        assertEquals(0, session.frame(500, Int.MIN_VALUE).battery)
        for ((hour, seconds) in listOf(0 to 10, 6 to 20, 24 to 45, 72 to 90)) {
            val now = 500 + hour * 3_600_000L
            assertEquals(seconds.toDouble(), session.schedule.baseInterval(now, 20.0), 0.0)
            assertEquals(seconds * 2.0, session.schedule.baseInterval(now, 19.0), 0.0)
        }
    }
}
