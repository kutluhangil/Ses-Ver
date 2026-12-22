package com.rebuildrebreak.sesver.service

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.AudioDeviceInfo
import android.media.AudioManager
import com.rebuildrebreak.sesver.core.FrameEncoder
import com.rebuildrebreak.sesver.core.PayloadV1
import com.rebuildrebreak.sesver.core.SignalSpec

/**
 * 48 kHz mono Float AudioTrack sentez ve çalma motoru.
 */
class AudioPlaybackEngine(private val spec: SignalSpec = SignalSpec.V1) {

    private var audioTrack: AudioTrack? = null

    fun initAudioTrack() {
        val bufferSize = spec.frameLen * 4 // Float (4 byte)
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val format = AudioFormat.Builder()
            .setSampleRate(spec.sampleRate.toInt())
            .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()

        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(format)
            .setBufferSizeInBytes(bufferSize)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

        audioTrack?.play()
    }

    fun playFrame(payload: PayloadV1, gain: Float = 1.0f) {
        val samples = FrameEncoder.encode(payload, spec, gain)
        audioTrack?.let { track ->
            if (track.playState != AudioTrack.PLAYSTATE_PLAYING) {
                track.play()
            }
            check(track.write(samples, 0, samples.size, AudioTrack.WRITE_BLOCKING) == samples.size)
        }
    }

    fun outputStatus(manager: AudioManager?): BeaconStatus = try {
        outputStatus(audioTrack?.routedDevice?.type, manager?.getStreamVolume(AudioManager.STREAM_ALARM))
    } catch (_: RuntimeException) {
        BeaconStatus.CHECK_OUTPUT
    }

    fun stop() {
        try {
            audioTrack?.stop()
        } catch (_: IllegalStateException) {
            // Başlatılamayan çıkış da serbest bırakılmalı.
        } finally {
            audioTrack?.release()
            audioTrack = null
        }
    }
}

enum class BeaconStatus(val running: Boolean) {
    STOPPED(false), FAILED(false), CHECK_OUTPUT(true), ACTIVE(true)
}

internal fun outputStatus(device: Int?, alarmVolume: Int?): BeaconStatus =
    if (device == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER && alarmVolume != null && alarmVolume > 0) {
        BeaconStatus.ACTIVE
    } else {
        BeaconStatus.CHECK_OUTPUT
    }
