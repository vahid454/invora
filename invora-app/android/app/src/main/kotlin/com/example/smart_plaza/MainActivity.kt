package com.example.smart_plaza

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var contactsResult: MethodChannel.Result? = null
    private val contactsPermission = 7041
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "com.invora/customer_contacts").setMethodCallHandler { call, result ->
            if (call.method != "readContacts") { result.notImplemented(); return@setMethodCallHandler }
            if (contactsResult != null) { result.error("busy", "Contact reading is already in progress.", null); return@setMethodCallHandler }
            contactsResult = result
            if (Build.VERSION.SDK_INT >= 23 && checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), contactsPermission)
            } else readPhoneContacts()
        }
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != contactsPermission) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) readPhoneContacts()
        else { contactsResult?.error("permission_denied", "Contacts permission was denied. You can import a CSV or vCard file instead.", null); contactsResult = null }
    }
    private fun readPhoneContacts() {
        Thread {
            try {
                val rows = linkedMapOf<String, MutableMap<String, Any>>()
                contentResolver.query(Phone.CONTENT_URI, arrayOf(Phone.CONTACT_ID, Phone.DISPLAY_NAME_PRIMARY, Phone.NUMBER), null, null, Phone.DISPLAY_NAME_PRIMARY + " ASC")?.use { cursor ->
                    while (cursor.moveToNext()) {
                        val id = cursor.getString(0)
                        val row = rows.getOrPut(id) { mutableMapOf("name" to (cursor.getString(1) ?: ""), "phones" to mutableListOf<String>()) }
                        @Suppress("UNCHECKED_CAST")
                        val phones = row["phones"] as MutableList<String>
                        val number = cursor.getString(2) ?: ""
                        if (!phones.contains(number)) phones.add(number)
                        if (rows.size > 10000) throw IllegalArgumentException("Import at most 10,000 contacts at a time. Use a smaller CSV export.")
                    }
                }
                runOnUiThread { contactsResult?.success(rows.values.toList()); contactsResult = null }
            } catch (_: SecurityException) {
                runOnUiThread { contactsResult?.error("permission_denied", "Contacts access is unavailable. Import a CSV or vCard instead.", null); contactsResult = null }
            } catch (_: Exception) {
                runOnUiThread { contactsResult?.error("read_failed", "Contacts could not be read. Import a CSV or vCard instead.", null); contactsResult = null }
            }
        }.start()
    }
    override fun onDestroy() {
        contactsResult?.error("closed", "Contact reading stopped. No customers were uploaded.", null)
        contactsResult = null
        super.onDestroy()
    }
}
