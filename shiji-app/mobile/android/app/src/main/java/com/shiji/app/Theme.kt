package com.shiji.app

import android.app.Activity
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

/**
 * 时迹的视觉母题：奶油底、咖啡棕、焦糖橙（浅色风格）。
 * 颜色 token 与 Web 端 / NATIVE_SPEC 第 8 节一一对应；界面一律经由 LocalShijiColors 取色。
 */
data class ShijiColors(
    val bg: Color,
    val surface: Color,
    val bgSoft: Color,
    val ink: Color,
    val inkSoft: Color,
    val muted: Color,
    val muted2: Color,
    val line: Color,
    val lineStrong: Color,
    val primary: Color,
    val primarySoft: Color,
    val primaryInk: Color,
    val accent: Color,
    val accentSoft: Color,
    val blue: Color,
    val green: Color,
    val gold: Color,
    val violet: Color,
    val red: Color,
    val hero: Color,
    val heroInk: Color,
)

private val LightShiji = ShijiColors(
    bg = Color(0xFFF6F1EA),
    surface = Color(0xFFFFFDF9),
    bgSoft = Color(0xFFEBE2D6),
    ink = Color(0xFF2E231A),
    inkSoft = Color(0xFF56483B),
    muted = Color(0xFF6E5E50),
    muted2 = Color(0xFF8D7C6E),
    line = Color(0x1F2E231A),
    lineStrong = Color(0x3D2E231A),
    primary = Color(0xFF6B442A),
    primarySoft = Color(0xFFF0E7DC),
    primaryInk = Color(0xFFFFFDF9),
    accent = Color(0xFFB56235),
    accentSoft = Color(0xFFF5E6D8),
    blue = Color(0xFF4A708A),
    green = Color(0xFF4E7A5A),
    gold = Color(0xFF9A6F2E),
    violet = Color(0xFF7A667C),
    red = Color(0xFFA95833),
    hero = Color(0xFFF8F2E9),
    heroInk = Color(0xFF2E231A),
)

val LocalShijiColors = staticCompositionLocalOf { LightShiji }

object ShijiType {
    val serif = FontFamily.Serif
    val sans = FontFamily.SansSerif

    fun TextStyle.tnum(): TextStyle = copy(fontFeatureSettings = "tnum")
}

val ShijiTypography = Typography(
    displayLarge = TextStyle(
        fontFamily = ShijiType.serif,
        fontWeight = FontWeight.Bold,
        fontSize = 46.sp,
        lineHeight = 52.sp,
        letterSpacing = (-0.5).sp,
    ),
    displaySmall = TextStyle(
        fontFamily = ShijiType.serif,
        fontWeight = FontWeight.Bold,
        fontSize = 34.sp,
        lineHeight = 40.sp,
        letterSpacing = (-0.2).sp,
    ),
    headlineLarge = TextStyle(
        fontFamily = ShijiType.serif,
        fontWeight = FontWeight.Bold,
        fontSize = 28.sp,
        lineHeight = 36.sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = ShijiType.serif,
        fontWeight = FontWeight.Bold,
        fontSize = 24.sp,
        lineHeight = 32.sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = ShijiType.serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        lineHeight = 28.sp,
    ),
    titleLarge = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 17.sp,
        lineHeight = 24.sp,
    ),
    titleMedium = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 15.sp,
        lineHeight = 22.sp,
    ),
    titleSmall = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 13.sp,
        lineHeight = 18.sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.Normal,
        fontSize = 15.sp,
        lineHeight = 25.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 23.sp,
    ),
    bodySmall = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.Normal,
        fontSize = 12.5.sp,
        lineHeight = 19.sp,
    ),
    labelLarge = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 20.sp,
        letterSpacing = 0.2.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.2.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = ShijiType.sans,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 15.sp,
        letterSpacing = 0.6.sp,
    ),
)

@Composable
fun ShijiTheme(content: @Composable () -> Unit) {
    val colors = LightShiji
    val scheme = lightColorScheme(
        primary = colors.primary,
        onPrimary = colors.primaryInk,
        primaryContainer = colors.primarySoft,
        onPrimaryContainer = colors.ink,
        secondary = colors.accent,
        onSecondary = Color(0xFFFFFDF9),
        secondaryContainer = colors.accentSoft,
        onSecondaryContainer = colors.ink,
        background = colors.bg,
        onBackground = colors.ink,
        surface = colors.surface,
        onSurface = colors.ink,
        surfaceVariant = colors.bgSoft,
        onSurfaceVariant = colors.inkSoft,
        outline = colors.lineStrong,
        outlineVariant = colors.line,
        error = colors.red,
        onError = colors.surface,
        scrim = Color(0xCC000000),
    )

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window
            if (window != null) {
                WindowCompat.getInsetsController(window, view).apply {
                    isAppearanceLightStatusBars = true
                    isAppearanceLightNavigationBars = true
                }
            }
        }
    }

    CompositionLocalProvider(LocalShijiColors provides colors) {
        MaterialTheme(
            colorScheme = scheme,
            typography = ShijiTypography,
            content = content,
        )
    }
}

@Composable
fun shijiColors(): ShijiColors = LocalShijiColors.current
