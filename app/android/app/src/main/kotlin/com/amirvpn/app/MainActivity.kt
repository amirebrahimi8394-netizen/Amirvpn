package com.amirvpn.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.net.VpnService
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewFeature
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.amirvpn.app/android"
        private const val VPN_PERMISSION_REQUEST = 4101
    }

    private var pendingVpnResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startCore" -> {
                        val started = AmirvpnVpnService.startCore(this, on = false)
                        result.success(started)
                    }
                    "dashboardAddress" -> {
                        result.success(mobile.Mobile.dashboardAddress())
                    }
                    "localToken" -> {
                        result.success(AmirvpnVpnService.readLocalToken(this))
                    }
                    "setOn" -> {
                        val on = call.argument<Boolean>("on") == true
                        if (!on) {
                            AmirvpnVpnService.stopVpn(this)
                            result.success(null)
                        } else {
                            val consentIntent = VpnService.prepare(this)
                            if (consentIntent == null) {
                                AmirvpnVpnService.startVpn(this)
                                result.success(null)
                            } else {
                                pendingVpnResult?.error("vpn_cancelled", "Superseded", null)
                                pendingVpnResult = result
                                startActivityForResult(consentIntent, VPN_PERMISSION_REQUEST)
                            }
                        }
                    }
                    "setExcludedApps" -> {
                        val pkgs = call.argument<List<String>>("packages") ?: emptyList()
                        AmirvpnVpnService.setExcludedApps(pkgs)
                        result.success(null)
                    }
                    "setWebViewProxy" -> {
                        val address = call.argument<String>("address")
                        if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE)) {
                            result.success(false)
                        } else {
                            val executor = Executors.newSingleThreadExecutor()
                            val controller = ProxyController.getInstance()
                            if (address.isNullOrBlank()) {
                                controller.clearProxyOverride(executor) {
                                    runOnUiThread { result.success(true) }
                                }
                            } else {
                                val config = ProxyConfig.Builder()
                                    .addProxyRule(address)
                                    .build()
                                controller.setProxyOverride(config, executor) {
                                    runOnUiThread { result.success(true) }
                                }
                            }
                        }
                    }
                    "openUrl" -> {
                        val rawUrl = call.argument<String>("url") ?: ""
                        if (rawUrl.startsWith("https://")) {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(rawUrl)))
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == VPN_PERMISSION_REQUEST) {
            val callback = pendingVpnResult
            pendingVpnResult = null
            if (resultCode == Activity.RESULT_OK) {
                AmirvpnVpnService.startVpn(this)
                callback?.success(null)
            } else {
                callback?.error("vpn_denied", "User denied VPN permission", null)
            }
        }
    }
}
