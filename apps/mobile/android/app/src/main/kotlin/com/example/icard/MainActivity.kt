package com.example.icard

import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.os.Build
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.cardemulation.CardEmulation
import android.nfc.tech.IsoDep
import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val adapter by lazy { NfcAdapter.getDefaultAdapter(this) }
    private val hasHce by lazy {
        packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)
    }
    private val emulation by lazy { adapter?.takeIf { hasHce }?.let { CardEmulation.getInstance(it) } }
    private var events: EventChannel.EventSink? = null
    private var receiver: PocReceiveSession? = null
    private var preferred = false
    private var stopEventTrace: (() -> Unit)? = null
    private var listenOverride = false
    private var foregroundDispatch = false
    private val shareDiscoveryAction get() = "$packageName.POC_SHARE_DISCOVERY"

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "icard/contact").setMethodCallHandler { call, result ->
            if (call.method != "composeGmail") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val draft = (call.arguments as? String)?.let(Uri::parse)
            if (draft?.scheme != "mailto") {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                startActivity(Intent(Intent.ACTION_SENDTO, draft).setPackage("com.google.android.gm"))
                result.success(true)
            } catch (_: ActivityNotFoundException) {
                result.success(false)
            } catch (_: SecurityException) {
                result.success(false)
            }
        }
        EventChannel(messenger, "icard/poc_events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    events = sink
                }

                override fun onCancel(arguments: Any?) {
                    events = null
                    stopNfc("stream_cancel")
                }
            }
        )
        MethodChannel(messenger, "icard/poc_nfc").setMethodCallHandler { call, result ->
            if ((call.method == "share" || call.method == "receive") && (preferred || receiver != null)) {
                result.error("role_locked", "Tách hai máy và bấm Dừng NFC trước khi đổi vai.", null)
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "status" -> result.success(
                        mapOf(
                            "nfc" to (adapter != null),
                            "canTryPrivateAid" to PocHceService.isDebuggable(this),
                            "enabled" to (adapter?.isEnabled == true),
                            "hce" to hasHce, "canTryListenB" to (Build.VERSION.SDK_INT >= 35),
                        )
                    )
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url == null || !PocType4.isShareUrl(url)) {
                            result.error("invalid_url", "Liên kết HTTPS không hợp lệ.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                                .addCategory(Intent.CATEGORY_BROWSABLE)
                            startActivity(intent)
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("no_link_handler", "Chưa có ứng dụng mở được liên kết.", null)
                        } catch (_: SecurityException) {
                            result.error("link_blocked", "Android không cho mở liên kết này.", null)
                        }
                    }
                    "settings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
                        } catch (_: ActivityNotFoundException) {
                            startActivity(Intent(Settings.ACTION_SETTINGS))
                        }
                        result.success(null)
                    }
                    "shareDiagnostics" -> result.success(
                        mapOf("apduCount" to PocHceService.apduCount, "observe" to observeStatus())
                    )
                    "share" -> {
                        val url = requireNotNull(call.argument<String>("url"))
                        require(PocType4.isShareUrl(url)) { "URL chia sẻ không hợp lệ." }
                        val controller = requireNotNull(emulation) { "Thiết bị không hỗ trợ HCE." }
                        val nfc = requireNotNull(adapter)
                        check(nfc.isEnabled) { "Hãy bật NFC." }
                        val ndef = NdefMessage(NdefRecord.createUri(url)).toByteArray()
                        val payload = PocType4.ndefFile(ndef)
                        startNfcEventTrace(controller)
                        check(controller.setPreferredService(this, ComponentName(this, PocHceService::class.java))) {
                            "Android chưa cho phép ưu tiên dịch vụ HCE. Mở lại màn hình thử."
                        }
                        preferred = true
                        PocHceService.apduCount = 0
                        PocHceService.payload = payload
                        val protection = protectSharing(nfc, call.argument<Boolean>("listenB") == true)
                        PocHceService.trace(this, "ARM mode=$protection")
                        result.success(protection)
                    }
                    "receive" -> {
                        val reader = requireNotNull(adapter) { "Thiết bị không hỗ trợ NFC." }
                        check(reader.isEnabled) { "Hãy bật NFC." }
                        val usePrivateAid = call.argument<Boolean>("privateAid") == true
                        val session = PocReceiveSession()
                        receiver = session
                        // Cấu hình Android khuyến nghị khi đầu bên kia là HCE.
                        val flags = NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK or
                            NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS
                        reader.enableReaderMode(this, { tag -> receiveTag(tag, session, usePrivateAid) }, flags, null)
                        result.success(null)
                    }
                    "rearm" -> {
                        if (receiver?.rearm() == true) result.success(null)
                        else result.error("not_ready", "Chưa có lượt đọc hoàn tất để bắt đầu lượt mới.", null)
                    }
                    "stop" -> {
                        stopNfc("ui_stop")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                stopNfc("method_error")
                result.error("nfc_unavailable", error.message, null)
            }
        }
    }

    private fun receiveTag(tag: Tag, session: PocReceiveSession, usePrivateAid: Boolean) {
        if (!session.beginRead()) return
        val started = SystemClock.elapsedRealtime()
        val read = runCatching {
            val tech = IsoDep.get(tag) ?: throw IOException("Thẻ này không hỗ trợ IsoDep.")
            val ndef = tech.use {
                it.connect()
                it.timeout = 600
                PocType4.readMessage(it::transceive, usePrivateAid) { message ->
                    PocHceService.trace(this, message)
                }
            }
            val records = NdefMessage(ndef).records
            val xiaomiType = "com.xiaomi.mi_connect_service:tap_top".toByteArray(Charsets.US_ASCII)
            if (records.any { it.tnf == NdefRecord.TNF_EXTERNAL_TYPE && it.type.contentEquals(xiaomiType) }) {
                PocHceService.trace(this, "READ_NDEF kind=xiaomi_tap")
                throw IOException("Đọc được thẻ Chạm để chia sẻ của Xiaomi. Chưa nhận được URL I-card.")
            }
            val url = records.singleOrNull()?.toUri()?.toString().orEmpty()
            val validUrl = PocType4.isShareUrl(url)
            PocHceService.trace(this, "READ_NDEF kind=${if (validUrl) "https" else "other"}")
            require(validUrl) { "NDEF không chứa URL HTTPS hợp lệ." }
            url
        }
        val elapsed = SystemClock.elapsedRealtime() - started
        runOnUiThread {
            if (receiver !== session || !session.finishRead(read.isSuccess)) return@runOnUiThread
            read.fold(
                onSuccess = { url ->
                    events?.success(mapOf("type" to "read", "url" to url, "ms" to elapsed))
                },
                onFailure = { failure ->
                    events?.success(mapOf("type" to "error", "message" to failure.message))
                }
            )
        }
    }

    private fun observeStatus(): String {
        if (Build.VERSION.SDK_INT < 35) return "n/a"
        val nfc = adapter ?: return "n/a"
        return runCatching {
            when {
                !nfc.isObserveModeSupported -> "n/a"
                nfc.isObserveModeEnabled -> "on"
                else -> "off"
            }
        }.getOrDefault("unknown")
    }

    private fun protectSharing(nfc: NfcAdapter, tryListenB: Boolean): String {
        if (tryListenB && Build.VERSION.SDK_INT >= 35) {
            val requested = runCatching {
                nfc.setDiscoveryTechnology(this, NfcAdapter.FLAG_READER_DISABLE, NfcAdapter.FLAG_LISTEN_NFC_PASSIVE_B)
            }.isSuccess
            if (requested) {
                listenOverride = true
                return "listen_b"
            }
        }

        val intent = Intent(this, MainActivity::class.java)
            .setAction(shareDiscoveryAction)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pending = PendingIntent.getActivity(
            this, 0, intent, PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        foregroundDispatch = runCatching {
            nfc.enableForegroundDispatch(this, pending, null, null)
        }.isSuccess
        return if (foregroundDispatch) "dispatch" else "default"
    }

    override fun onNewIntent(intent: Intent) {
        if (intent.action == shareDiscoveryAction) return
        super.onNewIntent(intent)
    }

    private fun startNfcEventTrace(controller: CardEmulation) {
        val debug = (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (!debug || Build.VERSION.SDK_INT < 36) return

        val callback = object : CardEmulation.NfcEventCallback {
            override fun onRemoteFieldChanged(isDetected: Boolean) {
                PocHceService.trace(this@MainActivity, "FIELD detected=$isDetected")
            }

            override fun onPreferredServiceChanged(isPreferred: Boolean) {
                PocHceService.trace(this@MainActivity, "PREFERRED active=$isPreferred")
            }

            override fun onAidConflictOccurred(aid: String) {
                PocHceService.trace(this@MainActivity, "AID_CONFLICT aid=${aidName(aid)}")
            }

            override fun onAidNotRouted(aid: String) {
                PocHceService.trace(this@MainActivity, "AID_NOT_ROUTED aid=${aidName(aid)}")
            }

            override fun onInternalErrorReported(error: Int) {
                PocHceService.trace(this@MainActivity, "NFC_INTERNAL_ERROR code=$error")
            }

            private fun aidName(aid: String): String = when {
                aid.equals("D2760000850101", ignoreCase = true) -> "NDEF_V2"
                aid.equals("D2760000850100", ignoreCase = true) -> "NDEF_V1"
                else -> "other"
            }
        }

        runCatching {
            controller.registerNfcEventCallback(mainExecutor, callback)
        }.onSuccess {
            stopEventTrace = { controller.unregisterNfcEventCallback(callback) }
            PocHceService.trace(this, "EVENT_TRACE registered")
        }.onFailure {
            PocHceService.trace(this, "EVENT_TRACE unavailable type=${it.javaClass.simpleName}")
        }
    }

    private fun stopNfc(reason: String) {
        runCatching { stopEventTrace?.invoke() }
        stopEventTrace = null
        val session = receiver
        receiver = null
        session?.close()
        if (PocHceService.payload != null) PocHceService.trace(this, "STOP reason=$reason")
        PocHceService.payload = null
        if (session != null) runCatching { adapter?.disableReaderMode(this) }
        if (listenOverride && Build.VERSION.SDK_INT >= 35) {
            runCatching { adapter?.resetDiscoveryTechnology(this) }
        }
        if (foregroundDispatch) runCatching { adapter?.disableForegroundDispatch(this) }
        if (preferred) runCatching { emulation?.unsetPreferredService(this) }
        listenOverride = false
        foregroundDispatch = false
        preferred = false
    }

    override fun onPause() {
        val wasActive = receiver != null || preferred
        stopNfc("activity_pause")
        if (wasActive) events?.success(mapOf("type" to "paused"))
        super.onPause()
    }
}
