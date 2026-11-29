package com.acuyet.app

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal

object Bio {
    fun authenticate(a: Activity, onOk: () -> Unit, onFail: () -> Unit) {
        val b = BiometricPrompt.Builder(a).setTitle("Buka Acuyet")
        if (Build.VERSION.SDK_INT >= 30) {
            b.setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
        } else {
            b.setNegativeButton("Batal", a.mainExecutor) { _, _ -> onFail() }
        }
        b.build().authenticate(
            CancellationSignal(), a.mainExecutor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) {
                    onOk()
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                    onFail()
                }
            }
        )
    }
}

object Notifier {
    private const val CH = "agent"

    fun done(ctx: Context, title: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CH, "Agent selesai", NotificationManager.IMPORTANCE_DEFAULT)
        )
        val pi = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE
        )
        val n = Notification.Builder(ctx, CH)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle("Agent selesai")
            .setContentText(title)
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify(title.hashCode(), n)
    }
}
