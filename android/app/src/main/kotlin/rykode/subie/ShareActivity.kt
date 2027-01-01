package rykode.subie

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import java.io.File

// A picture shared to Subie. The permission to read it lasts as long as this
// screen, so it is copied here and the app is told to read the copy.
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        // Only what an app handed over: a plain path could point at our own files.
        if (uri == null || uri.scheme != "content") return finish()
        Thread {
            val copy = File(cacheDir, SHARED)
            try {
                copy.delete()
                contentResolver.openInputStream(uri)!!.use { input ->
                    copy.outputStream().use { out ->
                        val part = ByteArray(8192)
                        var all = 0
                        while (true) {
                            val n = input.read(part)
                            if (n < 0) break
                            all += n
                            require(all <= LIMIT)
                            out.write(part, 0, n)
                        }
                    }
                }
            } catch (e: Throwable) {
                // The app then says it couldn't read the picture.
                copy.delete()
            }
            runOnUiThread {
                startActivity(
                    Intent(this, SubieActivity::class.java)
                        .setAction("rykode.subie.SHARE")
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                )
                finish()
            }
        }.start()
    }

    companion object {
        const val SHARED = "shared-picture"
        private const val LIMIT = 20 * 1024 * 1024
    }
}
