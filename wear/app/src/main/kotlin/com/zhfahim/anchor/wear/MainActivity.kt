package com.zhfahim.anchor.wear

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.speech.RecognizerIntent
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.Button
import androidx.wear.compose.material.ButtonDefaults
import androidx.wear.compose.material.Chip
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.CircularProgressIndicator
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Scaffold
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.TimeText
import androidx.wear.compose.material.Vignette
import androidx.wear.compose.material.VignettePosition
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File

class MainActivity : ComponentActivity() {
    companion object {
        const val EXTRA_ACTION = "wear_action"
        const val ACTION_RECORD = "record"
        const val ACTION_DICTATE = "dictate"
    }

    private val pendingAction = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingAction.value = intent?.getStringExtra(EXTRA_ACTION)
        setContent {
            MaterialTheme {
                WearApp(
                    api = remember { AnchorApiClient(applicationContext) },
                    initialAction = pendingAction.value,
                    onClearAction = { pendingAction.value = null },
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pendingAction.value = intent.getStringExtra(EXTRA_ACTION)
    }
}

private enum class WearScreen { HOME, RECORD, READER }

@Composable
private fun WearApp(
    api: AnchorApiClient,
    initialAction: String?,
    onClearAction: () -> Unit,
) {
    var signedIn by remember { mutableStateOf(api.isSignedIn) }
    var screen by remember { mutableStateOf(WearScreen.HOME) }
    var selectedNote by remember { mutableStateOf<WearNote?>(null) }
    var notes by remember { mutableStateOf<List<WearNote>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    fun refreshNotes() {
        if (!api.isSignedIn) return
        scope.launch {
            loading = true
            errorMsg = null
            api.fetchRecentNotes()
                .onSuccess { notes = it }
                .onFailure { errorMsg = it.message }
            loading = false
        }
    }

    val dictateLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { res ->
        val spoken = res.data
            ?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
            ?.firstOrNull()
            ?.trim()
        if (!spoken.isNullOrEmpty()) {
            scope.launch {
                loading = true
                api.createTextNote("Watch Note", spoken)
                    .onSuccess {
                        Toast.makeText(context, "Saved note", Toast.LENGTH_SHORT).show()
                        refreshNotes()
                    }
                    .onFailure {
                        Toast.makeText(context, "Save failed: ${it.message}", Toast.LENGTH_SHORT).show()
                    }
                loading = false
            }
        }
    }

    fun launchDictation() {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak your note")
        }
        try {
            dictateLauncher.launch(intent)
        } catch (_: Exception) {
            Toast.makeText(context, "Speech input unavailable", Toast.LENGTH_SHORT).show()
        }
    }

    val micPermLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) screen = WearScreen.RECORD
        else Toast.makeText(context, "Mic permission required", Toast.LENGTH_SHORT).show()
    }

    fun startRecording() {
        val granted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            screen = WearScreen.RECORD
        } else {
            micPermLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    LaunchedEffect(signedIn) {
        if (signedIn) refreshNotes()
    }

    LaunchedEffect(signedIn, initialAction) {
        if (!signedIn || initialAction == null) return@LaunchedEffect
        onClearAction()
        when (initialAction) {
            MainActivity.ACTION_RECORD -> startRecording()
            MainActivity.ACTION_DICTATE -> launchDictation()
        }
    }

    if (!signedIn) {
        LoginScreen(
            initialUrl = api.serverUrl.ifBlank { "https://" },
            onLogin = { url, email, pass ->
                val res = api.login(url, email, pass)
                if (res.isSuccess) {
                    signedIn = true
                }
                res
            },
        )
        return
    }

    when (screen) {
        WearScreen.RECORD -> {
            RecordVoiceScreen(
                onCancel = { screen = WearScreen.HOME },
                onSave = { file ->
                    screen = WearScreen.HOME
                    scope.launch {
                        loading = true
                        api.createVoiceNote(file)
                            .onSuccess {
                                Toast.makeText(context, "Voice note saved", Toast.LENGTH_SHORT).show()
                                refreshNotes()
                            }
                            .onFailure {
                                Toast.makeText(context, "Upload failed: ${it.message}", Toast.LENGTH_SHORT).show()
                            }
                        file.delete()
                        loading = false
                    }
                },
            )
        }

        WearScreen.READER -> {
            NoteReaderScreen(
                note = selectedNote,
                onBack = { screen = WearScreen.HOME },
            )
        }

        WearScreen.HOME -> {
            HomeNotesScreen(
                notes = notes,
                loading = loading,
                errorMsg = errorMsg,
                onRecord = ::startRecording,
                onDictate = ::launchDictation,
                onRefresh = ::refreshNotes,
                onOpenNote = { note ->
                    selectedNote = note
                    screen = WearScreen.READER
                },
                onSignOut = {
                    api.signOut()
                    notes = emptyList()
                    signedIn = false
                },
            )
        }
    }
}

@Composable
private fun HomeNotesScreen(
    notes: List<WearNote>,
    loading: Boolean,
    errorMsg: String?,
    onRecord: () -> Unit,
    onDictate: () -> Unit,
    onRefresh: () -> Unit,
    onOpenNote: (WearNote) -> Unit,
    onSignOut: () -> Unit,
) {
    val listState = rememberScalingLazyListState()
    Scaffold(
        timeText = { TimeText() },
        vignette = { Vignette(vignettePosition = VignettePosition.TopAndBottom) },
        positionIndicator = { PositionIndicator(scalingLazyListState = listState) },
    ) {
        ScalingLazyColumn(
            modifier = Modifier.fillMaxSize(),
            state = listState,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            item {
                Text(
                    text = "4Notes",
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    color = Color.White,
                )
            }
            item {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Button(
                        onClick = onRecord,
                        colors = ButtonDefaults.buttonColors(backgroundColor = Color(0xFF1565C0)),
                        modifier = Modifier.size(46.dp),
                    ) {
                        Text("Mic", fontSize = 11.sp, color = Color.White)
                    }
                    Button(
                        onClick = onDictate,
                        colors = ButtonDefaults.buttonColors(backgroundColor = Color(0xFF2E7D32)),
                        modifier = Modifier.size(46.dp),
                    ) {
                        Text("Text", fontSize = 11.sp, color = Color.White)
                    }
                }
            }
            if (loading) {
                item { CircularProgressIndicator(modifier = Modifier.size(24.dp)) }
            }
            if (errorMsg != null) {
                item {
                    Chip(
                        onClick = onRefresh,
                        label = { Text("Retry ($errorMsg)", maxLines = 2, fontSize = 11.sp) },
                        colors = ChipDefaults.secondaryChipColors(),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
            items(notes, key = { it.id }) { note ->
                Chip(
                    onClick = { onOpenNote(note) },
                    label = {
                        Text(
                            text = note.title,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    secondaryLabel = if (note.body.isNotEmpty()) {
                        {
                            Text(
                                text = note.body,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                color = Color(0xFFB0B0B0),
                            )
                        }
                    } else null,
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            item {
                Chip(
                    onClick = onRefresh,
                    label = { Text("Refresh") },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            item {
                Chip(
                    onClick = onSignOut,
                    label = { Text("Sign out") },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun RecordVoiceScreen(
    onCancel: () -> Unit,
    onSave: (File) -> Unit,
) {
    val context = LocalContext.current
    var seconds by remember { mutableIntStateOf(0) }
    val outFile = remember {
        File(context.cacheDir, "recording_${System.currentTimeMillis()}.m4a")
    }
    var recorder by remember { mutableStateOf<MediaRecorder?>(null) }

    DisposableEffect(Unit) {
        val rec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }.apply {
            setAudioSource(MediaRecorder.AudioSource.MIC)
            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            setAudioEncodingBitRate(96000)
            setAudioSamplingRate(44100)
            setOutputFile(outFile.absolutePath)
            prepare()
            start()
        }
        recorder = rec
        onDispose {
            try {
                rec.stop()
            } catch (_: Exception) {
            }
            rec.release()
        }
    }

    LaunchedEffect(Unit) {
        while (true) {
            delay(1000)
            seconds++
        }
    }

    val mm = seconds / 60
    val ss = seconds % 60
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .padding(16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(12.dp)
                    .background(Color(0xFFE53935), CircleShape),
            )
            Text(
                text = String.format("%d:%02d", mm, ss),
                fontSize = 24.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Button(
                    onClick = {
                        outFile.delete()
                        onCancel()
                    },
                    colors = ButtonDefaults.secondaryButtonColors(),
                ) {
                    Text("Cancel", fontSize = 11.sp)
                }
                Button(
                    onClick = {
                        try {
                            recorder?.stop()
                        } catch (_: Exception) {
                        }
                        recorder?.release()
                        recorder = null
                        onSave(outFile)
                    },
                    colors = ButtonDefaults.buttonColors(backgroundColor = Color(0xFF1565C0)),
                ) {
                    Text("Save", fontSize = 11.sp, color = Color.White)
                }
            }
        }
    }
}

@Composable
private fun NoteReaderScreen(
    note: WearNote?,
    onBack: () -> Unit,
) {
    val listState = rememberScalingLazyListState()
    Scaffold(
        timeText = { TimeText() },
        positionIndicator = { PositionIndicator(scalingLazyListState = listState) },
    ) {
        ScalingLazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 12.dp),
            state = listState,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                Text(
                    text = note?.title ?: "Note",
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    color = Color.White,
                )
            }
            if (!note?.body.isNullOrBlank()) {
                item {
                    Text(
                        text = note!!.body,
                        fontSize = 13.sp,
                        color = Color(0xFFDDDDDD),
                    )
                }
            }
            item {
                Spacer(Modifier.height(4.dp))
                Chip(
                    onClick = onBack,
                    label = { Text("Back") },
                    colors = ChipDefaults.secondaryChipColors(),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun LoginScreen(
    initialUrl: String,
    onLogin: suspend (String, String, String) -> Result<Unit>,
) {
    var url by remember { mutableStateOf(initialUrl) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var err by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val listState = rememberScalingLazyListState()

    Scaffold(
        timeText = { TimeText() },
        positionIndicator = { PositionIndicator(scalingLazyListState = listState) },
    ) {
        ScalingLazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 12.dp),
            state = listState,
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            item {
                Text("4Notes Sign In", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = Color.White)
            }
            item {
                WearField(
                    label = "Server URL",
                    value = url,
                    keyboardType = KeyboardType.Uri,
                    onValueChange = { url = it },
                )
            }
            item {
                WearField(
                    label = "Email",
                    value = email,
                    keyboardType = KeyboardType.Email,
                    onValueChange = { email = it },
                )
            }
            item {
                WearField(
                    label = "Password",
                    value = password,
                    isPassword = true,
                    keyboardType = KeyboardType.Password,
                    onValueChange = { password = it },
                )
            }
            if (err != null) {
                item { Text(err!!, color = Color(0xFFFF6B6B), fontSize = 11.sp) }
            }
            item {
                Chip(
                    onClick = {
                        if (busy) return@Chip
                        scope.launch {
                            busy = true
                            err = null
                            onLogin(url, email, password).onFailure { err = it.message }
                            busy = false
                        }
                    },
                    label = { Text(if (busy) "Signing in…" else "Sign In") },
                    colors = ChipDefaults.primaryChipColors(),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun WearField(
    label: String,
    value: String,
    isPassword: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
    onValueChange: (String) -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth()) {
        Text(label, fontSize = 10.sp, color = Color(0xFFAAAAAA))
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color(0xFF222226), MaterialTheme.shapes.small)
                .padding(horizontal = 8.dp, vertical = 6.dp),
        ) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TextStyle(color = Color.White, fontSize = 12.sp),
                cursorBrush = SolidColor(Color.White),
                keyboardOptions = KeyboardOptions(
                    capitalization = KeyboardCapitalization.None,
                    autoCorrectEnabled = false,
                    keyboardType = keyboardType,
                ),
                visualTransformation = if (isPassword) {
                    PasswordVisualTransformation()
                } else {
                    androidx.compose.ui.text.input.VisualTransformation.None
                },
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}
