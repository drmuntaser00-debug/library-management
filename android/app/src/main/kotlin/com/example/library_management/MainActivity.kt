package com.example.library_management

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID

/**
 * FlutterFragmentActivity حتى يعمل local_auth (بصمة/وجه) على أندرويد،
 * مع قناة الطباعة عبر البلوتوث الكلاسيكي (SPP) لطابعات ESC/POS الحرارية.
 * أي استدعاء على منصة أخرى يرجع MissingPluginException ويتم التعامل معه
 * في Dart كـ BLUETOOTH_UNSUPPORTED.
 */
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "pally/library_management/bluetooth_printer"
    private val sppUuid: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    private var socket: BluetoothSocket? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
