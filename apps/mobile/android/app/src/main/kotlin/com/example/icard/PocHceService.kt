package com.example.icard

import android.content.Context
import android.content.pm.ApplicationInfo
import android.nfc.cardemulation.HostApduService
import android.os.Bundle
import android.util.Log

class PocHceService : HostApduService() {
    private var activePayload: ByteArray? = null
    private var exchange: PocType4.Exchange? = null

    override fun processCommandApdu(command: ByteArray, extras: Bundle?): ByteArray {
        val current = payload
        val reply = if (current == null) {
            PocType4.inactive()
        } else {
            apduCount++
            if (activePayload !== current) {
                activePayload = current
                exchange = PocType4.Exchange(current, allowPrivateAid = true)
            }
            checkNotNull(exchange).answer(command)
        }

        if (isDebuggable(this)) {
            val status = reply.takeLast(2).joinToString("") { "%02X".format(it.toInt() and 0xFF) }
            trace(this, "APDU ${commandName(command)} SW=$status bytes=${reply.size - 2} armed=${current != null}")
        }
        return reply
    }

    override fun onDeactivated(reason: Int) {
        trace(this, "DEACTIVATED reason=$reason")
        activePayload = null
        exchange = null
    }

    private fun commandName(command: ByteArray): String =
        when (command.getOrNull(1)?.toInt()?.and(0xFF)) {
            0xA4 -> when {
                command.getOrNull(2) == 4.toByte() -> "SELECT_AID"
                command.getOrNull(5) == 0xE1.toByte() &&
                    command.getOrNull(6) == 0x03.toByte() -> "SELECT_CC"
                command.getOrNull(5) == 0xE1.toByte() &&
                    command.getOrNull(6) == 0x04.toByte() -> "SELECT_NDEF"
                else -> "SELECT_OTHER"
            }
            0xB0 -> "READ_BINARY"
            else -> "OTHER"
        }

    companion object {
        @Volatile var payload: ByteArray? = null
        @Volatile var apduCount: Int = 0

        internal fun isDebuggable(context: Context): Boolean =
            (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

        internal fun trace(context: Context, message: String) {
            if (isDebuggable(context)) Log.i("IcardNfcTrace", message)
        }
    }
}
