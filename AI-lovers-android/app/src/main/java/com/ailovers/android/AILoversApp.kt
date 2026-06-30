package com.ailovers.android

import android.app.Application
import timber.log.Timber

class AILoversApp : Application() {
    
    companion object {
        lateinit var instance: AILoversApp
            private set
    }
    
    override fun onCreate() {
        super.onCreate()
        instance = this
        
        // 初始化Timber日志工具
        if (BuildConfig.DEBUG) {
            Timber.plant(Timber.DebugTree())
        }
    }
}