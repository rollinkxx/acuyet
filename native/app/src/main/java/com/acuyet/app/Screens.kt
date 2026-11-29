package com.acuyet.app

import android.app.Activity
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

sealed interface Route {
    data object Home : Route
    data object New : Route
    data object Settings : Route
    data class Chat(val id: String, val title: String) : Route
}

private val DONE = setOf("finished", "idle", "waiting_for_confirmation", "error", "stuck")

@Composable
fun statusColor(s: String): Color = when (s) {
    "running" -> MaterialTheme.colorScheme.secondary
    "finished", "idle" -> Color(0xFF3FA66B)
    "error", "stuck" -> MaterialTheme.colorScheme.error
    else -> MaterialTheme.colorScheme.outline
}

// ---------------------------------------------------------------- App root

@Composable
fun App(act: Activity, store: Store, api: Api) {
    var themeMode by remember { mutableIntStateOf(store.theme) }
    val dark = when (themeMode) {
        1 -> false
        2 -> true
        else -> isSystemInDarkTheme()
    }
    val view = LocalView.current
    SideEffect {
        val c = WindowCompat.getInsetsController(act.window, view)
        c.isAppearanceLightStatusBars = !dark
        c.isAppearanceLightNavigationBars = !dark
    }
    AcuyetTheme(dark) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            var token by remember { mutableStateOf(store.token) }
            var locked by remember { mutableStateOf(store.biometric && store.token != null) }
            when {
                token == null -> LoginScreen(api, store) { token = store.token }
                locked -> LockScreen(act, { locked = false }) {
                    store.token = null
                    store.biometric = false
                    token = null
                    locked = false
                }
                else -> Main(act, store, api, themeMode, { themeMode = it; store.theme = it }) {
                    store.token = null
                    store.biometric = false
                    token = null
                }
            }
        }
    }
}

@Composable
fun LoginScreen(api: Api, store: Store, onDone: () -> Unit) {
    var key by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    Column(
        Modifier.fillMaxSize().systemBarsPadding().imePadding().padding(28.dp),
        verticalArrangement = Arrangement.Center
    ) {
        Text("Acuyet", style = MaterialTheme.typography.headlineMedium)
        Spacer(Modifier.height(8.dp))
        Text(
            "Klien OpenHands Cloud. Masukkan API key Anda.",
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Spacer(Modifier.height(28.dp))
        OutlinedTextField(
            value = key, onValueChange = { key = it },
            label = { Text("API key") }, singleLine = true,
            visualTransformation = PasswordVisualTransformation(),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
            shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()
        )
        err?.let {
            Spacer(Modifier.height(10.dp))
            Text(it, color = MaterialTheme.colorScheme.error)
        }
        Spacer(Modifier.height(20.dp))
        Button(
            onClick = {
                if (key.isBlank() || busy) return@Button
                busy = true
                err = null
                store.token = key.trim()
                scope.launch {
                    try {
                        withContext(Dispatchers.IO) { api.verify() }
                        onDone()
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        store.token = null
                        err = "Gagal masuk: ${e.message}"
                    } finally {
                        busy = false
                    }
                }
            },
            modifier = Modifier.fillMaxWidth().height(52.dp),
            shape = RoundedCornerShape(14.dp)
        ) {
            if (busy) CircularProgressIndicator(
                Modifier.size(20.dp), strokeWidth = 2.dp,
                color = MaterialTheme.colorScheme.onPrimary
            ) else Text("Masuk")
        }
    }
}

@Composable
fun LockScreen(act: Activity, onOk: () -> Unit, onLogout: () -> Unit) {
    LaunchedEffect(Unit) { Bio.authenticate(act, onOk) {} }
    Column(
        Modifier.fillMaxSize().systemBarsPadding().padding(28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text("Acuyet terkunci", style = MaterialTheme.typography.headlineMedium)
        Spacer(Modifier.height(24.dp))
        Button(
            onClick = { Bio.authenticate(act, onOk) {} },
            shape = RoundedCornerShape(14.dp)
        ) { Text("Buka kunci") }
        TextButton(onClick = onLogout) { Text("Keluar") }
    }
}

// ---------------------------------------------------------------- Navigation

@Composable
fun Main(
    act: Activity, store: Store, api: Api,
    themeMode: Int, setTheme: (Int) -> Unit, logout: () -> Unit
) {
    var route by remember { mutableStateOf<Route>(Route.Home) }
    var convs by remember { mutableStateOf<List<Conv>?>(null) }
    var loadError by remember { mutableStateOf(false) }
    var refreshing by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun reload() {
        scope.launch {
            refreshing = true
            try {
                convs = withContext(Dispatchers.IO) { api.conversations() }
                loadError = false
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                loadError = true
            } finally {
                refreshing = false
            }
        }
    }
    LaunchedEffect(Unit) { reload() }
    BackHandler(route != Route.Home) {
        route = Route.Home
        reload()
    }

    AnimatedContent(
        targetState = route,
        transitionSpec = {
            val toHome = targetState == Route.Home
            (slideInHorizontally(tween(260)) { if (toHome) -it / 4 else it } + fadeIn(tween(260))) togetherWith
                (slideOutHorizontally(tween(260)) { if (toHome) it else -it / 4 } + fadeOut(tween(200)))
        },
        label = "nav"
    ) { r ->
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            when (r) {
                Route.Home -> HomeScreen(
                    convs, loadError, refreshing, onRefresh = { reload() },
                    onOpen = { route = Route.Chat(it.id, it.title) },
                    onNew = { route = Route.New },
                    onSettings = { route = Route.Settings }
                )
                Route.New -> NewScreen(
                    api, onBack = { route = Route.Home },
                    onStarted = { route = Route.Chat(it, "Percakapan baru") }
                )
                Route.Settings -> SettingsScreen(
                    act, store, themeMode, setTheme, logout,
                    onBack = { route = Route.Home }
                )
                is Route.Chat -> ChatScreen(api, r.id, r.title) {
                    route = Route.Home
                    reload()
                }
            }
        }
    }
}

@Composable
fun TopBar(title: String, onBack: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onBack) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali")
        }
        Text(
            title, style = MaterialTheme.typography.titleMedium,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
    }
}

// ---------------------------------------------------------------- Home

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    convs: List<Conv>?, loadError: Boolean, refreshing: Boolean,
    onRefresh: () -> Unit, onOpen: (Conv) -> Unit,
    onNew: () -> Unit, onSettings: () -> Unit
) {
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().systemBarsPadding()) {
            Row(
                Modifier.fillMaxWidth().padding(start = 24.dp, end = 8.dp, top = 12.dp, bottom = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("Acuyet", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.weight(1f))
                IconButton(onClick = onSettings) {
                    Icon(Icons.Default.Settings, contentDescription = "Pengaturan")
                }
            }
            PullToRefreshBox(isRefreshing = refreshing, onRefresh = onRefresh, modifier = Modifier.weight(1f)) {
                when {
                    convs == null && loadError -> Column(
                        Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text("Gagal memuat percakapan")
                        TextButton(onClick = onRefresh) { Text("Coba lagi") }
                    }
                    convs == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(strokeWidth = 2.dp)
                    }
                    convs.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("Belum ada percakapan", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    else -> LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 96.dp)) {
                        items(convs, key = { it.id }) { c -> ConvRow(c) { onOpen(c) } }
                    }
                }
            }
        }
        FloatingActionButton(
            onClick = onNew,
            shape = CircleShape,
            containerColor = MaterialTheme.colorScheme.primary,
            contentColor = MaterialTheme.colorScheme.onPrimary,
            modifier = Modifier.align(Alignment.BottomEnd).navigationBarsPadding().padding(20.dp)
        ) { Icon(Icons.Default.Add, contentDescription = "Percakapan baru") }
    }
}

@Composable
fun ConvRow(c: Conv, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 24.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(statusColor(c.status)))
        Spacer(Modifier.size(14.dp))
        Column(Modifier.weight(1f)) {
            Text(c.title, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val sub = listOfNotNull(c.repo, c.status.ifEmpty { null }).joinToString(" \u00b7 ")
            if (sub.isNotEmpty()) {
                Text(
                    sub, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

// ---------------------------------------------------------------- New chat

@Composable
fun NewScreen(api: Api, onBack: () -> Unit, onStarted: (String) -> Unit) {
    var msg by remember { mutableStateOf("") }
    var repo by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val ctx = LocalContext.current
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        TopBar("Percakapan baru", onBack)
        Column(Modifier.weight(1f).padding(horizontal = 24.dp).verticalScroll(rememberScrollState())) {
            OutlinedTextField(
                value = msg, onValueChange = { msg = it },
                placeholder = { Text("Apa yang ingin Anda bangun?") },
                minLines = 5, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()
            )
            Spacer(Modifier.height(12.dp))
            OutlinedTextField(
                value = repo, onValueChange = { repo = it },
                label = { Text("Repo (opsional): owner/nama") }, singleLine = true,
                shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()
            )
        }
        Button(
            onClick = {
                if (msg.isBlank() || busy) return@Button
                busy = true
                scope.launch {
                    try {
                        val id = withContext(Dispatchers.IO) { api.create(msg.trim(), repo.trim()) }
                        onStarted(id)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        Toast.makeText(ctx, "Gagal membuat percakapan", Toast.LENGTH_SHORT).show()
                    } finally {
                        busy = false
                    }
                }
            },
            modifier = Modifier.fillMaxWidth().padding(24.dp).height(52.dp),
            shape = RoundedCornerShape(14.dp)
        ) {
            if (busy) CircularProgressIndicator(
                Modifier.size(20.dp), strokeWidth = 2.dp,
                color = MaterialTheme.colorScheme.onPrimary
            ) else Text("Mulai")
        }
    }
}

// ---------------------------------------------------------------- Settings

@Composable
fun SettingsScreen(
    act: Activity, store: Store, themeMode: Int, setTheme: (Int) -> Unit,
    logout: () -> Unit, onBack: () -> Unit
) {
    var bio by remember { mutableStateOf(store.biometric) }
    var base by remember { mutableStateOf(store.baseUrl) }
    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding().verticalScroll(rememberScrollState())) {
        TopBar("Pengaturan", onBack)
        Column(Modifier.padding(horizontal = 24.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Tema", color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("Sistem", "Terang", "Gelap").forEachIndexed { i, name ->
                        FilterChip(selected = themeMode == i, onClick = { setTheme(i) }, label = { Text(name) })
                    }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Kunci biometrik", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                Switch(checked = bio, onCheckedChange = { v ->
                    if (v) {
                        // Enable only after one successful check, so nobody gets locked out.
                        Bio.authenticate(act, { store.biometric = true; bio = true }) {
                            Toast.makeText(act, "Biometrik tidak tersedia", Toast.LENGTH_SHORT).show()
                        }
                    } else {
                        store.biometric = false
                        bio = false
                    }
                })
            }
            OutlinedTextField(
                value = base,
                onValueChange = { base = it; store.baseUrl = it.trim() },
                label = { Text("Base URL") }, singleLine = true,
                shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()
            )
            OutlinedButton(
                onClick = logout, shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth().height(52.dp)
            ) { Text("Keluar") }
        }
    }
}

// ---------------------------------------------------------------- Chat

@Composable
fun ChatScreen(api: Api, id: String, title: String, onBack: () -> Unit) {
    val ctx = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    val kick = remember { Channel<Unit>(Channel.CONFLATED) }

    var items by remember { mutableStateOf(listOf<Msg>()) }
    var pending by remember { mutableStateOf(listOf<Msg>()) }
    var exec by remember { mutableStateOf("") }
    var starting by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var convId by remember { mutableStateOf<String?>(null) }
    var sentAt by remember { mutableLongStateOf(0L) }
    var scrolled by remember { mutableStateOf(false) }
    var input by remember { mutableStateOf("") }

    val working = exec == "running" || starting

    LaunchedEffect(id) {
        try {
            var cid: String? = null
            for (i in 0 until 60) {
                cid = withContext(Dispatchers.IO) { api.resolveStartTask(id) }
                if (cid != null) break
                delay(2000)
            }
            val c = cid
            if (c == null) {
                error = "Sandbox belum siap. Coba buka lagi sebentar lagi."
                starting = false
                return@LaunchedEffect
            }
            convId = c
            var sig = ""
            var first = true
            while (isActive) {
                try {
                    val (info, ev) = withContext(Dispatchers.IO) {
                        coroutineScope {
                            val i = async { api.info(c) }
                            val e = async { api.events(c) }
                            i.await() to e.await()
                        }
                    }
                    val newSig = "${ev.size}:${ev.lastOrNull()?.optString("id") ?: ""}"
                    if (newSig != sig) {
                        // Only rebuild the list when something actually changed.
                        val parsed = ev.mapIndexedNotNull { i, e -> normalize(e, i) }
                        sig = newSig
                        items = parsed
                        pending = pending.filterNot { p ->
                            parsed.any { it.kind == "user" && it.text.trim() == p.text.trim() }
                        }
                    }
                    var now = info?.exec ?: exec
                    // Right after sending, the server may still report the old status.
                    if (now != "running" && System.currentTimeMillis() - sentAt < 8000) now = "running"
                    val prev = exec
                    exec = now
                    if (prev == "running" && now in DONE) Notifier.done(ctx, title)
                    error = null
                    if (first) {
                        starting = false
                        first = false
                    }
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    if (items.isEmpty()) error = "Gagal memuat: ${e.message}"
                    starting = false
                }
                withTimeoutOrNull(if (exec == "running") 2000L else 6000L) { kick.receive() }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            error = "Gagal memuat: ${e.message}"
            starting = false
        }
    }

    val total = items.size + pending.size
    LaunchedEffect(total) {
        if (total > 0) {
            if (!scrolled) {
                listState.scrollToItem(total - 1)
                scrolled = true
            } else {
                listState.animateScrollToItem(total - 1)
            }
        }
    }

    fun send() {
        val t = input.trim()
        val c = convId
        if (t.isEmpty() || c == null) return
        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        input = ""
        val local = Msg("local-${System.nanoTime()}", "user", "", t)
        pending = pending + local // show instantly instead of waiting for the next poll
        exec = "running"
        sentAt = System.currentTimeMillis()
        scope.launch {
            try {
                withContext(Dispatchers.IO) { api.sendMessage(c, t) }
                kick.trySend(Unit)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                pending = pending - local
                Toast.makeText(ctx, "Gagal mengirim. Sandbox mungkin sedang tidur.", Toast.LENGTH_SHORT).show()
            }
        }
    }

    Column(Modifier.fillMaxSize().systemBarsPadding().imePadding()) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Kembali")
            }
            Text(
                title, style = MaterialTheme.typography.titleMedium,
                maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f)
            )
            Box(Modifier.padding(end = 16.dp).size(8.dp).clip(CircleShape).background(statusColor(exec)))
        }
        HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = .5f))

        error?.let {
            Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp))
        }

        Box(Modifier.weight(1f)) {
            SelectionContainer {
                LazyColumn(
                    Modifier.fillMaxSize(), state = listState,
                    contentPadding = PaddingValues(horizontal = 20.dp, vertical = 12.dp)
                ) {
                    items(items + pending, key = { it.id }) { m -> MsgView(m, Modifier.animateItem()) }
                }
            }
        }

        if (working) Box(Modifier.padding(start = 20.dp)) { Dots() }

        Row(
            Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 6.dp, bottom = 12.dp),
            verticalAlignment = Alignment.Bottom
        ) {
            OutlinedTextField(
                value = input, onValueChange = { input = it },
                placeholder = { Text("Kirim pesan ke agent") },
                maxLines = 5, shape = RoundedCornerShape(24.dp), modifier = Modifier.weight(1f)
            )
            Spacer(Modifier.size(8.dp))
            FilledIconButton(onClick = { send() }, modifier = Modifier.size(48.dp)) {
                Icon(Icons.AutoMirrored.Filled.Send, contentDescription = "Kirim")
            }
        }
    }
}

@Composable
fun MsgView(m: Msg, modifier: Modifier) {
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    val box = MaterialTheme.colorScheme.surfaceVariant
    when (m.kind) {
        "user" -> Box(modifier.fillMaxWidth().padding(vertical = 6.dp), contentAlignment = Alignment.CenterEnd) {
            Text(
                m.text, style = MaterialTheme.typography.bodyLarge,
                modifier = Modifier
                    .widthIn(max = 300.dp)
                    .clip(RoundedCornerShape(20.dp))
                    .background(box)
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            )
        }
        "agent" -> Box(modifier.fillMaxWidth().padding(vertical = 8.dp)) { Markdown(m.text) }
        else -> {
            var open by remember { mutableStateOf(false) }
            Column(modifier.fillMaxWidth().padding(vertical = 2.dp)) {
                Row(
                    Modifier.clip(RoundedCornerShape(8.dp)).clickable { open = !open }.padding(vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(if (open) "\u25be " else "\u25b8 ", color = muted, fontSize = 13.sp)
                    Text(
                        m.label.ifEmpty { if (m.kind == "action") "aksi" else "hasil" },
                        color = muted, fontSize = 13.sp, fontFamily = FontFamily.Monospace
                    )
                }
                AnimatedVisibility(open) {
                    Text(
                        m.text, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(box).padding(12.dp)
                    )
                }
            }
        }
    }
}

@Composable
fun Dots() {
    val t = rememberInfiniteTransition(label = "dots")
    Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        repeat(3) { i ->
            val a by t.animateFloat(
                initialValue = 0.25f, targetValue = 1f,
                animationSpec = infiniteRepeatable(tween(600, delayMillis = i * 150), RepeatMode.Reverse),
                label = "a$i"
            )
            Box(
                Modifier.size(7.dp).alpha(a).clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurfaceVariant)
            )
        }
    }
}
