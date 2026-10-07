package com.example.health_data

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner

class HealthDataApplication : Application() {

    companion object {
        lateinit var instance: HealthDataApplication
            private set
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }
}
