package com.meon.watch.bridge

import android.content.Context

object RcWatchNative {
    init {
        System.loadLibrary("rc_watch")
    }

    @JvmStatic
    external fun nativeInit(
        appContext: Context,
        filesDir: String,
        deviceName: String,
    ): String

    @JvmStatic
    external fun nativeGetStatus(
        filesDir: String,
    ): String

    @JvmStatic
    external fun nativeConfigureHost(
        filesDir: String,
        hostId: String,
        hostName: String,
        relaysCsv: String,
        addrsCsv: String,
    ): String

    @JvmStatic
    external fun nativePairWithCode(
        filesDir: String,
        codeText: String,
        proxyUrl: String,
        bluetoothProxy: Boolean,
    ): String

    @JvmStatic
    external fun nativeFetchQuota(
        filesDir: String,
        forceRefresh: Boolean,
        proxyUrl: String,
        bluetoothProxy: Boolean,
    ): String
}
