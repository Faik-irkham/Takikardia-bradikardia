package com.uad.fitcloudspike

import android.app.Application
import com.topstep.fitcloud.sdk.v2.FcSDK
import com.topstep.fitcloud.sdk.v2.features.FcBuiltInFeatures
import com.topstep.wearkit.base.ProcessLifecycleObserver
import io.reactivex.rxjava3.core.Observable
import io.reactivex.rxjava3.plugins.RxJavaPlugins
import timber.log.Timber

/**
 * Inisialisasi SDK FitCloud.
 *
 * Nama paket di sini (`com.topstep.fitcloud.sdk.v2`) diambil dari isi AAR
 * versi 3.0.2.4, bukan dari wiki — wiki memakai penamaan lama
 * (`com.topstep.wearkit.fitcloud`) yang tidak lagi cocok.
 */
class SpikeApp : Application() {

    lateinit var fcSDK: FcSDK
        private set

    override fun onCreate() {
        super.onCreate()

        Timber.plant(Timber.DebugTree())

        // Operasi BLE yang dibatalkan di tengah jalan melempar
        // UndeliverableException. Tanpa handler ini aplikasi crash pada
        // kondisi yang sebenarnya wajar.
        RxJavaPlugins.setErrorHandler { throwable ->
            Timber.w(throwable, "RxJava undeliverable")
        }

        fcSDK = FcSDK.Builder(this, AlwaysForegroundObserver)
            .setBuiltInFeatures(FcBuiltInFeatures())
            .build()

        Timber.i("FcSDK siap")
    }

    /**
     * SDK meminta pelapor status foreground/background aplikasi.
     *
     * Untuk uji kelayakan ini cukup melaporkan selalu foreground. Pada
     * implementasi sebenarnya, ini harus disambungkan ke
     * ProcessLifecycleOwner agar SDK bisa mengatur perilaku hemat daya.
     */
    private object AlwaysForegroundObserver : ProcessLifecycleObserver {
        override fun isForeground(): Boolean = true
        override fun isForeground(timeout: Long): Boolean = true
        override fun observeIsForeground(): Observable<Boolean> = Observable.just(true)
    }
}
