package rykode.subie

import android.app.Activity
import android.content.Intent
import android.os.Bundle

// An icon shortcut clears the task it starts. This one starts in a task of its
// own and passes the word on, so a half-filled form in the app survives.
class ShortcutActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, SubieActivity::class.java)
                .setAction(intent.action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
    }
}
