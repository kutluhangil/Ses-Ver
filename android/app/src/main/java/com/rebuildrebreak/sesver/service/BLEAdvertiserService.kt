package com.rebuildrebreak.sesver.service

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.Context
import android.os.ParcelUuid
import com.rebuildrebreak.sesver.core.PayloadV1
import java.util.UUID

/**
 * SignalSpec v1 BLE yayın yöneticisi (docs/contracts/signal-v1.md §7).
 * UUID: A6E00001-5E50-4E10-9E10-5E5056455201.
 */
class BLEAdvertiserService(private val context: Context) {

    companion object {
        val SERVICE_UUID: UUID = UUID.fromString("A6E00001-5E50-4E10-9E10-5E5056455201")
        const val MANUFACTURER_ID = 0xFFFF
    }

    private var advertiser: BluetoothLeAdvertiser? = null
    private var current: PayloadV1? = null
    private var callback: AdvertiseCallback? = null

    fun startAdvertising(payload: PayloadV1) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            (context.checkSelfPermission(Manifest.permission.BLUETOOTH_ADVERTISE) != PackageManager.PERMISSION_GRANTED ||
                context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED)
        ) {
            stopAdvertising()
            return
        }
        try {
            val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter
            if (adapter == null || !adapter.isEnabled) {
                stopAdvertising()
                return
            }
            if (current == payload) return
            stopAdvertising()
            advertiser = adapter.bluetoothLeAdvertiser ?: return
            val request = object : AdvertiseCallback() {
                override fun onStartFailure(errorCode: Int) {
                    if (callback === this) current = null
                }
            }
            callback = request
            advertiser?.startAdvertising(settings, data(payload), request)
            current = payload
        } catch (_: RuntimeException) {
            stopAdvertising()
        }
    }

    private val settings = AdvertiseSettings.Builder()
        .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_POWER)
        .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_HIGH)
        .setConnectable(false)
        .setTimeout(0)
        .build()

    private fun data(payload: PayloadV1): AdvertiseData {
        val manufacturerData = byteArrayOf(
            ((payload.id shr 8) and 0xFF).toByte(),
            (payload.id and 0xFF).toByte(),
            ((payload.lifeAge shl 4) or (payload.battery and 0xF)).toByte()
        )

        return AdvertiseData.Builder()
            .addServiceUuid(ParcelUuid(SERVICE_UUID))
            .addManufacturerData(MANUFACTURER_ID, manufacturerData)
            .setIncludeDeviceName(false)
            .build()
    }

    fun stopAdvertising() {
        try {
            callback?.let { advertiser?.stopAdvertising(it) }
        } catch (_: SecurityException) {
            // İzin yayın sırasında geri alınmış olabilir.
        } catch (_: IllegalStateException) {
            // Bluetooth kapanmış olabilir.
        }
        callback = null
        current = null
        advertiser = null
    }
}
