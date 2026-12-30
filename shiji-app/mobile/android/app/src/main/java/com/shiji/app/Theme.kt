package com.shiji.app

import android.app.Activity
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

/**
 * 时迹的视觉母题：清岚浅色（默认，米白纸面 + 墨绿主色）与夜岚深色（低亮墨绿底）。
 * 颜色 token 与 Web 端 styles.css 的 :root / :root[data-theme="dark"] 一一对应；
 * 界面一律经由 LocalShijiColors 取色，禁止在界面里硬编码十六进制色值。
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
    val primaryHover: Color,
    val primarySoft: Color,
    val primaryInk: Color,
    val accent: Color,
    val accentStrong: Color,
    val accentSoft: Color,
    val blue: Color,
    val blueSoft: Color,
    val green: Color,
    val greenSoft: Color,
    val gold: Color,
    val goldSoft: Color,
    val violet: Color,
    val violetSoft: Color,
    val red: Color,
    val redSoft: Color,
    val hero: Color,
    val heroSoft: Color,
    val heroInk: Color,
    val heroMuted: Color,
    val scrim: Color,
    val isDark: Boolean = false,
)

/** 品牌方印：浅色与深色主题下都保持同一套常量，不随主题反色。 */
val BrandGreen = Color(0xFF4A7663)
val BrandPaper = Color(0xFFFFFEFB)
val BrandRed = Color(0xFFC88061)

/** 浅色 · 清岚（默认）：米白纸面、墨绿主色，白天清爽柔和。 */
private val LightShiji = ShijiColors(
    bg = Color(0xFFF6F9F7),
    surface = Color(0xFFFFFFFF),
    bgSoft = Color(0xFFEBF1EE),
    ink = Color(0xFF25322C),
    inkSoft = Color(0xFF4B5B54),
    muted = Color(0xFF5E6F67),
    muted2 = Color(0xFF8C9C94),
    line = Color(0x1A25322C),
    lineStrong = Color(0x3325322C),
    primary = Color(0xFF4A7663),
    primaryHover = Color(0xFF3E6554),
    primarySoft = Color(0xFFE4EFE9),
    primaryInk = Color(0xFFFFFFFF),
    accent = Color(0xFFA86045),
    accentStrong = Color(0xFF8A4A32),
    accentSoft = Color(0xFFF6E9E2),
    blue = Color(0xFF4A7288),
    blueSoft = Color(0xFFE8F0F4),
    green = Color(0xFF4B7F62),
    greenSoft = Color(0xFFE7F1EA),
    gold = Color(0xFF8A6E3A),
    goldSoft = Color(0xFFF4EEE1),
    violet = Color(0xFF776A96),
    violetSoft = Color(0xFFEFECF6),
    red = Color(0xFFA95850),
    redSoft = Color(0xFFF7E8E5),
    hero = Color(0xFFEDF5F1),
    heroSoft = Color(0xFFE6F0EB),
    heroInk = Color(0xFF25322C),
    heroMuted = Color(0xFF5E6F67),
    scrim = Color(0x66121C18),
    isDark = false,
)

/** 深色 · 夜岚：低亮墨绿底、柔和高光，夜间专注不刺眼。 */
private val DarkShiji = ShijiColors(
    bg = Color(0xFF141A17),
    surface = Color(0xFF1A211E),
    bgSoft = Color(0xFF1E2622),
    ink = Color(0xFFE7EEE9),
    inkSoft = Color(0xFFBECCC4),
    muted = Color(0xFF97A8A0),
    muted2 = Color(0xFF788A81),
    line = Color(0x1FE7EEE9),
    lineStrong = Color(0x3DE7EEE9),
    primary = Color(0xFF8BC0A8),
    primaryHover = Color(0xFF9DCFB8),
    primarySoft = Color(0xFF20322A),
    primaryInk = Color(0xFF0F211A),
    accent = Color(0xFFD89A7F),
    accentStrong = Color(0xFFE4B29A),
    accentSoft = Color(0xFF33241E),
    blue = Color(0xFF90B4CA),
    blueSoft = Color(0xFF1D2A32),
    green = Color(0xFF8FC2A4),
    greenSoft = Color(0xFF1E2E25),
    gold = Color(0xFFCBB17C),
    goldSoft = Color(0xFF2C271C),
    violet = Color(0xFFB3A8CC),
    violetSoft = Color(0xFF272333),
    red = Color(0xFFDE9B91),
    redSoft = Color(0xFF33211F),
    hero = Color(0xFF1D2622),
    heroSoft = Color(0xFF18201D),
    heroInk = Color(0xFFE7EEE9),
    heroMuted = Color(0xFF97A8A0),
    scrim = Color(0x9E040806),
    isDark = true,
)

/** 主题取值只认 settings.theme："dark" 为夜岚，其余一律回落到清岚浅色。 */
fun isDarkTheme(theme: String): Boolean = theme == "dark"

/** 供非 Composable 场景（如设置页主题预览卡片、启动窗口底色）取对应色板。 */
fun shijiPalette(theme: String): ShijiColors = if (isDarkTheme(theme)) DarkShiji else LightShiji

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
fun ShijiTheme(theme: String = "light", content: @Composable () -> Unit) {
    val dark = isDarkTheme(theme)
    val colors = shijiPalette(theme)
    val scheme = if (dark) {
        darkColorScheme(
            primary = colors.primary,
            onPrimary = colors.primaryInk,
            primaryContainer = colors.primarySoft,
            onPrimaryContainer = colors.ink,
            secondary = colors.accent,
            onSecondary = colors.primaryInk,
            secondaryContainer = colors.accentSoft,
            onSecondaryContainer = colors.ink,
            tertiary = colors.blue,
            onTertiary = colors.primaryInk,
            tertiaryContainer = colors.blueSoft,
            onTertiaryContainer = colors.ink,
            background = colors.bg,
            onBackground = colors.ink,
            surface = colors.surface,
            onSurface = colors.ink,
            surfaceVariant = colors.bgSoft,
            onSurfaceVariant = colors.inkSoft,
            surfaceTint = colors.primary,
            surfaceBright = colors.bgSoft,
            surfaceDim = colors.bg,
            surfaceContainerLowest = colors.bg,
            surfaceContainerLow = colors.surface,
            surfaceContainer = colors.surface,
            surfaceContainerHigh = colors.surface,
            surfaceContainerHighest = colors.bgSoft,
            inverseSurface = colors.ink,
            inverseOnSurface = colors.bg,
            inversePrimary = colors.primary,
            outline = colors.lineStrong,
            outlineVariant = colors.line,
            error = colors.red,
            onError = colors.primaryInk,
            errorContainer = colors.redSoft,
            onErrorContainer = colors.red,
            scrim = colors.scrim,
        )
    } else {
        lightColorScheme(
            primary = colors.primary,
            onPrimary = colors.primaryInk,
            primaryContainer = colors.primarySoft,
            onPrimaryContainer = colors.ink,
            secondary = colors.accent,
            onSecondary = colors.primaryInk,
            secondaryContainer = colors.accentSoft,
            onSecondaryContainer = colors.ink,
            tertiary = colors.blue,
            onTertiary = colors.primaryInk,
            tertiaryContainer = colors.blueSoft,
            onTertiaryContainer = colors.ink,
            background = colors.bg,
            onBackground = colors.ink,
            surface = colors.surface,
            onSurface = colors.ink,
            surfaceVariant = colors.bgSoft,
            onSurfaceVariant = colors.inkSoft,
            surfaceTint = colors.primary,
            surfaceBright = colors.surface,
            surfaceDim = colors.bgSoft,
            surfaceContainerLowest = colors.surface,
            surfaceContainerLow = colors.surface,
            surfaceContainer = colors.surface,
            surfaceContainerHigh = colors.surface,
            surfaceContainerHighest = colors.bgSoft,
            inverseSurface = colors.ink,
            inverseOnSurface = colors.surface,
            inversePrimary = colors.primary,
            outline = colors.lineStrong,
            outlineVariant = colors.line,
            error = colors.red,
            onError = colors.primaryInk,
            errorContainer = colors.redSoft,
            onErrorContainer = colors.red,
            scrim = colors.scrim,
        )
    }

    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = (view.context as? Activity)?.window
            if (window != null) {
                // 窗口底色跟随主题 bg，避免切换或首帧时闪白/闪黑。
                window.decorView.setBackgroundColor(colors.bg.toArgb())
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
