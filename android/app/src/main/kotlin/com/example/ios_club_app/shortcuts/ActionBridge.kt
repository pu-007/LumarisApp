package com.example.ios_club_app.shortcuts

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import com.example.ios_club_app.MainActivity
import com.example.ios_club_app.R
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.UUID

internal fun Context.actionPrefs() = getSharedPreferences("app-actions", Context.MODE_PRIVATE)

internal fun Context.actionIntent(id: String, source: String): Intent {
    val intent = Intent(Intent.ACTION_VIEW, Uri.parse("lumaris://action/$id"), this, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
    if (source != "external") {
        val key = "$source:$id"
        val token = actionPrefs().getString(key, null) ?: UUID.randomUUID().toString().also {
            actionPrefs().edit().putString(key, it).apply()
        }
        intent.putExtra("source", source).putExtra("proof", token)
    }
    return intent
}

class ActionBridge(private val host: MainActivity, engine: FlutterEngine) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "lumaris/actions")
    private val prefs = host.actionPrefs()
    private val manager by lazy { requireNotNull(host.getSystemService(ShortcutManager::class.java)) }
    private var ready = false
    private var pending: Map<String, String>? = null

    init {
        if (host.intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) receive(host.intent)
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "initialPayment" -> result.success(pending?.takeIf { it["id"] == "payment.qrcode" })
                    "ready" -> {
                        ready = true
                        result.success(pending?.takeUnless { it["request"] == call.arguments })
                        pending = null
                    }
                    "sync" -> {
                        ActionSlot.sync(host, call.argument<List<Map<String, String>>>("slots").orEmpty())
                        val choices = call.argument<Map<String, String>>("choices").orEmpty()
                        val menu = call.argument<Map<String, String>>("menu").orEmpty()
                        prefs.edit().putString("choices", JSONObject(choices).toString()).apply()
                        if (Build.VERSION.SDK_INT >= 25) {
                            val entries = menu.entries.take(manager.maxShortcutCountPerActivity)
                            val current = manager.dynamicShortcuts.sortedBy { it.rank }
                            if (current.map { it.id to it.shortLabel.toString() } != entries.map { it.key to it.value }) {
                                manager.setDynamicShortcuts(entries.mapIndexed { index, item ->
                                    shortcut(item.key, item.value).setRank(index).build()
                                })
                            }
                        }
                        result.success(true)
                    }
                    "pin" -> result.success(Build.VERSION.SDK_INT >= 26 && manager.isRequestPinShortcutSupported &&
                        manager.requestPinShortcut(shortcut(call.argument<String>("id")!!, call.argument<String>("title")!!).build(), null))
                    "tile" -> result.success(ActionSlot.request(host, call.argument<String>("id")!!.toInt(), call.argument<String>("title")!!))
                    "background" -> result.success(host.moveTaskToBack(true))
                    else -> result.notImplemented()
                }
            } catch (error: RuntimeException) {
                result.error("shortcuts", error.javaClass.simpleName, null)
            }
        }
    }

    private fun shortcut(id: String, title: String) = ShortcutInfo.Builder(host, id)
        .setShortLabel(title).setLongLabel(title)
        .setIcon(Icon.createWithResource(host, R.mipmap.ic_launcher))
        .setIntent(host.actionIntent(id, "launcher"))

    fun receive(intent: Intent) {
        if (intent.action != Intent.ACTION_VIEW) return
        val id = Regex("lumaris://action/([A-Za-z0-9_.-]{1,512})").matchEntire(intent.dataString.orEmpty())?.groupValues?.get(1) ?: return
        val source = intent.getStringExtra("source")
        val proof = intent.getStringExtra("proof")
        val trusted = source in setOf("launcher", "control") && proof != null && proof == prefs.getString("$source:$id", null)
        val request = mapOf("id" to id, "source" to if (trusted) source!! else "external", "request" to UUID.randomUUID().toString())
        host.intent = Intent(Intent.ACTION_MAIN)
        if (ready) channel.invokeMethod("open", request) else pending = request
    }

    fun close() = channel.setMethodCallHandler(null)
}

class ActionPicker : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val choices = JSONObject(actionPrefs().getString("choices", "{}")!!)
        val ids = choices.keys().asSequence().toList()
        if (ids.isEmpty()) {
            finish()
            return
        }
        val labels = ids.map { choices.getString(it) }.toTypedArray()
        AlertDialog.Builder(this).setTitle(applicationInfo.loadLabel(packageManager))
            .setItems(labels) { _, index ->
                val target = actionIntent(ids[index], "external")
                val response = if (Build.VERSION.SDK_INT >= 26) {
                    getSystemService(ShortcutManager::class.java)?.createShortcutResultIntent(
                        ShortcutInfo.Builder(this, "external.${ids[index]}").setShortLabel(labels[index])
                            .setIcon(Icon.createWithResource(this, R.mipmap.ic_launcher)).setIntent(target).build()
                    ) ?: Intent()
                } else Intent()
                response.putExtra(Intent.EXTRA_SHORTCUT_NAME, labels[index])
                    .putExtra(Intent.EXTRA_SHORTCUT_INTENT, target)
                    .putExtra(Intent.EXTRA_SHORTCUT_ICON_RESOURCE, Intent.ShortcutIconResource.fromContext(this, R.mipmap.ic_launcher))
                setResult(RESULT_OK, response)
                finish()
            }.setOnCancelListener { finish() }.show()
    }
}
