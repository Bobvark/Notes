package com.zhfahim.anchor.wear

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

data class WearNote(
    val id: String,
    val title: String,
    val body: String,
    val updatedAt: String,
    val isPinned: Boolean,
)

class AnchorApiClient(context: Context) {
    private val prefs = context.getSharedPreferences("anchor_wear", Context.MODE_PRIVATE)
    private val client = OkHttpClient.Builder()
        .connectTimeout(12, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .writeTimeout(30, TimeUnit.SECONDS)
        .build()

    var serverUrl: String
        get() = prefs.getString("server_url", "") ?: ""
        set(value) = prefs.edit().putString("server_url", value.trimEnd('/')).apply()

    var accessToken: String?
        get() = prefs.getString("access_token", null)
        private set(value) = prefs.edit().putString("access_token", value).apply()

    var refreshToken: String?
        get() = prefs.getString("refresh_token", null)
        private set(value) = prefs.edit().putString("refresh_token", value).apply()

    val isSignedIn: Boolean
        get() = serverUrl.isNotBlank() && !accessToken.isNullOrBlank()

    fun signOut() {
        prefs.edit().remove("access_token").remove("refresh_token").apply()
    }

    suspend fun login(url: String, email: String, password: String): Result<Unit> =
        withContext(Dispatchers.IO) {
            runCatching {
                val base = normalizeUrl(url)
                val body = JSONObject()
                    .put("email", email.trim())
                    .put("password", password)
                    .toString()
                    .toRequestBody("application/json".toMediaType())

                val req = Request.Builder()
                    .url("$base/api/auth/login")
                    .post(body)
                    .build()

                client.newCall(req).execute().use { res ->
                    val raw = res.body?.string().orEmpty()
                    if (!res.isSuccessful) {
                        val msg = try {
                            JSONObject(raw).optString("message", "").ifBlank { "HTTP ${res.code}" }
                        } catch (_: Exception) {
                            "HTTP ${res.code}"
                        }
                        throw IllegalStateException("Login failed: $msg")
                    }
                    val json = JSONObject(raw)
                    serverUrl = base
                    accessToken = json.optString("access_token").ifBlank {
                        json.getString("accessToken")
                    }
                    refreshToken = json.optString("refresh_token")
                        .ifBlank { json.optString("refreshToken", "") }
                        .ifBlank { null }
                }
            }
        }

    suspend fun fetchRecentNotes(): Result<List<WearNote>> =
        withContext(Dispatchers.IO) {
            runCatching {
                val raw = executeAuthed { token ->
                    Request.Builder()
                        .url("$serverUrl/api/notes")
                        .header("Authorization", "Bearer $token")
                        .get()
                        .build()
                }
                val arr = JSONArray(raw)
                val list = ArrayList<WearNote>(arr.length())
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    if (o.optString("state") == "trashed" || o.optBoolean("isArchived", false)) {
                        continue
                    }
                    val title = o.optString("title", "").trim()
                    val body = extractPlainText(o.optString("content", ""))
                    list.add(
                        WearNote(
                            id = o.getString("id"),
                            title = title.ifEmpty { "Untitled" },
                            body = body,
                            updatedAt = o.optString("updatedAt", ""),
                            isPinned = o.optBoolean("isPinned", false),
                        )
                    )
                }
                list.sortedByDescending { it.updatedAt }
            }
        }

    suspend fun createTextNote(title: String, text: String): Result<String> =
        withContext(Dispatchers.IO) {
            runCatching {
                val ops = JSONArray().put(JSONObject().put("insert", "${text.trim()}\n"))
                val delta = JSONObject().put("ops", ops).toString()
                val payload = JSONObject()
                    .put("title", title)
                    .put("content", delta)
                    .toString()

                val raw = executeAuthed { token ->
                    Request.Builder()
                        .url("$serverUrl/api/notes")
                        .header("Authorization", "Bearer $token")
                        .post(payload.toRequestBody("application/json".toMediaType()))
                        .build()
                }
                JSONObject(raw).getString("id")
            }
        }

    suspend fun createVoiceNote(audioFile: File): Result<String> =
        withContext(Dispatchers.IO) {
            runCatching {
                val notePayload = JSONObject().put("title", "Voice Note").toString()
                val noteRaw = executeAuthed { token ->
                    Request.Builder()
                        .url("$serverUrl/api/notes")
                        .header("Authorization", "Bearer $token")
                        .post(notePayload.toRequestBody("application/json".toMediaType()))
                        .build()
                }
                val noteId = JSONObject(noteRaw).getString("id")

                val multipart = MultipartBody.Builder()
                    .setType(MultipartBody.FORM)
                    .addFormDataPart(
                        "file",
                        audioFile.name,
                        audioFile.asRequestBody("audio/mp4".toMediaType()),
                    )
                    .build()

                executeAuthed { token ->
                    Request.Builder()
                        .url("$serverUrl/api/notes/$noteId/attachments")
                        .header("Authorization", "Bearer $token")
                        .post(multipart)
                        .build()
                }
                noteId
            }
        }

    private fun executeAuthed(buildRequest: (String) -> Request): String {
        val token = accessToken ?: throw IllegalStateException("Not signed in")
        client.newCall(buildRequest(token)).execute().use { res ->
            if (res.code == 401 && tryRefresh()) {
                val newToken = accessToken ?: throw IllegalStateException("Session expired")
                client.newCall(buildRequest(newToken)).execute().use { retryRes ->
                    val raw = retryRes.body?.string().orEmpty()
                    if (!retryRes.isSuccessful) throw IllegalStateException("HTTP ${retryRes.code}")
                    return raw
                }
            }
            val raw = res.body?.string().orEmpty()
            if (!res.isSuccessful) throw IllegalStateException("HTTP ${res.code}")
            return raw
        }
    }

    private fun tryRefresh(): Boolean {
        val rt = refreshToken ?: return false
        return try {
            val body = JSONObject().put("refresh_token", rt).toString()
                .toRequestBody("application/json".toMediaType())
            val req = Request.Builder().url("$serverUrl/api/auth/refresh").post(body).build()
            client.newCall(req).execute().use { res ->
                if (!res.isSuccessful) return false
                val json = JSONObject(res.body?.string().orEmpty())
                accessToken = json.optString("access_token").ifBlank {
                    json.getString("accessToken")
                }
                refreshToken = json.optString("refresh_token")
                    .ifBlank { json.optString("refreshToken", rt) }
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun normalizeUrl(url: String): String {
        val trimmed = url.trim().trimEnd('/')
        return if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            trimmed
        } else {
            "https://$trimmed"
        }
    }

    private fun extractPlainText(content: String): String {
        if (content.isBlank()) return ""
        return try {
            val obj = JSONObject(content)
            val ops = obj.optJSONArray("ops") ?: return content
            val sb = StringBuilder()
            for (i in 0 until ops.length()) {
                val insert = ops.getJSONObject(i).opt("insert")
                if (insert is String) sb.append(insert)
            }
            sb.toString().trim()
        } catch (_: Exception) {
            content.trim()
        }
    }
}
