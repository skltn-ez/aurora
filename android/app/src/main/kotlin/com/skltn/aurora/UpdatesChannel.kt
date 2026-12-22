package com.skltn.aurora

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/**
 * The native half of in-app updates, on the `com.skltn.aurora/updates`
 * channel. PackageManager does the APK checks; FileProvider hands the
 * verified file to Android's installer.
 */
class UpdatesChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "inspectApk" -> {
                    val path = call.arguments as? String
                    result.success(path?.let { signatureOfArchive(it) })
                }
                "installedApp" -> result.success(installedSignature())
                "canInstallUnknownApps" ->
                    result.success(context.packageManager.canRequestPackageInstalls())
                "isOnWifi" -> result.success(isOnWifi())
                "openInstallSettings" -> {
                    openInstallSettings()
                    result.success(null)
                }
                "launchInstall" -> {
                    val path = call.arguments as? String
                    if (path == null) {
                        result.error("bad_args", "launchInstall needs a path", null)
                    } else {
                        launchInstall(path)
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("updates_failed", e.message, null)
        }
    }

    // ---- PackageManager checks -------------------------------------------

    private fun signatureOfArchive(path: String): Map<String, Any>? {
        val info = packageArchiveInfo(path) ?: return null
        val signer = signingCertificates(info).firstOrNull() ?: return null
        return signatureMap(info, signer)
    }

    private fun installedSignature(): Map<String, Any>? {
        val info = installedPackageInfo() ?: return null
        val signer = signingCertificates(info).firstOrNull() ?: return null
        return signatureMap(info, signer)
    }

    private fun signatureMap(
        info: PackageInfo,
        signer: android.content.pm.Signature,
    ): Map<String, Any> {
        val digest = MessageDigest.getInstance("SHA-256").digest(signer.toByteArray())
        val hex = digest.joinToString("") { "%02x".format(it) }
        return mapOf(
            "packageName" to info.packageName,
            "versionName" to (info.versionName ?: ""),
            "versionCode" to versionCodeOf(info),
            "signerSha256" to hex,
        )
    }

    private fun versionCodeOf(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    private fun packageArchiveInfo(path: String): PackageInfo? {
        val pm = context.packageManager
        return if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageArchiveInfo(
                path,
                PackageManager.PackageInfoFlags.of(PackageManager.GET_SIGNING_CERTIFICATES.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageArchiveInfo(
                path,
                PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES,
            )
        }
    }

    private fun installedPackageInfo(): PackageInfo? {
        val pm = context.packageManager
        return if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageInfo(
                context.packageName,
                PackageManager.PackageInfoFlags.of(PackageManager.GET_SIGNING_CERTIFICATES.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(
                context.packageName,
                PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES,
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun signingCertificates(info: PackageInfo): List<android.content.pm.Signature> {
        if (Build.VERSION.SDK_INT >= 28) {
            val signingInfo = info.signingInfo ?: return emptyList()
            signingInfo.apkContentsSigners?.let { return it.toList() }
            signingInfo.signingCertificateHistory?.let { return it.toList() }
            return emptyList()
        }
        return info.signatures?.toList() ?: emptyList()
    }

    // ---- Network ----------------------------------------------------------

    private fun isOnWifi(): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        val network = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(network) ?: return false
        return caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
    }

    // ---- Install handoff ---------------------------------------------------

    private fun openInstallSettings() {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    private fun launchInstall(path: String) {
        val file = File(path)
        require(file.isFile) { "APK not found: $path" }
        val uri = FileProvider.getUriForFile(context, PROVIDER_AUTHORITY, file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }

    companion object {
        const val CHANNEL = "com.skltn.aurora/updates"
        const val PROVIDER_AUTHORITY = "com.skltn.aurora.updates"
    }
}
