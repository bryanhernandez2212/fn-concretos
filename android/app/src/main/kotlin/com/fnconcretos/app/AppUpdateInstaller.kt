package com.fnconcretos.app

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

/**
 * Lado nativo del actualizador in-app (lib/updates/app_update_service.dart):
 * lee la versión instalada, consulta/abre el permiso de "instalar apps de
 * origen desconocido" y lanza el instalador de paquetes de Android para el
 * APK descargado.
 *
 * Instalar un APK fuera de Google Play no se puede hacer desde Dart: solo un
 * Intent ACTION_VIEW con una `content://` URI (FileProvider) hace que Android
 * muestre su propio diálogo de instalación, reutilizando el instalador nativo
 * y el prompt del sistema. Mismo patrón MethodChannel que
 * [NavigationLiveUpdateManager].
 */
object AppUpdateInstaller {
    /** Debe coincidir con el `android:authorities` del <provider> del manifest. */
    private fun authority(context: Context) = "${context.packageName}.fileprovider"

    /**
     * `versionName`/`versionCode` de la app instalada, para compararlos con lo
     * publicado por el backend.
     */
    fun installedVersion(context: Context): Map<String, Any> {
        val pm = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(context.packageName, android.content.pm.PackageManager.PackageInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0)
        }
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
        return mapOf(
            "versionName" to (info.versionName ?: ""),
            // Dart lo trata como int; longVersionCode cabe en int para los
            // valores que usa esta app (versionCode del build.gradle).
            "versionCode" to versionCode,
        )
    }

    /**
     * Si el usuario ya autorizó instalar apps de origen desconocido para esta
     * app (Android 8+). En versiones anteriores no existe el permiso y siempre
     * es `true`.
     */
    fun canRequestPackageInstalls(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    /**
     * Abre la pantalla del sistema donde el usuario concede "instalar apps
     * desconocidas" para esta app. Al volver, el diálogo reintenta la
     * instalación sin re-descargar (el APK ya quedó verificado en caché).
     */
    fun openInstallSettings(context: Context) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            )
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS)
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    /**
     * Lanza el instalador nativo de Android para [path]. El archivo se expone
     * con FileProvider (nunca un `file://` directo, prohibido desde Android 7)
     * y solo se concede lectura a la app que recibe el Intent.
     */
    fun install(context: Context, path: String): Boolean {
        val apk = File(path)
        if (!apk.exists()) return false
        val uri = FileProvider.getUriForFile(context, authority(context), apk)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            // Contexto no-Activity (MethodChannel) ⇒ hace falta NEW_TASK.
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
        return true
    }
}
