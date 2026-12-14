package com.uasoop.yaaa

import android.graphics.Color
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

class MainActivity : TauriActivity() {
  private var safeTopDp = 0f
  private var safeBottomDp = 0f

  override fun onCreate(savedInstanceState: Bundle?) {
    enableEdgeToEdge(
      statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT)
    )
    super.onCreate(savedInstanceState)

    val content = findViewById<View>(android.R.id.content)
    ViewCompat.setOnApplyWindowInsetsListener(content) { _, insets ->
      val bars = insets.getInsets(
        WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()
      )
      val density = resources.displayMetrics.density
      safeTopDp = bars.top / density
      safeBottomDp = bars.bottom / density
      injectSafeAreaInsets()
      content.postDelayed({ injectSafeAreaInsets() }, 300)
      content.postDelayed({ injectSafeAreaInsets() }, 1000)
      insets
    }
  }

  override fun onWindowFocusChanged(hasFocus: Boolean) {
    super.onWindowFocusChanged(hasFocus)
    if (hasFocus) {
      injectSafeAreaInsets()
    }
  }

  private fun injectSafeAreaInsets() {
    val webView = findWebView(window.decorView) ?: return
    val js =
      "document.documentElement.style.setProperty('--safe-top','${safeTopDp}px');" +
      "document.documentElement.style.setProperty('--safe-bottom','${safeBottomDp}px');"
    webView.evaluateJavascript(js, null)
  }

  private fun findWebView(view: View): WebView? {
    if (view is WebView) return view
    if (view is ViewGroup) {
      for (i in 0 until view.childCount) {
        findWebView(view.getChildAt(i))?.let { return it }
      }
    }
    return null
  }
}
