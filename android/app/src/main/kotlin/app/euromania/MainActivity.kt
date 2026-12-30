package app.euromania

import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/** Tells the app its own version and installs a newer one. See lib/update.dart. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "euromania/update").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> result.success(mapOf("version" to packageManager.getPackageInfo(packageName, 0).versionName, "store" to (installer() == "com.android.vending")))
                    "install" -> install(File(call.arguments as String), result)
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "euromania/files").setMethodCallHandler { call, result ->
            if (call.method == "save") save(File(call.argument<String>("path")!!), call.argument<String>("name")!!, result) else result.notImplemented()
        }
    }

    private var saving: Pair<File, MethodChannel.Result>? = null

    /** Asks where to leave a copy of a file. Answers whether it was left anywhere. */
    private fun save(file: File, name: String, result: MethodChannel.Result) {
        saving?.second?.success(false)
        saving = file to result
        try { @Suppress("DEPRECATION") startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/zip").putExtra(Intent.EXTRA_TITLE, name), SAVE) }
        catch (e: Exception) { saving = null; result.error("save", e.message, null) }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE) { @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data); return }
        val (file, result) = saving ?: return
        saving = null
        val to = data?.data
        if (resultCode != RESULT_OK || to == null) { result.success(false); return }
        thread {
            val problem = try { contentResolver.openOutputStream(to, "w")!!.use { out -> file.inputStream().use { it.copyTo(out) } }; null } catch (e: Exception) { e.message ?: e.toString() }
            runOnUiThread { if (problem == null) result.success(true) else result.error("save", problem, null) }
        }
    }

    private fun installer(): String? = try {
        if (Build.VERSION.SDK_INT >= 30) packageManager.getInstallSourceInfo(packageName).installingPackageName
        else @Suppress("DEPRECATION") packageManager.getInstallerPackageName(packageName)
    } catch (_: Exception) { null }

    private fun install(file: File, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            result.success("permission")
            return
        }
        thread {
            val problem = try { hand(file); null } catch (e: Exception) { e.message ?: e.toString() }
            runOnUiThread { if (problem == null) result.success("asked") else result.error("install", problem, null) }
        }
    }

    /** Gives the file to Android, which answers through [onNewIntent]. Only an update of this very app is accepted. */
    private fun hand(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply { setAppPackageName(packageName); setSize(file.length()) }
        installer.openSession(installer.createSession(params)).use { session ->
            session.openWrite("app", 0, file.length()).use { out -> file.inputStream().use { it.copyTo(out) }; session.fsync(out) }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            session.commit(PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java).setAction(ANSWER), flags).intentSender)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != ANSWER) return
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val ask = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java) else @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_INTENT)
                if (ask != null) startActivity(ask)
            }
            PackageInstaller.STATUS_SUCCESS, PackageInstaller.STATUS_FAILURE_ABORTED -> {}
            else -> channel?.invokeMethod("failed", intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "")
        }
    }

    private companion object { const val ANSWER = "app.euromania.INSTALL_ANSWER"; const val SAVE = 7301 }
}
