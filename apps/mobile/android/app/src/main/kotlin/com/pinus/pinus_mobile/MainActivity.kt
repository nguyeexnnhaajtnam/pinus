package com.pinus.pinus_mobile

import android.os.Build
import android.os.Bundle
import android.view.View
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // With a keyboard in use, Android outlines the whole Flutter view in green.
        // Flutter shows focus on its own controls.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID).defaultFocusHighlightEnabled = false
        }
    }
}
