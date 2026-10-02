package com.uad.fitcloudspike

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.text.method.ScrollingMovementMethod
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import com.topstep.fitcloud.sdk.v2.model.data.FcHealthDataType
import com.topstep.wearkit.base.connector.ConnectorState
import io.reactivex.rxjava3.android.schedulers.AndroidSchedulers
import io.reactivex.rxjava3.disposables.CompositeDisposable
import io.reactivex.rxjava3.disposables.Disposable
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

/**
 * Uji kelayakan SDK FitCloud.
 *
 * Satu pertanyaan yang ingin dijawab: bisakah aplikasi pihak ketiga
 * menyambung ke Aolon Cross dan membaca detak jantung tanpa melalui
 * aplikasi FitCloud Pro maupun Google Health Connect?
 *
 * Alur pemakaian: Izin -> Pindai -> Sambung -> Baca detak jantung.
 */
class MainActivity : AppCompatActivity() {

    private val app: SpikeApp get() = application as SpikeApp
    private val disposables = CompositeDisposable()
    private var scanDisposable: Disposable? = null
    private var realtimeDisposable: Disposable? = null

    private lateinit var logView: TextView
    private lateinit var deviceListLayout: LinearLayout

    /** Alamat MAC perangkat yang dipilih dari hasil pemindaian. */
    private var selectedAddress: String? = null

    /** Status sambungan terakhir, dilacak dari observer di [observeConnectionState]. */
    private var currentState: ConnectorState = ConnectorState.DISCONNECTED

    /**
     * userId bebas ditentukan aplikasi, tetapi harus konsisten.
     * Menyambung dengan userId berbeda akan ditolak jam saat mode login.
     */
    private val userId = "uad-spike-01"

    private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.US)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(buildUi())
        observeConnectionState()
        log("Siap. Mulai dari tombol 1.")
    }

    // ─── Langkah 1: izin ──────────────────────────────────────────────────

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
        ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestPermissions() {
        if (hasPermissions()) {
            log("Izin sudah diberikan.")
        } else {
            requestPermissions(requiredPermissions(), 1001)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        log(if (granted) "Izin diberikan." else "Izin DITOLAK — pemindaian tidak akan jalan.")
    }

    // ─── Langkah 2: pindai ────────────────────────────────────────────────

    private fun startScan() {
        if (!hasPermissions()) {
            log("Belum ada izin. Tekan tombol 1 dulu.")
            return
        }

        scanDisposable?.dispose()
        deviceListLayout.removeAllViews()
        val seen = mutableSetOf<String>()

        log("Memindai selama 20 detik...")
        scanDisposable = app.fcSDK.scanner
            .scan(20, TimeUnit.SECONDS, false, true)
            .observeOn(AndroidSchedulers.mainThread())
            .subscribe(
                { result ->
                    val address = result.address
                    if (seen.add(address)) {
                        val name = result.name ?: "(tanpa nama)"
                        log("Ditemukan: $name  $address  rssi=${result.rssi}")
                        addDeviceButton(name, address)
                    }
                },
                { error ->
                    log("Pemindaian gagal: ${error.message}")
                },
                {
                    log("Pemindaian selesai. ${seen.size} perangkat.")
                },
            )
    }

    private fun addDeviceButton(name: String, address: String) {
        val button = Button(this).apply {
            text = "$name — $address"
            textSize = 12f
            setOnClickListener {
                selectedAddress = address
                log("Dipilih: $name ($address)")
            }
        }
        deviceListLayout.addView(button)
    }

    // ─── Langkah 3: sambung ───────────────────────────────────────────────

    /**
     * Mode login: dipakai bila jam sudah pernah di-bind dengan userId yang
     * sama. Tidak menghapus data apa pun. Selalu coba ini lebih dulu.
     */
    private fun connectLogin() {
        val address = selectedAddress ?: run {
            log("Pilih perangkat dari hasil pemindaian dulu.")
            return
        }
        log("Menyambung (mode LOGIN) ke $address ...")
        app.fcSDK.connector.connect(address, userId, false, true, 25, 170f, 65f)
    }

    /**
     * Mode bind: pendaftaran perangkat pertama kali.
     *
     * PERHATIAN — bind MENGHAPUS data yang tersimpan di jam (langkah, tidur,
     * detak jantung). Selain itu jam kemungkinan terlepas dari FitCloud Pro,
     * sehingga jalur Health Connect yang sedang dipakai ikut terputus.
     */
    private fun connectBindWithConfirmation() {
        val address = selectedAddress ?: run {
            log("Pilih perangkat dari hasil pemindaian dulu.")
            return
        }

        AlertDialog.Builder(this)
            .setTitle("BIND menghapus data jam")
            .setMessage(
                "Bind akan MENGHAPUS data pada jam (langkah, tidur, detak " +
                    "jantung) dan kemungkinan besar melepas ikatan dengan " +
                    "FitCloud Pro.\n\n" +
                    "Akibatnya jalur Health Connect yang sekarang berjalan " +
                    "bisa ikut terputus, dan perlu dipasangkan ulang lewat " +
                    "FitCloud Pro.\n\n" +
                    "Pastikan data yang masih dibutuhkan sudah tersalin. " +
                    "Lanjutkan?"
            )
            .setNegativeButton("Batal", null)
            .setPositiveButton("Ya, bind") { _, _ ->
                log("Menyambung (mode BIND) ke $address ...")
                app.fcSDK.connector.connect(address, userId, true, true, 25, 170f, 65f)
            }
            .show()
    }

    private fun observeConnectionState() {
        disposables.add(
            app.fcSDK.connector.observerConnectorState()
                .observeOn(AndroidSchedulers.mainThread())
                .subscribe(
                    { state ->
                        currentState = state
                        log("Status: $state")
                        if (state == ConnectorState.CONNECTED) {
                            log("TERSAMBUNG. Lanjut ke tombol 5.")
                        }
                    },
                    { error -> log("Status error: ${error.message}") },
                )
        )

        disposables.add(
            app.fcSDK.connector.observerConnectorError()
                .observeOn(AndroidSchedulers.mainThread())
                .subscribe(
                    { error -> log("Connector error: $error") },
                    { error -> log("Stream error: ${error.message}") },
                )
        )
    }

    // ─── Langkah 4: baca detak jantung ────────────────────────────────────

    private fun toggleHeartRate() {
        if (realtimeDisposable != null) {
            stopHeartRate()
            return
        }

        if (currentState != ConnectorState.CONNECTED) {
            log("Belum tersambung (status: $currentState).")
            return
        }

        log("Membuka pengukuran detak jantung real-time...")
        realtimeDisposable = app.fcSDK.connector.dataFeature()
            .openHealthRealTimeData(FcHealthDataType.HEART_RATE)
            .observeOn(AndroidSchedulers.mainThread())
            .subscribe(
                { result ->
                    // Hanya nilai > 0 yang sah; 0 berarti sensor belum
                    // mendapat pembacaan yang valid.
                    if (result.heartRate > 0) {
                        log("HR = ${result.heartRate} bpm")
                    } else {
                        log("HR belum valid (0) — pastikan jam menempel di pergelangan")
                    }
                },
                { error -> log("Pengukuran gagal: ${error.message}") },
            )
    }

    private fun stopHeartRate() {
        realtimeDisposable?.dispose()
        realtimeDisposable = null
        log("Pengukuran dihentikan.")
    }

    // ─── Daur hidup ───────────────────────────────────────────────────────

    override fun onPause() {
        super.onPause()
        // Dokumentasi SDK: hentikan pengukuran secepatnya saat tidak aktif.
        stopHeartRate()
    }

    override fun onDestroy() {
        super.onDestroy()
        scanDisposable?.dispose()
        realtimeDisposable?.dispose()
        disposables.clear()
    }

    // ─── UI ───────────────────────────────────────────────────────────────

    private fun log(message: String) {
        val line = "[${timeFormat.format(Date())}] $message"
        android.util.Log.i("FitCloudSpike", line)
        logView.append("$line\n")
    }

    private fun buildUi(): ViewGroup {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24, 48, 24, 24)
        }

        fun addButton(label: String, danger: Boolean = false, action: () -> Unit) {
            root.addView(Button(this).apply {
                text = label
                if (danger) setTextColor(Color.RED)
                setOnClickListener { action() }
            })
        }

        addButton("1. Minta izin Bluetooth") { requestPermissions() }
        addButton("2. Pindai perangkat") { startScan() }

        root.addView(TextView(this).apply {
            text = "Hasil pindai (ketuk untuk memilih):"
            setPadding(0, 16, 0, 4)
        })
        deviceListLayout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        root.addView(deviceListLayout)

        addButton("3. Sambung (LOGIN — aman)") { connectLogin() }
        addButton("4. BIND (MENGHAPUS DATA JAM)", danger = true) {
            connectBindWithConfirmation()
        }
        addButton("5. Mulai/berhenti baca detak jantung") { toggleHeartRate() }
        addButton("Putuskan sambungan") {
            stopHeartRate()
            app.fcSDK.connector.disconnect()
        }

        logView = TextView(this).apply {
            textSize = 11f
            setTextIsSelectable(true)
            movementMethod = ScrollingMovementMethod()
        }
        root.addView(ScrollView(this).apply {
            addView(logView)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
            ).apply { weight = 1f }
        })

        val scroll = ScrollView(this)
        scroll.addView(root)
        root.gravity = Gravity.TOP
        return scroll
    }
}
