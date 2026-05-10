package com.example.health_data

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner

// ─── FitCloud SDK (dinonaktifkan, diganti Google Health Connect) ───────────────
// import com.topstep.fitcloud.sdk.v2.FcSDK
// import com.topstep.wearkit.base.ProcessLifecycleManager
// ──────────────────────────────────────────────────────────────────────────────

class HealthDataApplication : Application() {

    companion object {
        lateinit var instance: HealthDataApplication
            private set
    }

    // ─── FitCloud SDK (dinonaktifkan) ─────────────────────────────────────────
    // lateinit var processLifecycleManager: AppProcessLifecycleManager
    //     private set
    //
    // lateinit var fcSdk: FcSDK
    //     private set
    // ─────────────────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        instance = this

        // ─── FitCloud SDK init (dinonaktifkan) ────────────────────────────────
        // processLifecycleManager = AppProcessLifecycleManager()
        // ProcessLifecycleOwner.get().lifecycle.addObserver(processLifecycleManager)
        // // This app does not use FitCloud account binding flow; skip auth to allow direct device reads.
        // runCatching {
        //     FcSDK::class.java.getMethod(
        //         "setCONNECT_SKIP_AUTH",
        //         Boolean::class.javaPrimitiveType,
        //     ).invoke(null, true)
        // }
        // fcSdk = FcSDK.Builder(
        //     application = this,
        //     processLifecycleObserver = processLifecycleManager,
        // ).build()
        // // The SDK requires first connector access on the main thread.
        // fcSdk.connector
        // ─────────────────────────────────────────────────────────────────────
    }
}

// ─── FitCloud ProcessLifecycleManager (dinonaktifkan) ─────────────────────────
// class AppProcessLifecycleManager : ProcessLifecycleManager(), DefaultLifecycleObserver {
//     override fun onStart(owner: LifecycleOwner) {
//         setForeground(true)
//     }
//
//     override fun onStop(owner: LifecycleOwner) {
//         setForeground(false)
//     }
// }
// ──────────────────────────────────────────────────────────────────────────────
