package com.shravanam.shravanam

import com.ryanheise.audioservice.AudioServiceActivity

// Extends AudioServiceActivity so the Flutter engine is shared with the
// background audio service (lock-screen / notification / Bluetooth controls).
class MainActivity : AudioServiceActivity()
