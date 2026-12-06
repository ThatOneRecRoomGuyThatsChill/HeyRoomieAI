package com.heyroomie.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Chat
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SmartToy
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val Navy = Color(0xFF101827)
private val Panel = Color(0xFF1B2638)
private val Blue = Color(0xFF35A9FF)
private val White = Color(0xFFF4F7FA)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { RoomieApp() }
    }
}

private enum class Page { ASSISTANT, VISION, SETTINGS }

@Composable
private fun RoomieApp() {
    var page by remember { mutableStateOf(Page.ASSISTANT) }
    var input by remember { mutableStateOf("") }
    var provider by remember { mutableStateOf("Gemini") }
    var model by remember { mutableStateOf("Gemini Flash") }
    var parentalControls by remember { mutableStateOf(false) }
    var messages by remember { mutableStateOf(listOf("Hi! I'm Roomie. Android edition 0.1 is here.")) }

    MaterialTheme(colorScheme = darkColorScheme(
        primary = Blue, background = Navy, surface = Panel, onBackground = White, onSurface = White
    )) {
        Scaffold(containerColor = Navy, bottomBar = {
            NavigationBar(containerColor = Panel) {
                NavigationBarItem(selected = page == Page.ASSISTANT, onClick = { page = Page.ASSISTANT },
                    icon = { Icon(Icons.Default.Chat, null) }, label = { Text("Assistant") })
                NavigationBarItem(selected = page == Page.VISION, onClick = { page = Page.VISION },
                    icon = { Icon(Icons.Default.CameraAlt, null) }, label = { Text("Vision") })
                NavigationBarItem(selected = page == Page.SETTINGS, onClick = { page = Page.SETTINGS },
                    icon = { Icon(Icons.Default.Settings, null) }, label = { Text("Settings") })
            }
        }) { padding ->
            Column(Modifier.fillMaxSize().padding(padding).padding(20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    RoomieMascot(Modifier.size(58.dp))
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text("HEY ROOMIE", color = White, fontWeight = FontWeight.Black, letterSpacing = 2.sp)
                        Text("Android • v0.1", color = Blue, fontSize = 12.sp)
                    }
                }
                Spacer(Modifier.height(22.dp))
                when (page) {
                    Page.ASSISTANT -> {
                        Text("Roomie Assistant", color = White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                        Text("Your friendly AI companion", color = Color.LightGray)
                        Spacer(Modifier.height(16.dp))
                        LazyColumn(Modifier.weight(1f).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            items(messages) { message ->
                                Surface(color = Panel, shape = RoundedCornerShape(16.dp)) {
                                    Text(message, Modifier.padding(14.dp), color = White)
                                }
                            }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            BasicTextField(value = input, onValueChange = { input = it },
                                modifier = Modifier.weight(1f).clip(RoundedCornerShape(24.dp)).background(Panel).padding(15.dp),
                                textStyle = androidx.compose.ui.text.TextStyle(color = White, fontSize = 15.sp),
                                decorationBox = { inner -> if (input.isEmpty()) Text("Message Roomie…", color = Color.Gray); inner() })
                            Spacer(Modifier.width(8.dp))
                            Button(onClick = {
                                if (input.isNotBlank()) {
                                    messages = messages + "You: $input" + "Roomie: I'm still being connected to your chosen AI provider. Add an API key in Settings."
                                    input = ""
                                }
                            }) { Text("Send") }
                        }
                    }
                    Page.VISION -> {
                        Text("Roomie Vision", color = White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                        Text("A camera companion with Roomie's familiar look.", color = Color.LightGray)
                        Spacer(Modifier.height(20.dp))
                        Box(Modifier.fillMaxWidth().weight(1f).clip(RoundedCornerShape(24.dp)).background(Panel), contentAlignment = Alignment.Center) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                RoomieMascot(Modifier.size(width = 220.dp, height = 230.dp), vision = true)
                                Spacer(Modifier.height(14.dp))
                                Text("Vision preview", color = White, fontWeight = FontWeight.SemiBold)
                                Text("Camera capture will be enabled in a later 0.1 update.", color = Color.LightGray, fontSize = 12.sp)
                            }
                        }
                        Button(onClick = { }) { Icon(Icons.Default.CameraAlt, null); Spacer(Modifier.width(8.dp)); Text("Open camera (coming soon)") }
                    }
                    Page.SETTINGS -> {
                        Text("Settings", color = White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(16.dp))
                        Text("AI provider", color = White)
                        var providerMenu by remember { mutableStateOf(false) }
                        Box {
                            OutlinedButton(onClick = { providerMenu = true }) { Text(provider) }
                            DropdownMenu(expanded = providerMenu, onDismissRequest = { providerMenu = false }) {
                                listOf("Gemini", "OpenAI", "Claude", "Custom endpoint").forEach {
                                    DropdownMenuItem(text = { Text(it) }, onClick = { provider = it; providerMenu = false })
                                }
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        Text("Model", color = White)
                        OutlinedTextField(value = model, onValueChange = { model = it }, label = { Text("Model name or ID") })
                        Spacer(Modifier.height(12.dp))
                        Text("API key setup is not connected in this initial scaffold.", color = Color.LightGray, fontSize = 12.sp)
                        HorizontalDivider(Modifier.padding(vertical = 18.dp), color = Color.DarkGray)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text("Parental controls", color = White, fontWeight = FontWeight.SemiBold)
                                Text("Optional; off by default", color = Color.LightGray, fontSize = 12.sp)
                            }
                            Switch(checked = parentalControls, onCheckedChange = { parentalControls = it })
                        }
                        Spacer(Modifier.height(12.dp))
                        Text("Roomie Funny Mode and app actions are planned features.", color = Color.LightGray)
                    }
                }
            }
        }
    }
}

@Composable
private fun RoomieMascot(modifier: Modifier = Modifier, vision: Boolean = false) {
    Box(modifier, contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxWidth(.88f).fillMaxHeight(.76f).align(Alignment.Center)
            .clip(RoundedCornerShape(22.dp)).background(Color(0xFFDDE3E6))
            .border(2.dp, Color(0xFF9BA7AD), RoundedCornerShape(22.dp))) {
            Row(Modifier.fillMaxWidth().align(Alignment.Center).padding(horizontal = 13.dp),
                horizontalArrangement = Arrangement.SpaceEvenly) {
                Eye(vision)
                Eye(vision)
            }
            Box(Modifier.align(Alignment.BottomCenter).padding(bottom = 22.dp).width(40.dp).height(13.dp)
                .border(3.dp, Color(0xFF30383D), RoundedCornerShape(bottomStart = 30.dp, bottomEnd = 30.dp)))
        }
        Box(Modifier.align(Alignment.TopCenter).offset(y = (-2).dp).width(5.dp).height(18.dp).background(Color.DarkGray))
        Box(Modifier.align(Alignment.TopCenter).offset(y = (-12).dp).size(15.dp, 11.dp).clip(RoundedCornerShape(4.dp)).background(Color.DarkGray))
        if (vision) {
            Row(Modifier.fillMaxWidth().align(Alignment.BottomCenter), horizontalArrangement = Arrangement.SpaceBetween) {
                Box(Modifier.size(width = 35.dp, height = 48.dp).clip(RoundedCornerShape(12.dp)).background(Color(0xFFB8C1C5)))
                Box(Modifier.size(width = 35.dp, height = 48.dp).clip(RoundedCornerShape(12.dp)).background(Color(0xFFB8C1C5)))
            }
        }
    }
}

@Composable
private fun Eye(vision: Boolean) {
    Box(Modifier.size(vision.let { 63.dp }).clip(CircleShape)
        .background(if (vision) Color.White else Blue).padding(5.dp)
        .clip(CircleShape).background(Color(0xFF15191C)), contentAlignment = Alignment.TopStart) {
        Box(Modifier.padding(start = 10.dp, top = 9.dp).size(13.dp, 7.dp).clip(CircleShape).background(Color.White))
    }
}
