// File: MainActivity.kt
package com.yourpackage.touchrebootapp

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

class MainActivity : AppCompatActivity() {

    private lateinit var statusText: TextView
    private lateinit var rebootButton: Button
    private val REQUEST_PERMISSIONS = 1001

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        statusText = findViewById(R.id.status_text)
        rebootButton = findViewById(R.id.reboot_button)

        checkAndRequestPermissions()

        rebootButton.setOnClickListener {
            // CRITICAL: This will only show a dialog, not reboot automatically (See README)
            Toast.makeText(this, "ACTION REQUIRED: Please manually confirm reboot via system dialog.", Toast.LENGTH_LONG).show()
            // TODO: Implement Intent to open Power Menu or show a custom alert prompting manual reboot
        }

        // Initial status check
        checkTouchStatus()
    }

    private fun checkAndRequestPermissions() {
        val permissions = arrayOf(
            Manifest.permission.SYSTEM_ALERT_WINDOW,
            Manifest.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
        )

        val missingPermissions = permissions.filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }

        if (missingPermissions.isNotEmpty()) {
            ActivityCompat.requestPermissions(this, missingPermissions.toTypedArray(), REQUEST_PERMISSIONS)
        } else {
            // Request for battery optimization ignore must be done via setting, not permission check
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val packageName = packageName
                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.P) {
                    // Android P+ requires specific package ignore intent
                    val intent = Intent(android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    intent.setData(Uri.parse("package:$packageName"))
                    startActivity(intent)
                } else {
                    // Older Android versions
                    val intent = Intent(android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    startActivity(intent)
                }
            }
        }
    }

    private fun checkTouchStatus() {
        // TODO: Use Android's InputManager to check for SOURCE_TOUCHSCREEN devices
        // For now, rely on the Service/Monitor for real-time status
        statusText.text = "Checking Touch Status... (Check Service Logs)"
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_PERMISSIONS) {
            if (grantResults.all { it == PackageManager.PERMISSION_GRANTED }) {
                Toast.makeText(this, "Permissions granted. Starting service.", Toast.LENGTH_SHORT).show()
                startTouchMonitorService()
            } else {
                Toast.makeText(this, "Permissions denied. App functionality limited.", Toast.LENGTH_LONG).show()
            }
        }
    }

    private fun startTouchMonitorService() {
        val serviceIntent = Intent(this, TouchMonitorService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ContextCompat.startForegroundService(this, serviceIntent)
        } else {
            startService(serviceIntent)
        }
    }
}