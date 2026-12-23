package com.tiebafrosted.app

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.view.View
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebStorage
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val cookieChannel = "frosted/cookies"
    private val mediaChannel = "frosted/media"
    private val browserChannel = "frosted/browser"
    private val shareChannel = "frosted/share"
    private val officialChannel = "frosted/official"
    private val schedulerChannel = "frosted/scheduler"
    private val screenChannel = "frosted/screen"
    private val deepLinkChannel = "frosted/deeplink"
    private val predictiveBackChannel = "frosted/predictive_back"
    private val storageRequestCode = 0x4d46

    // ColorOS / HyperOS / OriginOS 等国产 ROM 默认可能不派发 onBackStarted /
    // onBackProgressed；在未检测到真实原生进度前，仅在「可返回且开启手势」时
    // 对左边缘 200dp 拇指区启用手势避让，把滑动交给 Flutter 页内跟手返回。
    private val predictiveBackEdgeCompat: Boolean by lazy { isDomesticRom() }
    private var predictiveBackEnabled = true
    private var predictiveBackCanPop = false
    // 应用内兜底是否武装：由 Dart 侧按每次手势的真实结果校准，不再是一次
    // 成功就永久撤销。原有 nativeBackProgressDetected 只保留诊断含义。
    private var predictiveBackArmed = true
    private var predictiveBackNativeUsable = false
    private var nativeBackProgressDetected = false
    private var exclusionLayoutListener: View.OnLayoutChangeListener? = null

    private var pendingSave: (() -> Unit)? = null
    private var pendingSaveFailure: ((String) -> Unit)? = null
    private var initialDeepLink: String? = null

    /// 热启动时把 onNewIntent 收到的链接推给 Dart；Dart 还没订阅就先攒着。
    private var deepLinkSink: EventChannel.EventSink? = null
    private val queuedDeepLinks = ArrayDeque<String>()

    private val cookieUrls = linkedMapOf(
        "https://tieba.baidu.com" to ".baidu.com",
        "https://c.tieba.baidu.com" to ".baidu.com",
        "https://wappass.baidu.com" to ".baidu.com",
        "https://passport.baidu.com" to ".baidu.com",
    )

    /// 官方客户端的包名（TiebaLite `DispatchUtils.officialClientPackages` 同款）。
    private val officialPackages = arrayOf("com.baidu.tieba", "com.baidu.tieba_mini")

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { deliverDeepLink(it) }
    }

    /// 热启动的链接直接推给 Dart；没有订阅者时先排队，等 Dart 连上再补发。
    private fun deliverDeepLink(link: String) {
        val sink = deepLinkSink
        if (sink != null) {
            sink.success(link)
        } else {
            queuedDeepLinks.addLast(link)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        intent?.dataString?.let { initialDeepLink = it }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, cookieChannel)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "read" -> result.success(readCookies())
                        "readRaw" -> {
                            val url = call.argument<String>("url") ?: "https://tieba.baidu.com"
                            val manager = CookieManager.getInstance()
                            manager.flush()
                            result.success(manager.getCookie(url) ?: "")
                        }
                        "inject" -> {
                            @Suppress("UNCHECKED_CAST")
                            val cookies = call.argument<Map<String, String>>("cookies").orEmpty()
                            plantCookies(cookies)
                            result.success(null)
                        }
                        "clear" -> {
                            val manager = CookieManager.getInstance()
                            manager.removeSessionCookies {
                                manager.removeAllCookies {
                                    manager.flush()
                                    try {
                                        WebStorage.getInstance().deleteAllData()
                                    } catch (_: Throwable) {
                                    }
                                    result.success(null)
                                }
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (t: Throwable) {
                    result.error("cookie_failed", t.message, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val name = call.argument<String>("name") ?: defaultName("jpg")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("save_failed", "图片内容为空", null)
                            return@setMethodCallHandler
                        }
                        saveToGallery(result) { insertImage(bytes, name) }
                    }
                    "saveVideo" -> {
                        val path = call.argument<String>("path").orEmpty()
                        val name = call.argument<String>("name") ?: defaultName("mp4")
                        val mime = call.argument<String>("mime") ?: "video/mp4"
                        if (path.isEmpty()) {
                            result.error("save_failed", "视频路径为空", null)
                            return@setMethodCallHandler
                        }
                        saveToGallery(result) { insertVideo(File(path), name, mime) }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, browserChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> {
                        val url = call.argument<String>("url").orEmpty()
                        result.success(openInBrowser(url))
                    }
                    "initialLink" -> {
                        val link = initialDeepLink
                        initialDeepLink = null
                        result.success(link)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareText" -> {
                        val text = call.argument<String>("text").orEmpty()
                        val subject = call.argument<String>("subject")
                        result.success(shareText(text, subject))
                    }
                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val name = call.argument<String>("name") ?: defaultName("jpg")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("share_failed", "图片内容为空", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(shareImage(bytes, name))
                        } catch (t: Throwable) {
                            result.error("share_failed", t.message ?: "分享图片失败", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, officialChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installed" -> result.success(isOfficialTiebaInstalled())
                    "open" -> {
                        val uri = call.argument<String>("uri").orEmpty()
                        result.success(openOfficialTieba(uri))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, schedulerChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "syncAutoSign" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val hour = call.argument<Int>("hour") ?: 9
                        val minute = call.argument<Int>("minute") ?: 0
                        result.success(
                            FrostedScheduleManager.syncAutoSign(
                                applicationContext,
                                enabled,
                                hour,
                                minute,
                            )
                        )
                    }
                    "syncNoticeCheck" -> {
                        val minutes = call.argument<Int>("intervalMinutes") ?: 0
                        result.success(
                            FrostedScheduleManager.syncNoticeCheck(
                                applicationContext,
                                minutes,
                            )
                        )
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, screenChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, predictiveBackChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 启动时告诉 Dart 侧这台机器是不是国产 ROM，以及上次档位。
                    "probe" -> {
                        result.success(
                            mapOf(
                                "domestic" to predictiveBackEdgeCompat,
                                "nativeUsable" to predictiveBackNativeUsable,
                                "sdk" to Build.VERSION.SDK_INT,
                            )
                        )
                    }
                    "setState" -> {
                        predictiveBackEnabled = call.argument<Boolean>("enabled") ?: true
                        predictiveBackCanPop = call.argument<Boolean>("canPop") ?: false
                        predictiveBackArmed = call.argument<Boolean>("armed") ?: true
                        predictiveBackNativeUsable =
                            call.argument<Boolean>("nativeUsable") ?: false
                        updatePredictiveBackExclusion()
                        result.success(null)
                    }
                    "nativeProgressDetected" -> {
                        nativeBackProgressDetected = true
                        updatePredictiveBackExclusion()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        installPredictiveBackLayoutListener()

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, deepLinkChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    deepLinkSink = events
                    while (queuedDeepLinks.isNotEmpty()) {
                        events?.success(queuedDeepLinks.removeFirst())
                    }
                }

                override fun onCancel(arguments: Any?) {
                    deepLinkSink = null
                }
            })
    }

    private fun readCookies(): Map<String, String> {
        val manager = CookieManager.getInstance()
        manager.flush()
        val merged = linkedMapOf<String, String>()
        // 反序合并：贴吧域名的 Cookie 最后写入，同名以贴吧为准。passport / wappass
        // 也会种 STOKEN，但那是网页登录凭证，贴吧写接口（回帖 / 收藏）不认它，
        // 混进来就会变成「帖子能看、收藏和回帖都说未登录」。
        for (url in cookieUrls.keys.reversed()) {
            val raw = manager.getCookie(url) ?: continue
            for (part in raw.split(';')) {
                val trimmed = part.trim()
                val idx = trimmed.indexOf('=')
                if (idx <= 0) continue
                val key = trimmed.substring(0, idx).trim()
                val value = trimmed.substring(idx + 1).trim()
                if (key.isNotEmpty() && value.isNotEmpty()) {
                    merged[key] = value
                }
            }
        }
        return merged
    }

    private fun plantCookies(cookies: Map<String, String>) {
        val manager = CookieManager.getInstance()
        manager.setAcceptCookie(true)
        for ((key, value) in cookies) {
            if (key.isBlank() || value.isBlank()) continue
            manager.setCookie("https://tieba.baidu.com", "$key=$value; Domain=.baidu.com; Path=/")
            manager.setCookie("https://tieba.baidu.com", "$key=$value; Domain=.tieba.baidu.com; Path=/")
        }
        manager.flush()
    }

    /// 官方贴吧（含 Lite 版）是否已安装。Android 11+ 需要 manifest 里的 <queries>，
    /// 否则这两个包名对 packageManager 不可见。
    private fun isOfficialTiebaInstalled(): Boolean = officialPackages.any { pkg ->
        try {
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (_: Throwable) {
            false
        }
    }

    /// 把回帖 deep link 交给官方客户端；[uri] 为空时只把官方 App 打开。
    private fun openOfficialTieba(uri: String): Boolean {
        if (!isOfficialTiebaInstalled()) return false
        val intent = if (uri.isNotBlank()) {
            Intent(Intent.ACTION_VIEW, Uri.parse(uri))
        } else {
            val launch = officialPackages.firstNotNullOfOrNull { pkg ->
                packageManager.getLaunchIntentForPackage(pkg)
            }
            launch ?: return false
        }
        intent.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        )
        return try {
            // 别把这条 scheme 又甩回自己（本 App 也声明了 unidispatch）。
            val resolves = packageManager.queryIntentActivities(
                intent,
                PackageManager.MATCH_DEFAULT_ONLY
            ).filter { it.activityInfo.packageName != packageName }
            if (resolves.isEmpty()) return false
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: Throwable) {
            false
        }
    }

    /// 交由系统打开外部链接：支持 `http(s)`、`intent://` 与安全的第三方 App 自定义协议
    /// （如百度网盘 `bdnetdisk://`、`mailto:`、`tel:` 等），屏蔽本地敏感协议。
    private fun openInBrowser(url: String): Boolean {
        val trimmed = url.trim()
        if (trimmed.isBlank()) return false
        val parsed = Uri.parse(trimmed)
        val scheme = parsed.scheme?.lowercase() ?: return false
        if (scheme in setOf("file", "content", "javascript", "data", "blob", "about", "chrome")) {
            return false
        }
        return try {
            if (scheme == "intent") {
                val intent = Intent.parseUri(trimmed, Intent.URI_INTENT_SCHEME).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                    component = null
                    selector = null
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                if (intent.`package` == packageName) return false
                startActivity(intent)
                return true
            }
            val intent = Intent(Intent.ACTION_VIEW, parsed).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            try {
                startActivity(intent)
                true
            } catch (e: ActivityNotFoundException) {
                // 部分国内 App 的自定义协议只声明了 DEFAULT 未声明 BROWSABLE，降级再试一次。
                if (scheme == "http" || scheme == "https") {
                    false
                } else {
                    val fallbackIntent = Intent(Intent.ACTION_VIEW, parsed).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(fallbackIntent)
                    true
                }
            }
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: Throwable) {
            false
        }
    }

    private fun shareText(text: String, subject: String?): Boolean {
        if (text.isBlank()) return false
        return try {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
            }
            startActivity(Intent.createChooser(intent, "分享"))
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun shareImage(bytes: ByteArray, name: String): Boolean {
        val shareDir = File(cacheDir, "share").apply { mkdirs() }
        val cutoff = System.currentTimeMillis() - 10 * 60 * 1000L
        shareDir.listFiles()?.forEach { old ->
            if (old.isFile && old.lastModified() < cutoff) {
                old.delete()
            }
        }
        val safeName = File(name).name.ifBlank { defaultName("jpg") }
        val outFile = File(shareDir, safeName)
        outFile.writeBytes(bytes)

        val ext = safeName.substringAfterLast('.', "jpg").lowercase()
        val mime = when (ext) {
            "png" -> "image/png"
            "webp" -> "image/webp"
            "gif" -> "image/gif"
            else -> "image/jpeg"
        }
        val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", outFile)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri("", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(intent, "分享图片"))
        return true
    }

    private fun saveToGallery(result: MethodChannel.Result, action: () -> String) {
        val runAction = {
            try {
                result.success(action())
            } catch (t: Throwable) {
                result.error("save_failed", t.message ?: "保存失败", null)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            runAction()
            return
        }
        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED) {
            runAction()
            return
        }
        pendingSave = runAction
        pendingSaveFailure = { msg -> result.error("permission_denied", msg, null) }
        requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), storageRequestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != storageRequestCode) return
        val action = pendingSave
        val fail = pendingSaveFailure
        pendingSave = null
        pendingSaveFailure = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            action?.invoke()
        } else {
            fail?.invoke("未授予存储权限")
        }
    }

    private fun insertImage(bytes: ByteArray, name: String): String {
        val ext = name.substringAfterLast('.', "jpg").lowercase()
        val mime = when (ext) {
            "png" -> "image/png"
            "webp" -> "image/webp"
            "gif" -> "image/gif"
            else -> "image/jpeg"
        }
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, mime)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/TiebaFrosted")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("无法写入系统相册")
        resolver.openOutputStream(uri)?.use { it.write(bytes) }
            ?: throw IllegalStateException("无法打开相册输出流")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        return uri.toString()
    }

    private fun insertVideo(file: File, name: String, mime: String): String {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, mime)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/TiebaFrosted")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("无法写入系统相册")
        resolver.openOutputStream(uri)?.use { out ->
            file.inputStream().use { it.copyTo(out) }
        } ?: throw IllegalStateException("无法打开视频输出流")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        }
        return uri.toString()
    }

    private fun isDomesticRom(): Boolean {
        val manufacturer = Build.MANUFACTURER.lowercase(Locale.US)
        val brand = Build.BRAND.lowercase(Locale.US)
        val display = Build.DISPLAY.lowercase(Locale.US)
        val tokens = listOf(
            "oppo", "oneplus", "realme", "coloros", "oxygenos",
            "xiaomi", "redmi", "poco", "hyperos", "miui",
            "vivo", "iqoo", "originos", "funtouch",
            "honor", "magicos", "huawei", "emui", "harmony",
            "meizu", "flyme", "nubia", "zte",
        )
        return tokens.any { token ->
            manufacturer.contains(token) || brand.contains(token) || display.contains(token)
        }
    }

    private fun installPredictiveBackLayoutListener() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val decor = window?.decorView ?: return
        if (exclusionLayoutListener == null) {
            val listener = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
                updatePredictiveBackExclusion()
            }
            exclusionLayoutListener = listener
            decor.addOnLayoutChangeListener(listener)
        }
        decor.post { updatePredictiveBackExclusion() }
    }

    private fun updatePredictiveBackExclusion() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val decor = window?.decorView ?: return
        // 只在「国产 ROM + 开关开 + 还能返回 + 仍武装兜底 + 原生尚未确认可用」
        // 时让出边缘；任何一项变化都立刻收回到空列表，把系统动画还给系统。
        if (!predictiveBackEdgeCompat ||
            !predictiveBackEnabled ||
            !predictiveBackCanPop ||
            !predictiveBackArmed ||
            predictiveBackNativeUsable
        ) {
            decor.systemGestureExclusionRects = emptyList()
            return
        }
        val width = decor.width
        val height = decor.height
        if (width <= 0 || height <= 0) return
        val density = resources.displayMetrics.density
        val stripWidth = (24f * density).toInt().coerceAtMost(width)
        val maxExcludeHeight = (200f * density).toInt()
        val rectHeight = maxExcludeHeight.coerceAtMost(height)
        val centerY = (height * 0.62f).toInt()
        val top = (centerY - rectHeight / 2).coerceIn(0, (height - rectHeight).coerceAtLeast(0))
        // 左右两缘都留：左手模式、RTL 与从右往左读的界面同样能拿到跟手。
        val rects = arrayListOf(Rect(0, top, stripWidth, top + rectHeight))
        if (width > stripWidth * 2) {
            rects.add(Rect(width - stripWidth, top, width, top + rectHeight))
        }
        decor.systemGestureExclusionRects = rects
    }

    override fun onDestroy() {
        val listener = exclusionLayoutListener
        if (listener != null) {
            window?.decorView?.removeOnLayoutChangeListener(listener)
            exclusionLayoutListener = null
        }
        super.onDestroy()
    }

    private fun defaultName(ext: String): String = "tiebafrosted_${System.currentTimeMillis()}.$ext"
}
