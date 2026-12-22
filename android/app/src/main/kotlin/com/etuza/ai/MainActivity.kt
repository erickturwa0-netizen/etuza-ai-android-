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
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val updaterChannelName = "etuza.ai/updater"
    private val agentChannelName = "etuza.ai/agent"
    private val readCommands = setOf(
        "ls", "cat", "head", "tail", "grep", "find", "stat", "du", "df",
        "date", "whoami", "id", "uname"
    )
    private val writeCommands = setOf("mkdir", "touch", "cp", "mv", "rm")
    private val maxOutputBytes = 12 * 1024
    private val commandTimeoutSeconds = 20L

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, agentChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAgentWorkspacePath" -> {
                        try {
                            result.success(agentWorkspace().absolutePath)
                        } catch (error: Exception) {
                            result.error("AGENT_WORKSPACE_FAILED", error.message, null)
                        }
                    }
                    "runAgentCommand" -> {
                        val command = call.argument<String>("command").orEmpty()
                        val confirmed = call.argument<Boolean>("confirmed") == true
                        Thread {
                            val output = runAgentCommand(command, confirmed)
                            runOnUiThread { result.success(output) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun agentWorkspace(): File {
        val root = File(filesDir, "agent-workspace")
        if (!root.exists() && !root.mkdirs()) {
            throw IllegalStateException("Imeshindikana kuunda ETUZA agent workspace.")
        }
        return root.canonicalFile
    }

    private fun tokenizeCommand(raw: String): List<String>? {
        if (raw.isBlank() || raw.length > 1200) return null
        // No shell metacharacters, command chaining, substitutions, redirects, or line breaks.
        if (raw.any { it == '\n' || it == '\r' || it == '\u0000' || it in charArrayOf(';', '&', '|', '<', '>', '`', '$', '(', ')', '{', '}', '[', ']', '\\') }) {
            return null
        }

        val tokens = mutableListOf<String>()
        val current = StringBuilder()
        var quote: Char? = null
        var started = false
        for (character in raw) {
            if (quote != null) {
                if (character == quote) {
                    quote = null
                } else {
                    current.append(character)
                }
            } else {
                when {
                    character == '"' || character == '\'' -> {
                        quote = character
                        started = true
                    }
                    character.isWhitespace() -> {
                        if (started) {
                            tokens.add(current.toString())
                            current.setLength(0)
                            started = false
                        }
                    }
                    else -> {
                        current.append(character)
                        started = true
                    }
                }
            }
            if (current.length > 300) return null
        }
        if (quote != null) return null
        if (started) tokens.add(current.toString())
        if (tokens.isEmpty() || tokens.size > 32 || tokens.any { it.isBlank() }) return null
        return tokens
    }

    private fun canonicalWorkspacePath(root: File, raw: String): File? {
        if (raw.isBlank() || raw == "-" || raw.startsWith("/") || raw.contains("\u0000")) return null
        val candidate = File(root, raw).canonicalFile
        val rootPath = root.canonicalPath
        val candidatePath = candidate.canonicalPath
        if (candidatePath != rootPath && !candidatePath.startsWith(rootPath + File.separator)) return null
        return candidate
    }

    private fun validatePathArguments(binary: String, args: List<String>, root: File): String? {
        when (binary) {
            "cp", "mv", "touch" -> {
                if (args.any { it.startsWith("-") }) {
                    return "$binary inaruhusiwa bila options; toa njia za mafaili moja kwa moja."
                }
            }
            "grep" -> {
                if (args.any { it == "-f" || it == "--file" || it.startsWith("--file=") }) {
                    return "grep -f/--file imezuiwa ili isiweze kusoma pattern file nje ya workspace."
                }
            }
            "find" -> {
                if (args.any {
                    it == "-exec" || it == "-execdir" || it == "-delete" ||
                    it == "-files0-from" || it.startsWith("-files0-from=") ||
                    it == "-fprint" || it == "-fprint0" || it == "-fprintf"
                }) {
                    return "find -exec, -delete na file-input/output options haziruhusiwi."
                }
            }
            "du" -> {
                if (args.any {
                    it == "--files0-from" || it.startsWith("--files0-from=") ||
                    it == "--exclude-from" || it.startsWith("--exclude-from=") || it == "-X"
                }) {
                    return "du file-list options zimezuiwa nje ya ETUZA workspace."
                }
            }
        }

        val nonOptions = args.filterNot { it.startsWith("-") || it == "--" }
        val paths = when (binary) {
            "grep" -> if (nonOptions.size > 1) nonOptions.drop(1) else emptyList()
            "find" -> nonOptions.take(1)
            "cp", "mv" -> nonOptions.takeLast(2)
            "ls", "cat", "head", "tail", "stat", "du", "mkdir", "touch", "rm" -> nonOptions
            "df" -> nonOptions
            else -> emptyList()
        }
        for (path in paths) {
            if (canonicalWorkspacePath(root, path) == null) {
                return "Njia ya faili imetoka nje ya ETUZA agent workspace: $path"
            }
        }
        return null
    }

    private fun readBounded(input: InputStream, output: StringBuilder, truncated: AtomicBoolean) {
        input.use { stream ->
            val buffer = ByteArray(2048)
            var total = 0
            while (true) {
                val count = stream.read(buffer)
                if (count < 0) break
                val remaining = maxOutputBytes - total
                if (remaining > 0) {
                    val writeCount = minOf(count, remaining)
                    output.append(String(buffer, 0, writeCount, Charsets.UTF_8))
                    total += writeCount
                }
                if (count > remaining) truncated.set(true)
            }
        }
    }

    private fun runAgentCommand(rawCommand: String, confirmed: Boolean): Map<String, Any?> {
        val tokens = tokenizeCommand(rawCommand)
            ?: return mapOf("success" to false, "error" to "Command haikubaliki. Tumia amri moja bila pipes, redirects au command chaining.")
        val binary = tokens.first()
        val args = tokens.drop(1)
        if (binary == "pwd") {
            if (args.isNotEmpty()) return mapOf("success" to false, "error" to "pwd haikubali arguments.")
            return mapOf("success" to true, "stdout" to agentWorkspace().absolutePath + "\n", "stderr" to "", "exitCode" to 0, "durationMs" to 0, "cwd" to agentWorkspace().absolutePath)
        }
        if (binary == "getprop") {
            val allowedProperties = setOf(
                "ro.product.model",
                "ro.product.manufacturer",
                "ro.build.version.release",
                "ro.build.version.sdk",
                "ro.build.version.security_patch"
            )
            if (args.size != 1 || args[0] !in allowedProperties) {
                return mapOf("success" to false, "error" to "getprop inaruhusiwa kwa taarifa za kawaida za Android pekee: " + allowedProperties.joinToString(", "))
            }
        } else if (binary !in readCommands && binary !in writeCommands) {
            return mapOf("success" to false, "error" to "Command hii haipo kwenye allowlist ya ETUZA device tools: $binary")
        }

        if (binary in writeCommands && !confirmed) {
            return mapOf("success" to false, "code" to "CONFIRMATION_REQUIRED", "error" to "Amri ya kubadilisha mafaili inahitaji uthibitisho wa mtumiaji.")
        }
        if (binary == "date" && args.any { it == "-s" || it == "--set" }) {
            return mapOf("success" to false, "error" to "Kubadilisha saa/tarehe ya Android hakuruhusiwi.")
        }
        if (binary == "rm" && args.any { it == "-r" || it == "-R" || it == "--recursive" }) {
            return mapOf("success" to false, "error" to "rm recursive imezuiwa. Futa faili moja moja ndani ya workspace pekee.")
        }
        if (binary == "find" && args.any { it == "-exec" || it == "-execdir" || it == "-delete" }) {
            return mapOf("success" to false, "error" to "find -exec na -delete haziruhusiwi.")
        }

        val root = try {
            agentWorkspace()
        } catch (error: Exception) {
            return mapOf("success" to false, "error" to (error.message ?: "Workspace unavailable"))
        }
        val pathError = validatePathArguments(binary, args, root)
        if (pathError != null) return mapOf("success" to false, "error" to pathError)

        val startedAt = System.currentTimeMillis()
        var process: Process? = null
        val stdout = StringBuilder()
        val stderr = StringBuilder()
        val stdoutTruncated = AtomicBoolean(false)
        val stderrTruncated = AtomicBoolean(false)
        try {
            val running = ProcessBuilder(tokens)
                .directory(root)
                .redirectErrorStream(false)
                .start()
            process = running
            val outThread = Thread { readBounded(running.inputStream, stdout, stdoutTruncated) }
            val errThread = Thread { readBounded(running.errorStream, stderr, stderrTruncated) }
            outThread.start()
            errThread.start()
            val finished = running.waitFor(commandTimeoutSeconds, TimeUnit.SECONDS)
            if (!finished) {
                running.destroyForcibly()
                outThread.join(1000)
                errThread.join(1000)
                return mapOf(
                    "success" to false,
                    "code" to "COMMAND_TIMEOUT",
                    "error" to "Command imezidi kikomo cha sekunde $commandTimeoutSeconds.",
                    "stdout" to stdout.toString(),
                    "stderr" to stderr.toString(),
                    "durationMs" to (System.currentTimeMillis() - startedAt),
                    "cwd" to root.absolutePath
                )
            }
            outThread.join(1000)
            errThread.join(1000)
            val exitCode = running.exitValue()
            return mapOf(
                "success" to (exitCode == 0),
                "stdout" to stdout.toString(),
                "stderr" to stderr.toString(),
                "exitCode" to exitCode,
                "durationMs" to (System.currentTimeMillis() - startedAt),
                "cwd" to root.absolutePath,
                "outputTruncated" to (stdoutTruncated.get() || stderrTruncated.get())
            )
        } catch (error: Exception) {
            process?.destroyForcibly()
            return mapOf(
                "success" to false,
                "error" to ("Command haikuendeshwa: " + (error.message ?: "unknown error")).take(500),
                "durationMs" to (System.currentTimeMillis() - startedAt),
                "cwd" to root.absolutePath
            )
        }
    }
}
