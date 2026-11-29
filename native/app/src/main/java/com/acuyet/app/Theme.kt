package com.acuyet.app

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

private val Light = lightColorScheme(
    primary = Color(0xFF1C1B19),
    onPrimary = Color(0xFFFAF9F5),
    secondary = Color(0xFFC96442),
    background = Color(0xFFFAF9F5),
    onBackground = Color(0xFF1C1B19),
    surface = Color(0xFFFAF9F5),
    onSurface = Color(0xFF1C1B19),
    surfaceVariant = Color(0xFFEFEDE6),
    onSurfaceVariant = Color(0xFF6B6860),
    outline = Color(0xFFD9D6CC),
    error = Color(0xFFD64545),
)

private val Dark = darkColorScheme(
    primary = Color(0xFFFAF9F5),
    onPrimary = Color(0xFF1C1B19),
    secondary = Color(0xFFD97757),
    background = Color(0xFF1C1B19),
    onBackground = Color(0xFFEDEBE4),
    surface = Color(0xFF1C1B19),
    onSurface = Color(0xFFEDEBE4),
    surfaceVariant = Color(0xFF2A2926),
    onSurfaceVariant = Color(0xFF9C998F),
    outline = Color(0xFF3A3834),
    error = Color(0xFFE5645F),
)

private val Typo = Typography(
    headlineMedium = TextStyle(
        fontSize = 30.sp, lineHeight = 36.sp,
        fontWeight = FontWeight.SemiBold, letterSpacing = (-0.5).sp
    ),
    bodyLarge = TextStyle(fontSize = 16.sp, lineHeight = 24.sp),
)

@Composable
fun AcuyetTheme(dark: Boolean, content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (dark) Dark else Light,
        typography = Typo,
        content = content
    )
}
