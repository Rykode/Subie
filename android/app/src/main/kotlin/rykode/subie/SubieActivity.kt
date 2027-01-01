package rykode.subie

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.ClipData
import android.content.ComponentName
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.Bundle
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import android.os.CancellationSignal
import android.provider.DocumentsContract
import android.view.WindowManager
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.util.concurrent.Executors

// Saves and opens backup files through the system's file picker, and opens
// web links in the browser. Also checks the fingerprint for the app lock.
class SubieActivity : FlutterActivity() {
    private var waiting: MethodChannel.Result? = null
    private var unlocking: MethodChannel.Result? = null
    private var shortcut: String? = null
    private var icon: String? = null
    private var guard: OnBackInvokedCallback? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Drawn edge to edge from the start, so nothing shifts as the splash goes.
        if (Build.VERSION.SDK_INT >= 31) WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
        // The icon fades into the first screen instead of blinking out.
        if (Build.VERSION.SDK_INT >= 31) {
            splashScreen.setOnExitAnimationListener { splash ->
                splash.animate().alpha(0f).setDuration(200).withEndAction { splash.remove() }
            }
        }
        // Not again when Android rebuilds the screen or brings it back.
        if (savedInstanceState == null && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) note(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        note(intent)
    }

    private fun note(from: Intent) {
        shortcut = when (from.action) {
            "rykode.subie.ADD" -> "add"
            "rykode.subie.MONTH" -> "month"
            "rykode.subie.SHARE" -> "share"
            else -> shortcut
        }
    }

    // Swapped only once the app is left: some phones close it otherwise.
    override fun onStop() {
        super.onStop()
        val name = icon ?: return
        val icons = listOf("Cobalt", "Champagne", "Teal", "Violet", "Coral")
        val chosen = name.replaceFirstChar { it.uppercase() }
        if (chosen !in icons) return
        // The new one first, so there is never a moment with none.
        for (each in listOf(chosen) + (icons - chosen)) {
            val alias = ComponentName(this, if (each == "Cobalt") "$packageName.MainActivity" else "$packageName.Icon$each")
            val now = packageManager.getComponentEnabledSetting(alias)
            val on = now == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                (now == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && each == "Cobalt")
            if (on == (each == chosen)) continue
            // Reminders already showing open the icon being switched off.
            if (each != chosen) getSystemService(NotificationManager::class.java).cancelAll()
            val state = if (each == chosen) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            packageManager.setComponentEnabledSetting(alias, state, PackageManager.DONT_KILL_APP)
        }
    }

    // While locked, back only leaves the app: this outranks Flutter's own, so
    // no screen behind the lock can move.
    private fun guardBack(on: Boolean) {
        if (Build.VERSION.SDK_INT < 33) return
        guard?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        guard = if (!on) null else OnBackInvokedCallback { moveTaskToBack(true) }.also {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_OVERLAY, it)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "subie/files").setMethodCallHandler { call, result ->
            if (call.method == "unlock") return@setMethodCallHandler unlock(result)
            if (call.method == "icon") {
                icon = call.argument<String>("name")
                return@setMethodCallHandler result.success(null)
            }
            if (call.method == "fresh") {
                // Kept where Android's own backup never looks.
                val here = File(noBackupFilesDir, "here")
                val first = !here.exists()
                if (first) here.createNewFile()
                return@setMethodCallHandler result.success(first)
            }
            if (call.method == "shortcut") {
                result.success(shortcut)
                shortcut = null
                return@setMethodCallHandler
            }
            if (call.method == "guard") {
                guardBack(call.argument<Boolean>("on") == true)
                return@setMethodCallHandler result.success(null)
            }
            if (call.method == "hide") {
                val on = call.argument<Boolean>("on") == true
                if (Build.VERSION.SDK_INT >= 33) {
                    setRecentsScreenshotEnabled(!on)
                } else if (on) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                return@setMethodCallHandler result.success(null)
            }
            if (call.method == "link") {
                val uri = Uri.parse(call.argument<String>("url") ?: "")
                if (uri.scheme != "http" && uri.scheme != "https") {
                    return@setMethodCallHandler result.error("link", "That isn't a web link.", null)
                }
                return@setMethodCallHandler try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri))
                    result.success(true)
                } catch (e: Exception) {
                    result.error("link", "No browser found.", null)
                }
            }
            if (call.method == "keep") return@setMethodCallHandler keep(call.argument("folder")!!, call.argument("name")!!, call.argument("text")!!, call.argument<Boolean>("fresh") == true, result)
            if (call.method == "forget") {
                try {
                    contentResolver.releasePersistableUriPermission(Uri.parse(call.argument<String>("folder")), KEEPING)
                } catch (e: Exception) {
                    // Already gone.
                }
                return@setMethodCallHandler result.success(null)
            }
            if (call.method == "shared") {
                val copy = File(cacheDir, ShareActivity.SHARED)
                if (!copy.exists()) return@setMethodCallHandler result.error("scan", "Couldn't read that picture.", null)
                return@setMethodCallHandler readPicture(Uri.fromFile(copy), result) { copy.delete() }
            }
            if (call.method == "keepReceipt") return@setMethodCallHandler keepReceipt(call.argument("name")!!, result)
            if (call.method == "putReceipt") {
                val file = receipt(call.argument<String>("name")!!)
                val bytes = call.argument<ByteArray>("bytes")!!
                if (file == null || bytes.size > 8 * 1024 * 1024) return@setMethodCallHandler result.success(false)
                writer.execute {
                    val kept = try {
                        file.parentFile?.mkdirs()
                        file.writeBytes(bytes)
                        true
                    } catch (e: Exception) {
                        file.delete()
                        false
                    }
                    runOnUiThread { result.success(kept) }
                }
                return@setMethodCallHandler
            }
            if (call.method == "receipt") {
                val file = receipt(call.argument("name")!!)
                return@setMethodCallHandler result.success(if (file?.exists() == true) file.readBytes() else null)
            }
            if (call.method == "sweepReceipts") {
                val keep = call.argument<List<String>>("keep")!!.toSet()
                File(noBackupFilesDir, "receipts").listFiles()?.filter { it.name !in keep }?.forEach { it.delete() }
                return@setMethodCallHandler result.success(null)
            }
            if (call.method == "shareImage") return@setMethodCallHandler shareImage(call.argument<ByteArray>("bytes")!!, result)
            if (waiting != null) return@setMethodCallHandler result.error("busy", "A file is already being picked.", null)
            if (call.method == "folder") {
                waiting = result
                try {
                    startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), FOLDER)
                } catch (e: Exception) {
                    waiting = null
                    result.error("picker", "No file app found.", null)
                }
                return@setMethodCallHandler
            }
            val intent = when (call.method) {
                "save" -> Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .setType(call.argument<String>("type") ?: "application/json")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                // Any type: file apps don't always label JSON as JSON.
                "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
                "scan", "photo" -> Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*")
                else -> return@setMethodCallHandler result.notImplemented()
            }.addCategory(Intent.CATEGORY_OPENABLE)
            // On disk, not in memory: Android may close the app while the
            // picker is up, after it has already made the empty file.
            if (call.method == "save") pending().writeText(call.argument<String>("text") ?: "")
            waiting = result
            try {
                startActivityForResult(intent, when (call.method) { "save" -> SAVE; "scan" -> SCAN; "photo" -> PHOTO; else -> OPEN })
            } catch (e: Exception) {
                waiting = null
                result.error("picker", "No file app found.", null)
            }
        }
    }

    // Answers "ok", "no", or "none" when the phone has no screen lock.
    private fun pending() = File(cacheDir, "pending-save")

    private fun unlock(result: MethodChannel.Result) {
        val guard = getSystemService(KeyguardManager::class.java)
        if (!guard.isDeviceSecure) return result.success("none")
        if (unlocking != null) return result.success("no")
        unlocking = result
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                val prompt = BiometricPrompt.Builder(this).setTitle("Unlock Subie")
                if (Build.VERSION.SDK_INT >= 30) {
                    prompt.setAllowedAuthenticators(
                        BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                    )
                } else {
                    @Suppress("DEPRECATION")
                    prompt.setDeviceCredentialAllowed(true)
                }
                prompt.build().authenticate(
                    CancellationSignal(),
                    mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(done: BiometricPrompt.AuthenticationResult) = unlocked(true)

                        // A wrong finger is not the end; an error is.
                        override fun onAuthenticationError(code: Int, message: CharSequence) = unlocked(false)
                    },
                )
            } else {
                // Older phones: the lock screen's own check.
                @Suppress("DEPRECATION")
                startActivityForResult(guard.createConfirmDeviceCredentialIntent("Unlock Subie", null), UNLOCK)
            }
        } catch (e: Exception) {
            unlocked(false)
        }
    }

    private fun unlocked(yes: Boolean) {
        unlocking?.success(if (yes) "ok" else "no")
        unlocking = null
    }

    // One writer at a time, off the main thread.
    private val writer = Executors.newSingleThreadExecutor()

    // Writes [name] in the chosen folder and keeps the seven newest automatic
    // backups. Nothing good is emptied before its replacement is written.
    private fun keep(folder: String, name: String, text: String, fresh: Boolean, result: MethodChannel.Result) {
        writer.execute {
            try {
                val tree = Uri.parse(folder)
                val root = DocumentsContract.getTreeDocumentId(tree)
                val parent = DocumentsContract.buildDocumentUriUsingTree(tree, root)
                val ours = mutableMapOf<String, Uri>()
                // Names of copies already set aside, and spares a stopped write left.
                val kept = mutableListOf<Uri>()
                val left = mutableListOf<Uri>()
                val columns = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                contentResolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, root), columns, null, null, null)!!.use {
                    while (it.moveToNext()) {
                        val found = it.getString(1) ?: continue
                        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, it.getString(0))
                        if (AUTO.matches(found)) ours[found] = uri
                        if (found.startsWith("subie-kept-")) kept.add(uri)
                        if (found.startsWith("subie-writing")) left.add(uri)
                    }
                }
                // A folder just chosen may hold another install's backups: the
                // newest is copied where it is never written over or pruned.
                if (fresh) {
                    ours.keys.maxOrNull()?.let { newest ->
                        val old = read(ours[newest]!!)
                        // Once: a first write that failed is tried again, and
                        // only a whole copy counts.
                        if (kept.none { read(it).contentEquals(old) }) {
                            val copy = create(parent, newest.replace("subie-auto-", "subie-kept-"))
                            try {
                                write(copy, old)
                            } catch (e: Exception) {
                                try {
                                    DocumentsContract.deleteDocument(contentResolver, copy)
                                } catch (ignored: Exception) {
                                }
                                throw e
                            }
                        }
                    }
                }
                val bytes = text.toByteArray()
                val old = ours[name]
                if (old == null) {
                    ours[name] = create(parent, name).also { write(it, bytes) }
                } else {
                    val spare = create(parent, "subie-writing.json").also { write(it, bytes) }
                    val renamed = try {
                        DocumentsContract.deleteDocument(contentResolver, old)
                        DocumentsContract.renameDocument(contentResolver, spare, name)
                    } catch (e: Exception) {
                        null
                    }
                    // A provider that can't rename: write in place instead.
                    if (renamed == null) {
                        ours[name] = try {
                            old.also { write(it, bytes) }
                        } catch (e: Exception) {
                            create(parent, name).also { write(it, bytes) }
                        }
                        // The backup is written; a spare that stays is no failure.
                        try {
                            DocumentsContract.deleteDocument(contentResolver, spare)
                        } catch (e: Exception) {
                        }
                    }
                }
                // Saved, so what an earlier write left behind can go.
                for (spare in left) {
                    try {
                        DocumentsContract.deleteDocument(contentResolver, spare)
                    } catch (e: Exception) {
                    }
                }
                // Tidying up must not turn a saved backup into a failure. Ones
                // dated ahead (a clock that was wrong) don't count.
                for (stale in ours.keys.filter { it < name }.sorted().dropLast(6)) {
                    try {
                        DocumentsContract.deleteDocument(contentResolver, ours[stale]!!)
                    } catch (e: Exception) {
                    }
                }
                runOnUiThread { result.success(null) }
            } catch (e: Exception) {
                runOnUiThread { result.error("file", e.message, null) }
            }
        }
    }

    // Reads the words on a picture, on the phone: the picture is sent nowhere.
    // Answers each line of text with where it stands.
    private fun pictureChosen(resultCode: Int, data: Intent?) {
        val result = waiting ?: return
        waiting = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        readPicture(uri, result) {}
    }

    private fun readPicture(uri: Uri, result: MethodChannel.Result, after: () -> Unit) {
        val failed = { result.error("scan", "Couldn't read that picture.", null) }
        // Off the main thread: the picture may sit in a cloud drive.
        Thread {
            try {
                val picture = InputImage.fromFilePath(this, uri)
                // A copy aside, in case the payment it shows is recorded.
                try {
                    contentResolver.openInputStream(uri)!!.use { from -> lastPicture().outputStream().use { from.copyTo(it) } }
                } catch (e: Exception) {
                    lastPicture().delete()
                }
                after()
                val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                reader.process(picture)
                    .addOnSuccessListener { seen ->
                        result.success(seen.textBlocks.flatMap { it.lines }.mapNotNull { line ->
                            line.boundingBox?.let { mapOf("text" to line.text, "left" to it.left, "top" to it.top, "right" to it.right, "bottom" to it.bottom) }
                        })
                    }
                    .addOnFailureListener { failed() }
                    .addOnCompleteListener { reader.close() }
            } catch (e: Throwable) {
                // Too large to hold, or not a picture after all.
                runOnUiThread { failed() }
            }
        }.start()
    }

    private fun lastPicture() = File(cacheDir, "receipt-last")

    // Kept where Android's own backup never looks. Only plain names are taken.
    private fun receipt(name: String): File? =
        if (Regex("[A-Za-z0-9]+\\.jpg").matches(name)) File(noBackupFilesDir, "receipts/$name") else null

    // Saves the picture read last as [name], small enough to keep many.
    private fun keepReceipt(name: String, result: MethodChannel.Result) {
        val file = receipt(name)
        val from = lastPicture()
        if (file == null || !from.exists()) return result.success(false)
        writer.execute {
            val kept = try {
                val picture = shrunk(from)
                file.parentFile?.mkdirs()
                file.outputStream().use { picture.compress(Bitmap.CompressFormat.JPEG, 85, it) }
                from.delete()
            } catch (e: Throwable) {
                file.delete()
                false
            }
            runOnUiThread { result.success(kept) }
        }
    }

    // Its narrow side stays wide enough to read, however long a scrolling
    // screenshot is; only an enormous one is cut down further.
    private fun shrunk(from: File): Bitmap {
        fun step(width: Int, height: Int): Int {
            var sample = 1
            while (minOf(width, height) / (sample * 2) >= 1000) sample *= 2
            while (maxOf(width, height) / sample > 12000) sample *= 2
            return sample
        }
        // This one turns a photo the way it was taken.
        if (Build.VERSION.SDK_INT >= 28) {
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(from)) { decoder, info, _ ->
                decoder.setTargetSampleSize(step(info.size.width, info.size.height))
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        }
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(from.path, size)
        return BitmapFactory.decodeFile(from.path, BitmapFactory.Options().apply { inSampleSize = step(size.outWidth, size.outHeight) })!!
    }

    // Hands a picture made here to whichever app is chosen.
    private fun shareImage(bytes: ByteArray, result: MethodChannel.Result) {
        try {
            val file = File(cacheDir, "share/subie-recap.png")
            file.parentFile?.mkdirs()
            file.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(this, "$packageName.share", file)
            val send = Intent(Intent.ACTION_SEND)
                .setType("image/png")
                .putExtra(Intent.EXTRA_STREAM, uri)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            send.clipData = ClipData.newRawUri("", uri)
            startActivity(Intent.createChooser(send, null))
            result.success(null)
        } catch (e: Exception) {
            result.error("share", "Couldn't share that picture.", null)
        }
    }

    // Spreadsheets on Windows often save a CSV as Windows-1252, not UTF-8.
    private fun text(bytes: ByteArray): String =
        try {
            Charsets.UTF_8.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(bytes))
                .toString()
        } catch (e: CharacterCodingException) {
            String(bytes, charset("windows-1252"))
        }

    private fun read(file: Uri): ByteArray =
        contentResolver.openInputStream(file)!!.use { it.readBytes() }

    private fun create(parent: Uri, name: String): Uri =
        DocumentsContract.createDocument(contentResolver, parent, "application/json", name)!!

    private fun write(file: Uri, bytes: ByteArray) =
        contentResolver.openOutputStream(file, "wt")!!.use { it.write(bytes) }

    private fun folderChosen(resultCode: Int, data: Intent?) {
        val result = waiting ?: return
        waiting = null
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null) return result.success(null)
        try {
            contentResolver.takePersistableUriPermission(tree, KEEPING)
            val self = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            val name = contentResolver.query(self, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
            result.success(mapOf("uri" to tree.toString(), "name" to (name ?: "your folder")))
        } catch (e: Exception) {
            result.error("folder", "Couldn't use that folder.", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == FOLDER) return folderChosen(resultCode, data)
        if (requestCode == UNLOCK) return unlocked(resultCode == Activity.RESULT_OK)
        if (requestCode == SCAN) return pictureChosen(resultCode, data)
        if (requestCode == PHOTO) return photoChosen(resultCode, data)
        if (requestCode != SAVE && requestCode != OPEN) return super.onActivityResult(requestCode, resultCode, data)
        // Null if the app was closed and started again meanwhile.
        val result = waiting
        waiting = null
        val uri: Uri? = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            if (requestCode == SAVE) pending().delete()
            result?.success(if (requestCode == SAVE) false else null)
            return
        }
        // A save is finished even with no one left to tell.
        if (result == null && requestCode != SAVE) return
        // Off the main thread: the file may sit in a cloud drive.
        Thread {
            try {
                val value: Any = if (requestCode == SAVE) {
                    val out = pending().readBytes()
                    contentResolver.openOutputStream(uri, "wt")!!.use { it.write(out) }
                    pending().delete()
                    true
                } else {
                    contentResolver.openInputStream(uri)!!.use { input ->
                        val all = ByteArrayOutputStream()
                        val part = ByteArray(8192)
                        while (true) {
                            val n = input.read(part)
                            if (n < 0) break
                            all.write(part, 0, n)
                            require(all.size() <= LIMIT) { "That file is too large." }
                        }
                        text(all.toByteArray())
                    }
                }
                runOnUiThread { result?.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result?.error("file", e.message, null) }
            }
        }.start()
    }

    // The picture as it is, for an icon: the app makes it small.
    private fun photoChosen(resultCode: Int, data: Intent?) {
        val result = waiting ?: return
        waiting = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) return result.success(null)
        Thread {
            try {
                val bytes = contentResolver.openInputStream(uri)!!.use { it.readBytes() }
                require(bytes.size <= PHOTO_LIMIT)
                runOnUiThread { result.success(bytes) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("photo", "Couldn't read that picture.", null) }
            }
        }.start()
    }

    private companion object {
        const val PHOTO = 79
        const val SAVE = 71
        const val OPEN = 72
        const val UNLOCK = 73
        const val FOLDER = 74
        const val SCAN = 75
        const val KEEPING = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        val AUTO = Regex("subie-auto-\\d{4}-\\d{2}-\\d{2}\\.json")
        const val LIMIT = 32 * 1024 * 1024
        const val PHOTO_LIMIT = 20 * 1024 * 1024
    }
}
