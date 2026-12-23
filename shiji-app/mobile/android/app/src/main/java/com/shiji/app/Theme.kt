package com.shiji.app

import android.app.Activity
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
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
 * 时迹的视觉母题：宣纸底、松墨绿、朱砂橙。
 * 颜色 token 与 Web 端 / NATIVE_SPEC 第 8 节一一对应；界面一律经由 LocalShijiColors 取色。
 */
data class ShijiColors(
    val isDark: Boolean,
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
    isDark = false,
    bg = Color(0xFFF7F4EE),
    surface = Color(0xFFFDFBF7),
    bgSoft = Color(0xFFEFE9DF),
    ink = Color(0xFF1F1B16),
    inkSoft = Color(0xFF4A4238),
    muted = Color(0xFF5E554A),
    muted2 = Color(0xFF7B7266),
    line = Color(0x1F1F1B16),
    lineStrong = Color(0x3D1F1B16),
    primary = Color(0xFF1D5648),
    primarySoft = Color(0xFFE3EBE7),
    primaryInk = Color(0xFFFDFBF7),
    accent = Color(0xFFC2402A),
    accentSoft = Color(0xFFF3E2DC),
    blue = Color(0xFF355F7D),
    green = Color(0xFF2F6B4F),
    gold = Color(0xFF86601F),
    violet = Color(0xFF5D5476),
    red = Color(0xFFA3352C),
    hero = Color(0xFF1D5648),
    heroInk = Color(0xFFF7F4EE),
)

private val DarkShiji = ShijiColors(
    isDark = true,
    bg = Color(0xFF161513),
    surface = Color(0xFF1C1A18),
    bgSoft = Color(0xFF242120),
    ink = Color(0xFFEFE9DE),
    inkSoft = Color(0xFFC9C1B4),
    muted = Color(0xFFAAA398),
    muted2 = Color(0xFF8A847A),
    line = Color(0x21EFE9DE),
    lineStrong = Color(0x42EFE9DE),
    primary = Color(0xFF6FB3A0),
    primarySoft = Color(0xFF1F2D28),
    primaryInk = Color(0xFF10201B),
    accent = Color(0xFFE0684F),
    accentSoft = Color(0xFF35211C),
    blue = Color(0xFF8FB3CF),
    green = Color(0xFF7FB596),
    gold = Color(0xFFCFA96A),
    violet = Color(0xFFB3A8CC),
    red = Color(0xFFE08B80),
    hero = Color(0xFF1D5648),
    heroInk = Color(0xFFF7F4EE),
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
fun ShijiTheme(dark: Boolean = false, content: @Composable () -> Unit) {
    val colors = if (dark) DarkShiji else LightShiji
    val scheme = if (dark) {
        darkColorScheme(
            primary = colors.primary,
            onPrimary = colors.primaryInk,
            primaryContainer = colors.primarySoft,
            onPrimaryContainer = colors.ink,
            secondary = colors.accent,
            onSecondary = Color(0xFFFFFBF7),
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
    } else {
        lightColorScheme(
            primary = colors.primary,
            onPrimary = colors.primaryInk,
            primaryContainer = colors.primarySoft,
            onPrimaryContainer = colors.ink,
            secondary = colors.accent,
            onSecondary = Color(0xFFFFFBF7),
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
    }

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window
            if (window != null) {
                WindowCompat.getInsetsController(window, view).apply {
                    isAppearanceLightStatusBars = !dark
                    isAppearanceLightNavigationBars = !dark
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
