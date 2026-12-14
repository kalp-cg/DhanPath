package com.dhanpath.tracker

import android.Manifest
import android.app.ActivityManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/** Everything on this phone that can stop a DhanPath alert, and how to fix it. */
object DeliveryStatus {

    fun read(context: Context): Map<String, Any> {
        val blockedChannels = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = context.getSystemService(NotificationManager::class.java)
            manager.notificationChannels
                .filter { it.importance == NotificationManager.IMPORTANCE_NONE }
                .map { it.name.toString() }
        } else emptyList()
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val activity = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return mapOf(
            "notificationsEnabled" to NotificationManagerCompat.from(context).areNotificationsEnabled(),
            "blockedChannels" to blockedChannels,
            "smsGranted" to (granted(context, Manifest.permission.RECEIVE_SMS) &&
                granted(context, Manifest.permission.READ_SMS)),
            "listenerGranted" to PushNotificationInterceptorService.isPermissionGranted(context),
            "listenerRunning" to (PushNotificationInterceptorService.instance != null),
            "batteryUnrestricted" to power.isIgnoringBatteryOptimizations(context.packageName),
            "backgroundRestricted" to
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && activity.isBackgroundRestricted),
            "needsAutostart" to (autostartScreens() != null)
        )
    }

    private fun granted(context: Context, permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    fun openNotificationSettings(context: Context) {
        val screen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        } else null
        openFirst(context, listOfNotNull(screen))
    }

    fun openAutostartSettings(context: Context) = openFirst(
        context,
        autostartScreens().orEmpty().map { (pkg, cls) -> Intent().setComponent(ComponentName(pkg, cls)) }
    )

    /**
     * Phone makers whose own "autostart" switch is off by default and stops an
     * app from waking for an SMS. The screens are undocumented and move between
     * versions, so a missing one falls back to App info. Null on other phones.
     */
    private fun autostartScreens(): List<Pair<String, String>>? {
        val maker = "${Build.MANUFACTURER} ${Build.BRAND}".lowercase()
        fun made(vararg names: String) = names.any { it in maker }
        return when {
            made("vivo", "iqoo") -> listOf(
                "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager"
            )
            made("xiaomi", "redmi", "poco") -> listOf(
                "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity"
            )
            made("oppo", "realme", "oneplus") -> listOf(
                "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
                "com.oneplus.security" to "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"
            )
            made("huawei", "honor") -> listOf(
                "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"
            )
            made("tecno", "infinix", "itel") -> listOf(
                "com.transsion.phonemaster" to "com.cyin.himgr.autostart.AutoStartActivity"
            )
            else -> null
        }
    }

    private fun openFirst(context: Context, screens: List<Intent>) {
        val appInfo = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
            .setData(Uri.fromParts("package", context.packageName, null))
        for (screen in screens + appInfo) {
            try {
                context.startActivity(screen.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return
            } catch (_: Exception) {
                // Not on this phone or not open to other apps: try the next one.
            }
        }
    }
}
