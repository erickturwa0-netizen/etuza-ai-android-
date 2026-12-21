package com.etuza.ai

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.etuza.ai.sms.SmsMessageStore
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "etuza.ai/updater"
    private val smsChannelName = "etuza.ai/sms"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBaseApkPath" -> result.success(applicationInfo.sourceDir)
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, smsChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDefaultSmsApp" -> result.success(Telephony.Sms.getDefaultSmsPackage(this) == packageName)
                "getMessages" -> {
                    try {
                        SmsMessageStore(applicationContext).use { store ->
                            result.success(store.recent().map { message ->
                                mapOf(
                                    "id" to message.id,
                                    "address" to message.address,
                                    "body" to message.body,
                                    "timestamp" to message.timestamp,
                                    "incoming" to message.incoming,
                                    "status" to message.status
                                )
                            })
                        }
                    } catch (error: Exception) {
                        result.error("SMS_READ_FAILED", "Imeshindikana kusoma SMS zilizohifadhiwa.", null)
                    }
                }
                "sendSms" -> {
                    val address = call.argument<String>("address")?.trim().orEmpty()
                    val body = call.argument<String>("body")?.trim().orEmpty()
                    if (Telephony.Sms.getDefaultSmsPackage(this) != packageName) {
                        result.error("NOT_DEFAULT_SMS", "Chagua ETUZA AI kuwa programu ya SMS kwanza.", null)
                    } else if (address.isBlank() || body.isBlank()) {
                        result.error("INVALID_SMS", "Namba na ujumbe vinahitajika.", null)
                    } else if (ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
                        result.error("SMS_PERMISSION_MISSING", "Ruhusa ya kutuma SMS haipo.", null)
                    } else {
                        try {
                            val smsManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) getSystemService(SmsManager::class.java) else SmsManager.getDefault()
                            val parts = smsManager.divideMessage(body)
                            if (parts.size == 1) smsManager.sendTextMessage(address, null, body, null, null)
                            else smsManager.sendMultipartTextMessage(address, null, parts, null, null)
                            SmsMessageStore(applicationContext).use { store ->
                                store.insert(address, body, System.currentTimeMillis(), incoming = false, status = "submitted")
                            }
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("SMS_SEND_FAILED", "Imeshindikana kutuma SMS.", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
