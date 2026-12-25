package com.example.library_management

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID

/**
 * FlutterFragmentActivity حتى يعمل local_auth (بصمة/وجه) على أندرويد،
 * مع قناة الطباعة عبر البلوتوث الكلاسيكي (SPP) لطابعات ESC/POS الحرارية،
 * وقناة النسخ الاحتياطي في مجلد التنزيلات العام،
 * وقناة تثبيت تحديثات التطبيق (APK من GitHub Releases).
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "pally/library_management/bluetooth_printer"
    private val backupChannelName = "pally/library_management/public_backup"
    private val updateChannelName = "pally/library_management/app_update"
    private val quickActionsChannelName = "pally/library_management/quick_actions"
    private val deepLinkChannelName = "pally/library_management/deep_link"
    private val deviceIdChannelName = "pally/library_management/device_id"
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private var socket: BluetoothSocket? = null
    private var quickActionsChannel: MethodChannel? = null
    private var pendingShortcutAction: String? = null
    private var deepLinkChannel: MethodChannel? = null
    private var pendingDeepLink: String? = null

    companion object {
        const val EXTRA_SHORTCUT_ACTION = "pally_shortcut"
        const val ACTION_OPEN_ATTENDANCE = "com.example.library_management.action.OPEN_ATTENDANCE"
    }

    private val backupFolder = "LibraryManagerBackups"
    private val backupPrefix = "library_backup_"
    private val backupRequestCode = 9010
    private var pendingSaveName: String? = null
    private var pendingSaveContent: String? = null
    private var pendingSaveResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // اختصار «تسجيل الحضور» من الشاشة الرئيسية: نقرأ الأمر من الـ intent ونسلّمه لـ Flutter.
        pendingShortcutAction = readShortcutAction(intent) ?: pendingShortcutAction
        consumeShortcutIntent(intent)
        val quickActions = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, quickActionsChannelName)
        quickActionsChannel = quickActions
        quickActions.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeInitialAction" -> {
                    val action = pendingShortcutAction
                    pendingShortcutAction = null
                    result.success(action)
                }
                else -> result.notImplemented()
            }
        }
        // رابط pallylm://hub?url=...&pin=... (تشغيل بارد: من intent الافتتاح)
        pendingDeepLink = extractHubDeepLink(intent) ?: pendingDeepLink
        val dlChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deepLinkChannelName)
        deepLinkChannel = dlChannel
        dlChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> {
                    val link = pendingDeepLink
                    pendingDeepLink = null
                    result.success(link)
                }
                "clearPending" -> {
                    pendingDeepLink = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(BluetoothAdapter.getDefaultAdapter() != null)
                    "listDevices" -> result.success(listDevices())
                    "connect" -> {
                        val address = call.argument<String>("address")
                        if (address.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            result.success(connect(address))
                        }
                    }
                    "write" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("NO_DATA", "BLUETOOTH_FAILED", null)
                        } else {
                            write(bytes, result)
                        }
                    }
                    "disconnect" -> {
                        disconnectSocket()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backupChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveBackup" -> {
                        val name = call.argument<String>("name") ?: ""
                        val content = call.argument<String>("content") ?: ""
                        savePublicBackup(name, content, result)
                    }
                    "listBackups" -> result.success(listPublicBackups())
                    "readBackup" -> {
                        val path = call.argument<String>("path") ?: ""
                        try {
                            result.success(readPublicBackup(path))
                        } catch (e: Exception) {
                            result.error("READ_FAILED", e.message ?: "read failed", null)
                        }
                    }
                    "deleteBackup" -> {
                        val path = call.argument<String>("path") ?: ""
                        try {
                            result.success(deletePublicBackup(path))
                        } catch (e: Exception) {
                            result.error("DELETE_FAILED", e.message ?: "delete failed", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // معرّف الجهاز لربط الاشتراك بالجهاز (ANDROID_ID: ثابت للتطبيق على نفس الجهاز).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceIdChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "androidId" -> result.success(
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
                    )
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> result.success(canInstallPackages())
                    "openInstallPermissionSettings" -> result.success(openInstallPermissionSettings())
                    "installApk" -> {
                        val path = call.argument<String>("path") ?: ""
                        try {
                            installApk(path)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_FAILED", e.message ?: "install failed", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun readShortcutAction(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action == ACTION_OPEN_ATTENDANCE) return "attendance"
        val extra = intent.getStringExtra(EXTRA_SHORTCUT_ACTION)
        if (extra == "attendance") return "attendance"
        return null
    }

    private fun consumeShortcutIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.hasExtra(EXTRA_SHORTCUT_ACTION)) intent.removeExtra(EXTRA_SHORTCUT_ACTION)
        if (intent.action == ACTION_OPEN_ATTENDANCE) intent.action = Intent.ACTION_MAIN
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = readShortcutAction(intent)
        if (action != null) {
            consumeShortcutIntent(intent)
            pendingShortcutAction = action
            val channel = quickActionsChannel
            if (channel != null) {
                channel.invokeMethod("onShortcut", action)
            }
        }
        val link = extractHubDeepLink(intent)
        if (link != null) {
            val channel = deepLinkChannel
            if (channel != null) {
                channel.invokeMethod("onDeepLink", link)
            } else {
                pendingDeepLink = link
            }
        }
    }

    private fun extractHubDeepLink(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (data.scheme?.lowercase() != "pallylm") return null
        if (data.host?.lowercase() != "hub") return null
        return data.toString()
    }

    private fun canInstallPackages(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return packageManager.canRequestPackageInstalls()
    }

    private fun openInstallPermissionSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            )
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun installApk(path: String) {
        val file = File(path)
        if (!file.exists()) throw IOException("APK_NOT_FOUND")
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun hasBackupStoragePermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return true
        return checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
    }

    private fun savePublicBackup(name: String, content: String, result: MethodChannel.Result) {
        if (!hasBackupStoragePermission()) {
            pendingSaveName = name
            pendingSaveContent = content
            pendingSaveResult = result
            requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), backupRequestCode)
            return
        }
        doSavePublicBackup(name, content, result)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == backupRequestCode) {
            val result = pendingSaveResult
            val name = pendingSaveName
            val content = pendingSaveContent
            pendingSaveResult = null
            pendingSaveName = null
            pendingSaveContent = null
            if (result == null || name == null || content == null) return
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                doSavePublicBackup(name, content, result)
            } else {
                result.error("PERMISSION_REQUIRED", "Storage permission needed", null)
            }
        }
    }

    private fun doSavePublicBackup(name: String, content: String, result: MethodChannel.Result) {
        try {
            val bytes = content.toByteArray(Charsets.UTF_8)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, "application/json")
                    put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/" + backupFolder)
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                if (uri == null) {
                    result.error("SAVE_FAILED", "Could not create file", null)
                    return
                }
                contentResolver.openOutputStream(uri)?.use { out -> out.write(bytes) }
                result.success(
                    mapOf(
                        "name" to name,
                        "path" to uri.toString(),
                        "size" to bytes.size.toLong(),
                        "modified" to System.currentTimeMillis()
                    )
                )
            } else {
                @Suppress("DEPRECATION")
                val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), backupFolder)
                if (!dir.exists()) dir.mkdirs()
                val file = File(dir, name)
                file.writeText(content, Charsets.UTF_8)
                result.success(
                    mapOf(
                        "name" to name,
                        "path" to file.absolutePath,
                        "size" to file.length(),
                        "modified" to file.lastModified()
                    )
                )
            }
        } catch (e: Exception) {
            result.error("SAVE_FAILED", e.message ?: "save failed", null)
        }
    }

    private fun listPublicBackups(): List<Map<String, Any>> {
        val items = ArrayList<Map<String, Any>>()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val projection = arrayOf(
                    MediaStore.Downloads._ID,
                    MediaStore.Downloads.DISPLAY_NAME,
                    MediaStore.Downloads.SIZE,
                    MediaStore.Downloads.DATE_MODIFIED
                )
                val selection = MediaStore.Downloads.RELATIVE_PATH + " LIKE ? AND " +
                    MediaStore.Downloads.DISPLAY_NAME + " LIKE ?"
                val args = arrayOf("%$backupFolder%", "$backupPrefix%")
                contentResolver.query(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    projection,
                    selection,
                    args,
                    null
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID)
                    val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads.DISPLAY_NAME)
                    val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads.SIZE)
                    val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads.DATE_MODIFIED)
                    while (cursor.moveToNext()) {
                        val id = cursor.getLong(idCol)
                        val name = cursor.getString(nameCol) ?: continue
                        if (!name.startsWith(backupPrefix)) continue
                        val uri = ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, id)
                        items.add(
                            mapOf(
                                "name" to name,
                                "path" to uri.toString(),
                                "size" to cursor.getLong(sizeCol),
                                "modified" to cursor.getLong(dateCol) * 1000L
                            )
                        )
                    }
                }
            } else {
                @Suppress("DEPRECATION")
                val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), backupFolder)
                if (dir.exists() && dir.isDirectory) {
                    val files = dir.listFiles() ?: emptyArray()
                    for (file in files) {
                        if (file.isFile && file.name.startsWith(backupPrefix)) {
                            items.add(
                                mapOf(
                                    "name" to file.name,
                                    "path" to file.absolutePath,
                                    "size" to file.length(),
                                    "modified" to file.lastModified()
                                )
                            )
                        }
                    }
                }
            }
        } catch (e: Exception) {
            // نرجع اللي اتبنى لحد الآن.
        }
        return items
    }

    private fun readPublicBackup(path: String): String {
        if (path.startsWith("content://")) {
            val stream = contentResolver.openInputStream(Uri.parse(path)) ?: return ""
            return stream.use { it.readBytes().toString(Charsets.UTF_8) }
        }
        return File(path).readText(Charsets.UTF_8)
    }

    private fun deletePublicBackup(path: String): Boolean {
        if (path.startsWith("content://")) {
            return contentResolver.delete(Uri.parse(path), null, null) > 0
        }
        val file = File(path)
        return if (file.exists()) file.delete() else true
    }

    private fun hasConnectPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
    }

    private fun listDevices(): List<Map<String, String>> {
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: return emptyList()
        if (!hasConnectPermission()) {
            requestPermissions(
                arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN),
                9001
            )
            return emptyList()
        }
        val paired: Set<BluetoothDevice> = try {
            adapter.bondedDevices ?: emptySet()
        } catch (e: SecurityException) {
            return emptyList()
        }
        val devices = ArrayList<Map<String, String>>()
        for (device in paired) {
            devices.add(
                mapOf(
                    "name" to (device.name ?: ""),
                    "address" to device.address
                )
            )
        }
        return devices
    }

    private fun connect(address: String): Boolean {
        disconnectSocket()
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: return false
        if (!hasConnectPermission()) {
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 9002)
            return false
        }
        return try {
            val device = adapter.getRemoteDevice(address)
            adapter.cancelDiscovery()
            val newSocket = device.createRfcommSocketToServiceRecord(sppUuid)
            newSocket.connect()
            socket = newSocket
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun write(bytes: ByteArray, result: MethodChannel.Result) {
        val current = socket
        if (current == null || !current.isConnected) {
            result.error("NOT_CONNECTED", "BLUETOOTH_NOT_CONNECTED", null)
            return
        }
        try {
            val out = current.outputStream
            out.write(bytes)
            out.flush()
            result.success(true)
        } catch (e: IOException) {
            disconnectSocket()
            result.error("WRITE_FAILED", "BLUETOOTH_FAILED", null)
        }
    }

    private fun disconnectSocket() {
        try {
            socket?.close()
        } catch (e: Exception) {
            // تجاهل
        }
        socket = null
    }

    override fun onDestroy() {
        disconnectSocket()
        super.onDestroy()
    }
}
