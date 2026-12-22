package com.rebuildrebreak.sesver.core

import kotlin.random.Random

/** Tüm süreler aynı monotonik saatten gelir. */
class BeaconSession(startMs: Long, random: Random = Random.Default) {
    val schedule = ScheduleEngine(startMs)
    private val id = random.nextInt(1, 0xFFF)
    @Volatile var lastTouchMs: Long? = null

    fun frame(nowMs: Long, batteryPercent: Int): PayloadV1 {
        val minutes = lastTouchMs?.takeIf { it <= nowMs }?.let { (nowMs - it) / 60_000 }
        val age = if (minutes == null) 15 else thresholds.count { minutes >= it }
        // v1'de bilinmeyen pil kodu yok. Ölçüm yoksa düşük pil kabul et.
        val battery = if (batteryPercent in 0..100) minOf(3, batteryPercent / 25) else 0
        return PayloadV1(id = id, lifeAge = age, battery = battery)
    }

    private companion object {
        val thresholds = intArrayOf(1, 2, 5, 10, 20, 30, 60, 120, 240, 480, 720, 1440, 2160, 2880)
    }
}
