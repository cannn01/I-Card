package com.example.icard

import java.util.concurrent.atomic.AtomicReference

internal class PocReceiveSession {
    private enum class State { READY, READING, DELIVERED, CLOSED }

    private val state = AtomicReference(State.READY)

    fun beginRead(): Boolean = state.compareAndSet(State.READY, State.READING)

    fun finishRead(success: Boolean): Boolean {
        val next = if (success) State.DELIVERED else State.READY
        return state.compareAndSet(State.READING, next)
    }

    fun rearm(): Boolean = state.compareAndSet(State.DELIVERED, State.READY)

    fun close() {
        state.set(State.CLOSED)
    }
}
