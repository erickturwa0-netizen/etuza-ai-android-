package com.etuza.ai

import android.content.Intent
import android.content.pm.PackageInfo
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "etuza.ai/updater"

    @Suppress("DEPRECATION")
    private fun installedPackageInfo(): PackageInfo {
        return packageManager.getPackageInfo(packageName, 0)
    }

    @Suppress("DEPRECATION")
    private fun installedVersionCode(info: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            info.versionCode.toLong()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBaseApkPath" -> result.success(applicationInfo.sourceDir)
                "getInstalledVersionInfo" -> {
                    try {
                        val info = installedPackageInfo()
                        result.success(
                            mapOf(
                                "versionName" to (info.versionName ?: ""),
                                "versionCode" to installedVersionCode(info)
                            )
                        )
                    } catch (error: Exception) {
                        result.error("VERSION_READ_FAILED", error.message, null)
                    }
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank() || !File(path).exists()) {
                        result.error("APK_MISSING", "APK haijapatikana.", null)
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                        val settings = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                        settings.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(settings)
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val apkUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", File(path))
                    val install = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(apkUri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    startActivity(install)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
