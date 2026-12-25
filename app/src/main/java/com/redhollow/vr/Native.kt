package com.redhollow.vr

import android.content.res.AssetManager

/** Bridge to the C++ engine. Except for [create], [resume] and [pause], call from the GL thread only. */
object Native {
    init { System.loadLibrary("redhollow") }

    external fun create(assets: AssetManager, saved: String)
    external fun surfaceCreated(freshContext: Boolean)
    external fun surfaceChanged(width: Int, height: Int, widthMetres: Float, heightMetres: Float)
    external fun frame(dt: Float, qx: Float, qy: Float, qz: Float, qw: Float, wx: Float, wy: Float, wz: Float, ahead: Float, flipped: Boolean)
    external fun key(source: Int, code: Int, down: Boolean)
    external fun axis(axis: Int, value: Float)
    external fun touch()
    external fun back()
    external fun controllerLost()
    external fun thermal(status: Int)
    external fun fps(): Int
    external fun info(text: String)
    external fun resume()
    external fun pause()
    external fun suspend()
    external fun haptic(): Int
    external fun save(): String?
}
