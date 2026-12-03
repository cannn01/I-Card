package com.example.icard

import java.io.IOException
import java.net.URI

internal object PocType4 {
    fun isShareUrl(value: String): Boolean {
        if (value.length !in 1..200 || value.any { it.code !in 33..126 }) return false
        val uri = runCatching { URI(value) }.getOrNull() ?: return false
        return uri.scheme == "https" && uri.host != null && uri.rawUserInfo == null
    }
    private const val FILE_SIZE = 255
    private const val CHUNK = 48
    private val aid = hex("D2760000850101")
    private val privateAid = hex("F0494341524401")
    private val capabilityFile = hex("000F20003B00340406E10400FF00FF")
    private val ok = hex("9000")

    fun inactive(): ByteArray = hex("6985")

    fun ndefFile(message: ByteArray): ByteArray {
        require(message.size in 1..(FILE_SIZE - 2))
        return ByteArray(FILE_SIZE).apply {
            this[0] = (message.size shr 8).toByte()
            this[1] = message.size.toByte()
            message.copyInto(this, destinationOffset = 2)
        }
    }

    fun readMessage(transceive: (ByteArray) -> ByteArray, usePrivateAid: Boolean = false, trace: (String) -> Unit = {}): ByteArray {
        fun send(command: ByteArray): ByteArray {
            val reply = transceive(command)
            if (reply.size < 2 || !reply.takeLast(2).toByteArray().contentEquals(ok)) {
                val status = reply.takeLast(2).joinToString("") { "%02X".format(u(it)) }
                throw IOException("Type 4 trả mã ${status.ifEmpty { "rỗng" }}.")
            }
            return reply.copyOf(reply.size - 2)
        }

        fun read(offset: Int, length: Int): ByteArray {
            val data = send(
                byteArrayOf(0, 0xB0.toByte(), (offset shr 8).toByte(), offset.toByte(), length.toByte())
            )
            if (data.size != length) throw IOException("Độ dài READ BINARY không khớp.")
            return data
        }

        val selectedAid = if (usePrivateAid) privateAid else aid
        if (usePrivateAid) trace("READ_AID private")
        send(hex("00A4040007") + selectedAid + byteArrayOf(0))
        if (usePrivateAid) trace("READ_AID private SW=9000")
        send(hex("00A4000C02E103"))
        val cc = read(0, 15)
        trace("READ_CC matchesIcard=${cc.contentEquals(capabilityFile)}")
        val ccLength = u(cc[0]) * 256 + u(cc[1])
        if (ccLength < 15) throw IOException("CC file quá ngắn.")
        if (u(cc[2]) shr 4 !in 2..3 || u(cc[7]) != 4 || u(cc[8]) != 6) {
            throw IOException("Kiểu tệp NDEF trong CC chưa được PoC hỗ trợ.")
        }
        val maxRead = u(cc[3]) * 256 + u(cc[4])
        val maxFileSize = u(cc[11]) * 256 + u(cc[12])
        if (maxRead < 15 || maxFileSize < 3 || u(cc[13]) != 0) {
            throw IOException("Thông số đọc NDEF trong CC không hợp lệ cho PoC.")
        }
        send(hex("00A4000C02") + cc.copyOfRange(9, 11))

        val nlen = read(0, 2)
        val length = u(nlen[0]) * 256 + u(nlen[1])
        if (length !in 1..minOf(maxFileSize - 2, FILE_SIZE - 2)) {
            throw IOException("Độ dài NDEF nằm ngoài giới hạn của thẻ hoặc PoC.")
        }
        val chunk = minOf(CHUNK, maxRead)
        return ByteArray(length).also { message ->
            for (offset in 0 until length step chunk) {
                read(offset + 2, minOf(chunk, length - offset)).copyInto(message, offset)
            }
        }
    }

    class Exchange(private val ndefFile: ByteArray, private val allowPrivateAid: Boolean = false) {
        private var applicationSelected = false
        private var file: ByteArray? = null

        fun answer(command: ByteArray): ByteArray {
            if (command.size < 5) return hex("6700")
            if (u(command[0]) != 0) return hex("6E00")
            return when (u(command[1])) {
                0xA4 -> select(command)
                0xB0 -> read(command)
                else -> hex("6D00")
            }
        }

        private fun select(command: ByteArray): ByteArray {
            val length = u(command[4])
            val validSize = command.size == 5 + length ||
                (command.size == 6 + length && command.last() == 0.toByte())
            if (!validSize) return hex("6700")
            val value = command.copyOfRange(5, 5 + length)
            if (u(command[2]) == 4) {
                file = null
                applicationSelected = value.contentEquals(aid) || (allowPrivateAid && value.contentEquals(privateAid))
                return if (applicationSelected) ok else hex("6A82")
            }
            if (!applicationSelected || u(command[2]) != 0 || length != 2) return hex("6A86")
            file = when (u(value[0]) * 256 + u(value[1])) {
                0xE103 -> capabilityFile
                0xE104 -> ndefFile
                else -> null
            }
            return if (file != null) ok else hex("6A82")
        }

        private fun read(command: ByteArray): ByteArray {
            val selected = file ?: return inactive()
            if (command.size != 5) return hex("6700")
            val offset = u(command[2]) * 256 + u(command[3])
            val length = u(command[4]).let { if (it == 0) 256 else it }
            if (offset >= selected.size) return hex("6B00")
            val end = offset + length
            val data = selected.copyOfRange(offset, minOf(end, selected.size))
            return data + if (end <= selected.size) ok else hex("6282")
        }
    }

    private fun u(value: Byte) = value.toInt() and 0xff
    private fun hex(value: String) = ByteArray(value.length / 2) { index ->
        value.substring(index * 2, index * 2 + 2).toInt(16).toByte()
    }
}
