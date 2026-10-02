package com.uad.fitcloud_flutter

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.topstep.fitcloud.sdk.v2.FcSDK
import com.topstep.fitcloud.sdk.v2.features.FcBuiltInFeatures
import com.topstep.fitcloud.sdk.v2.model.data.FcHealthDataType
import com.topstep.wearkit.base.ProcessLifecycleObserver
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.reactivex.rxjava3.android.schedulers.AndroidSchedulers
import io.reactivex.rxjava3.core.Observable
import io.reactivex.rxjava3.disposables.CompositeDisposable
import io.reactivex.rxjava3.disposables.Disposable
import io.reactivex.rxjava3.plugins.RxJavaPlugins
import timber.log.Timber
import java.util.concurrent.TimeUnit

/**
 * Jembatan antara Flutter dan SDK FitCloud.
 *
 * Perintah (pindai, sambung, putus, mulai/henti pengukuran) lewat
 * MethodChannel. Aliran data (hasil pindai, status sambungan, detak jantung)
 * lewat EventChannel terpisah agar tidak saling mengganggu.
 *
 * Nama paket SDK diambil dari isi AAR 3.0.2.4, bukan dari wiki vendor yang
 * masih memakai penamaan lama.
 */
class FitCloudBridge(
    private val application: Application,
    private val activityProvider: () -> Activity?,
    messenger: BinaryMessenger,
) {
    companion object {
        private const val METHOD_CHANNEL = "fitcloud/method"
        private const val SCAN_CHANNEL = "fitcloud/scan"
        private const val STATE_CHANNEL = "fitcloud/state"
        private const val HEART_RATE_CHANNEL = "fitcloud/heart_rate"
    }

    private val sdk: FcSDK by lazy {
        FcSDK.Builder(application, AlwaysForegroundObserver)
            .setBuiltInFeatures(FcBuiltInFeatures())
            .build()
    }

    private val disposables = CompositeDisposable()
    private var scanDisposable: Disposable? = null
    private var heartRateDisposable: Disposable? = null

    private var scanSink: EventChannel.EventSink? = null
    private var stateSink: EventChannel.EventSink? = null
    private var heartRateSink: EventChannel.EventSink? = null

    init {
        Timber.plant(Timber.DebugTree())

        // Operasi BLE yang dibatalkan di tengah jalan melempar
        // UndeliverableException. Tanpa handler ini proses akan mati pada
        // kondisi yang sebenarnya wajar.
        RxJavaPlugins.setErrorHandler { throwable ->
            Timber.w(throwable, "RxJava undeliverable")
        }

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermissions" -> result.success(hasPermissions())
                "requestPermissions" -> {
                    val activity = activityProvider()
                    if (activity == null) {
                        result.error("NO_ACTIVITY", "Activity tidak tersedia", null)
                    } else {
                        ActivityCompat.requestPermissions(activity, requiredPermissions(), 1001)
                        result.success(null)
                    }
                }
                "startScan" -> {
                    startScan(call.argument<Int>("seconds") ?: 20)
                    result.success(null)
                }
                "stopScan" -> {
                    scanDisposable?.dispose()
                    scanDisposable = null
                    result.success(null)
                }
                "connect" -> {
                    val address = call.argument<String>("address")
                    val userId = call.argument<String>("userId")
                    val bind = call.argument<Boolean>("bind") ?: false
                    if (address == null || userId == null) {
                        result.error("ARG", "address dan userId wajib diisi", null)
                    } else {
                        connect(address, userId, bind)
                        result.success(null)
                    }
                }
                "disconnect" -> {
                    stopHeartRate()
                    sdk.connector.disconnect()
                    result.success(null)
                }
                "startHeartRate" -> {
                    startHeartRate()
                    result.success(null)
                }
                "stopHeartRate" -> {
                    stopHeartRate()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, SCAN_CHANNEL).setStreamHandler(
            handler({ scanSink = it }, { scanSink = null })
        )
        EventChannel(messenger, STATE_CHANNEL).setStreamHandler(
            handler({ stateSink = it; observeState() }, { stateSink = null })
        )
        EventChannel(messenger, HEART_RATE_CHANNEL).setStreamHandler(
            handler({ heartRateSink = it }, { heartRateSink = null })
        )
    }

    private fun handler(
        onListen: (EventChannel.EventSink?) -> Unit,
        onCancel: () -> Unit,
    ) = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) = onListen(events)
        override fun onCancel(arguments: Any?) = onCancel()
    }

    /**
     * Android 12+ memakai BLUETOOTH_SCAN/CONNECT; versi sebelumnya menuntut
     * izin lokasi untuk memindai BLE.
     */
    private fun requiredPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
    }

    private fun hasPermissions(): Boolean = requiredPermissions().all {
        ContextCompat.checkSelfPermission(application, it) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun startScan(seconds: Int) {
        scanDisposable?.dispose()
        scanDisposable = sdk.scanner
            .scan(seconds.toLong(), TimeUnit.SECONDS, false, true)
            .observeOn(AndroidSchedulers.mainThread())
            .subscribe(
                { r ->
                    scanSink?.success(
                        mapOf(
                            "name" to (r.name ?: ""),
                            "address" to r.address,
                            "rssi" to r.rssi,
                        )
                    )
                },
                { e -> scanSink?.error("SCAN", e.message, null) },
                { scanSink?.success(mapOf("done" to true)) },
            )
    }

    private fun connect(address: String, userId: String, bind: Boolean) {
        // Tanda tangan SDK: connect(address, userId, bindOrLogin, sex, age,
        // height, weight). Data biometrik hanya dipakai jam untuk menghitung
        // kalori — tidak berpengaruh pada pembacaan detak jantung.
        sdk.connector.connect(address, userId, bind, true, 25, 170f, 65f)
    }

    private fun observeState() {
        disposables.add(
            sdk.connector.observerConnectorState()
                .observeOn(AndroidSchedulers.mainThread())
                .subscribe(
                    { state -> stateSink?.success(state.name) },
                    { e -> stateSink?.error("STATE", e.message, null) },
                )
        )
    }

    private fun startHeartRate() {
        heartRateDisposable?.dispose()
        heartRateDisposable = sdk.connector.dataFeature()
            .openHealthRealTimeData(FcHealthDataType.HEART_RATE)
            .observeOn(AndroidSchedulers.mainThread())
            .subscribe(
                { data ->
                    // Nilai 0 berarti sensor belum memperoleh pembacaan sah.
                    heartRateSink?.success(
                        mapOf(
                            "heartRate" to data.heartRate,
                            "oxygen" to data.oxygen,
                            "timestamp" to System.currentTimeMillis(),
                        )
                    )
                },
                { e -> heartRateSink?.error("HR", e.message, null) },
            )
    }

    private fun stopHeartRate() {
        heartRateDisposable?.dispose()
        heartRateDisposable = null
    }

    fun dispose() {
        scanDisposable?.dispose()
        heartRateDisposable?.dispose()
        disposables.clear()
    }

    /**
     * SDK meminta pelapor status foreground aplikasi. Untuk uji kelayakan
     * cukup selalu melaporkan foreground; implementasi sebenarnya perlu
     * disambungkan ke ProcessLifecycleOwner agar SDK dapat mengatur
     * perilaku hemat dayanya.
     */
    private object AlwaysForegroundObserver : ProcessLifecycleObserver {
        override fun isForeground(): Boolean = true
        override fun isForeground(timeout: Long): Boolean = true
        override fun observeIsForeground(): Observable<Boolean> = Observable.just(true)
    }
}
