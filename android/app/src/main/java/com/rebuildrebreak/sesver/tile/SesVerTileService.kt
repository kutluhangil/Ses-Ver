package com.rebuildrebreak.sesver.tile

import android.app.PendingIntent
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.rebuildrebreak.sesver.service.BeaconForegroundService

import com.rebuildrebreak.sesver.ui.MainActivity
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class SesVerTileService : TileService() {
    private val scope = MainScope()
    private var observer: Job? = null

    override fun onStartListening() {
        super.onStartListening()
        observer?.cancel()
        observer = scope.launch {
            BeaconForegroundService.status.collect { updateTileState() }
        }
    }

    override fun onStopListening() {
        observer?.cancel()
        super.onStopListening()
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    override fun onClick() {
        super.onClick()
        val isRunning = BeaconForegroundService.status.value.running
        if (isRunning) {
            val launch = Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startActivityAndCollapse(PendingIntent.getActivity(this, 0, launch, PendingIntent.FLAG_IMMUTABLE))
            } else {
                // API 26–33 yalnız Intent aşırı yüklemesini destekler.
                @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
                startActivityAndCollapse(launch)
            }
        } else {
            BeaconForegroundService.startService(this)
        }
    }

    private fun updateTileState() {
        val tile = qsTile ?: return
        val isRunning = BeaconForegroundService.status.value.running

        tile.state = if (isRunning) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = if (isRunning) "Ses Ver: Açık" else "Ses Ver"
        tile.icon = Icon.createWithResource(this, android.R.drawable.ic_lock_silent_mode_off)
        tile.updateTile()
    }
}
