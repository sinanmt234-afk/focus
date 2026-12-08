package com.example.focuslock

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent
import android.widget.Toast

class BlockerService : AccessibilityService() {
    override fun onAccessibilityEvent(e: AccessibilityEvent?) {
        val pkg = e?.packageName?.toString() ?: return
        if (pkg == packageName) return
        val p = getSharedPreferences("focus", MODE_PRIVATE)
        if (System.currentTimeMillis() >= p.getLong("end", 0L)) return
        val blocked = p.getStringSet("apps", emptySet()) ?: emptySet()
        if (pkg in blocked) {
            performGlobalAction(GLOBAL_ACTION_HOME)
            Toast.makeText(this, "Blocked by FocusLock", Toast.LENGTH_SHORT).show()
        }
    }

    override fun onInterrupt() {}
}
