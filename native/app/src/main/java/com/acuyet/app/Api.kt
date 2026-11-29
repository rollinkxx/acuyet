package com.acuyet.app

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

data class Conv(val id: String, val title: String, val status: String, val repo: String?)
data class Info(val exec: String, val sandbox: String)
data class Msg(val id: String, val kind: String, val label: String, val text: String)

private fun texts(c: Any?): String = when (c) {
    is String -> c
    is JSONArray -> (0 until c.length()).map {
        val x = c.opt(it)
        if (x is JSONObject) x.optString("text") else x.toString()
    }.filter { it.isNotEmpty() }.joinToString("\n")
    else -> ""
}

fun normalize(e: JSONObject, idx: Int): Msg? {
    val id = e.optString("id").ifEmpty { "e$idx" }
    val source = e.optString("source")
    when (e.optString("kind")) {
        "MessageEvent" -> {
            val m = e.optJSONObject("llm_message")
            val text = if (m != null) texts(m.opt("content")) else texts(e.opt("message"))
            if (text.isEmpty()) return null
            return Msg(id, if (source == "user") "user" else "agent", "", text)
        }
        "ActionEvent" -> {
            val tool = e.optString("tool_name").ifEmpty { "action" }
            val a = e.optJSONObject("action")
            val thought = texts(e.opt("thought"))
            var body = ""
            if (a != null) {
                body = listOf("command", "message", "path").map { a.optString(it) }
                    .firstOrNull { it.isNotEmpty() } ?: a.toString()
            }
            val full = listOf(thought, body).filter { it.isNotEmpty() }.joinToString("\n\n")
            if (full.isBlank()) return null
            return Msg(id, "action", tool, full.take(4000))
        }
        "ObservationEvent" -> {
            val tool = e.optString("tool_name").ifEmpty { "result" }
            val o = e.optJSONObject("observation")
            val body = if (o != null) {
                var b = texts(o.opt("content"))
                if (b.isEmpty()) {
                    b = listOf("output", "stdout").map { o.optString(it) }
                        .firstOrNull { it.isNotEmpty() } ?: o.toString()
                }
                b
            } else {
                e.opt("observation")?.toString() ?: ""
            }
            if (body.isBlank()) return null
            return Msg(id, "obs", tool, body.take(4000))
        }
        "AgentErrorEvent", "ErrorEvent" -> {
            val t = listOf("error", "detail").map { e.optString(it) }
                .firstOrNull { it.isNotEmpty() } ?: e.toString()
            return Msg(id, "obs", "error", t.take(4000))
        }
    }
    return null
}

class Api(private val store: Store) {
    private val http = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(45, TimeUnit.SECONDS)
        .build()
    private val jsonType = "application/json".toMediaType()

    private fun builder(path: String): Request.Builder =
        Request.Builder()
            .url(store.baseUrl.trimEnd('/') + path)
            .header("Authorization", "Bearer ${store.token}")
            .header("Accept", "application/json")

    private fun run(r: Request): String {
        http.newCall(r).execute().use { resp ->
            val b = resp.body?.string() ?: ""
            if (!resp.isSuccessful) throw IOException("HTTP ${resp.code}")
            return b
        }
    }

    private fun get(path: String) = run(builder(path).get().build())

    private fun post(path: String, body: JSONObject, vararg headers: Pair<String, String>): String {
        val b = builder(path).post(body.toString().toRequestBody(jsonType))
        headers.forEach { b.header(it.first, it.second) }
        return run(b.build())
    }

    fun verify() {
        get("/api/v1/users/me")
    }

    fun conversations(): List<Conv> {
        val r = JSONObject(get("/api/v1/app-conversations/search?limit=50"))
        val a = r.optJSONArray("items") ?: return emptyList()
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }.map {
            Conv(
                it.optString("id"),
                it.optString("title").ifEmpty { "Untitled" },
                it.optString("execution_status").ifEmpty { it.optString("sandbox_status") },
                it.optString("selected_repository").takeIf { s -> s.isNotEmpty() && s != "null" }
            )
        }
    }

    fun create(message: String, repo: String): String {
        val body = JSONObject()
            .put(
                "initial_message", JSONObject()
                    .put("role", "user")
                    .put("content", JSONArray().put(JSONObject().put("type", "text").put("text", message)))
                    .put("run", true)
            )
            .put("tags", JSONObject().put("source", "acuyet-android"))
        if (repo.isNotBlank()) body.put("selected_repository", repo).put("git_provider", "github")
        val d = JSONObject(post("/api/v1/app-conversations", body))
        val c = d.optString("app_conversation_id")
        return if (c.isEmpty() || c == "null") d.optString("id") else c
    }

    /** Conversation id when ready, null while the sandbox is still starting. */
    fun resolveStartTask(id: String): String? {
        val a = JSONArray(get("/api/v1/app-conversations/start-tasks?ids=$id"))
        val o = a.optJSONObject(0) ?: return id
        val st = o.optString("status")
        if (st == "ERROR") {
            throw IOException(o.optString("detail").ifEmpty { "Gagal memulai percakapan" })
        }
        val c = o.optString("app_conversation_id")
        return if (st == "READY" && c.isNotEmpty() && c != "null") c else null
    }

    fun info(id: String): Info? {
        val a = JSONArray(get("/api/v1/app-conversations?ids=$id"))
        val o = a.optJSONObject(0) ?: return null
        return Info(o.optString("execution_status"), o.optString("sandbox_status"))
    }

    /** Newest 30 events, oldest first. */
    fun events(id: String): List<JSONObject> {
        val r = JSONObject(get("/api/v1/conversation/$id/events/search?limit=30&sort_order=TIMESTAMP_DESC"))
        val a = r.optJSONArray("items") ?: return emptyList()
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }
            .sortedBy { it.optString("timestamp") }
    }

    fun sendMessage(id: String, text: String) {
        val body = JSONObject()
            .put("role", "user")
            .put("content", JSONArray().put(JSONObject().put("type", "text").put("text", text)))
            .put("run", true)
        post(
            "/api/v1/app-conversations/$id/send-message", body,
            "Idempotency-Key" to "${System.nanoTime()}-${text.hashCode()}"
        )
    }
}
