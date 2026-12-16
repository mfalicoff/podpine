import 'package:flutter/material.dart';

/// Direction A, "Editorial": black ink on paper, numbers in mono, and one
/// signal orange that always means sound. See docs/ui/README.md.
class PodpineTheme {
  static const displayFamily = 'BricolageGrotesque';
  static const monoFamily = 'IBMPlexMono';

  // Brand constants used outside the widget tree (launcher, notification).
  static const ink = Color(0xFF111111);
  static const paper = Color(0xFFFAFAF7);
  static const signal = Color(0xFFFF4F1A);

  static ThemeData get light => _theme(PodpineTokens.light);

  /// At large text sizes covers give their width to titles, so long words
  /// are never broken mid-word.
  static bool roomForCovers(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) < 15;

  static ThemeData get dark => _theme(PodpineTokens.dark);

  static ThemeData _theme(PodpineTokens t) {
    final isDark = t.brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: t.brightness,
      primary: t.ink,
      onPrimary: t.paper,
      primaryContainer: t.wash,
      onPrimaryContainer: t.ink,
      secondary: t.signal,
      onSecondary: t.onSignal,
      secondaryContainer: t.wash,
      onSecondaryContainer: t.ink,
      tertiary: t.signal,
      onTertiary: t.onSignal,
      error: t.danger,
      onError: t.paper,
      errorContainer: isDark
          ? const Color(0xFF3A1512)
          : const Color(0xFFFBE4E0),
      onErrorContainer: isDark
          ? const Color(0xFFFFD9D3)
          : const Color(0xFF5C120B),
      surface: t.paper,
      onSurface: t.ink,
      onSurfaceVariant: t.graphite,
      surfaceContainerLowest: t.paper,
      surfaceContainerLow: t.wash,
      surfaceContainer: t.wash,
      surfaceContainerHigh: t.wash,
      surfaceContainerHighest: t.rule,
      outline: t.ink,
      outlineVariant: t.rule,
      inverseSurface: t.ink,
      onInverseSurface: t.paper,
      inversePrimary: t.signal,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    TextStyle display(double size, FontWeight weight, double tracking) =>
        TextStyle(
          fontFamily: displayFamily,
          fontSize: size,
          fontWeight: weight,
          letterSpacing: size * tracking,
          height: 1.05,
        );
    TextStyle mono(double size, FontWeight weight) => TextStyle(
      fontFamily: monoFamily,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: size * .05,
    );
    final pill = WidgetStatePropertyAll<OutlinedBorder>(const StadiumBorder());
    final buttonLabel = WidgetStatePropertyAll(mono(12, FontWeight.w600));
    const buttonSize = WidgetStatePropertyAll(Size(44, 44));
    const buttonPadding = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 18),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: t.brightness,
      colorScheme: scheme,
      extensions: [t],
      scaffoldBackgroundColor: t.paper,
      canvasColor: t.paper,
      fontFamily: displayFamily,
      textTheme: TextTheme(
        displayLarge: display(56, FontWeight.w800, -.045),
        displayMedium: display(46, FontWeight.w800, -.045),
        displaySmall: display(40, FontWeight.w800, -.035),
        headlineLarge: display(34, FontWeight.w800, -.035),
        headlineMedium: display(27, FontWeight.w800, -.03),
        headlineSmall: display(24, FontWeight.w800, -.025),
        titleLarge: display(20, FontWeight.w700, -.015),
        titleMedium: display(17, FontWeight.w700, -.01),
        titleSmall: display(15, FontWeight.w700, 0),
        bodyLarge: const TextStyle(fontSize: 17, height: 1.4),
        bodyMedium: const TextStyle(fontSize: 15, height: 1.4),
        bodySmall: const TextStyle(fontSize: 13, height: 1.35),
        labelLarge: mono(12, FontWeight.w600),
        labelMedium: mono(11, FontWeight.w500),
        labelSmall: mono(10, FontWeight.w500),
      ).apply(bodyColor: t.ink, displayColor: t.ink),
      iconTheme: IconThemeData(color: t.ink),
      dividerTheme: DividerThemeData(color: t.rule, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: t.paper,
        foregroundColor: t.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: display(
          20,
          FontWeight.w800,
          -.02,
        ).copyWith(color: t.ink),
      ),
      cardTheme: CardThemeData(
        color: t.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: Border(bottom: BorderSide(color: t.rule)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? t.rule : t.ink,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.disabled) ? t.graphite : t.paper,
          ),
          shape: pill,
          textStyle: buttonLabel,
          minimumSize: buttonSize,
          padding: buttonPadding,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(t.ink),
          side: WidgetStatePropertyAll(BorderSide(color: t.ink, width: 1.5)),
          shape: pill,
          textStyle: buttonLabel,
          minimumSize: buttonSize,
          padding: buttonPadding,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(t.ink),
          shape: pill,
          textStyle: buttonLabel,
          minimumSize: buttonSize,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled) ? t.dim : t.ink,
          ),
          minimumSize: buttonSize,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.signal,
        foregroundColor: t.onSignal,
        elevation: 0,
        shape: const StadiumBorder(),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.paper,
        selectedColor: t.ink,
        disabledColor: t.wash,
        side: BorderSide(color: t.ink, width: 1.2),
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: mono(12, FontWeight.w600).copyWith(
          color: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.selected) ? t.paper : t.ink,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        labelStyle: mono(12, FontWeight.w500).copyWith(color: t.graphite),
        floatingLabelStyle: mono(12, FontWeight.w600).copyWith(color: t.ink),
        hintStyle: TextStyle(color: t.graphite),
        prefixIconColor: t.ink,
        suffixIconColor: t.ink,
        border: UnderlineInputBorder(
          borderSide: BorderSide(color: t.ink, width: 2),
        ),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: t.ink, width: 2),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: t.signal, width: 3),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.ink,
        linearTrackColor: t.rule,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: t.ink,
        inactiveTrackColor: t.rule,
        thumbColor: t.ink,
        overlayColor: t.signal.withValues(alpha: .16),
        trackHeight: 3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? t.paper : t.graphite,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? t.ink : t.wash,
        ),
        trackOutlineColor: WidgetStatePropertyAll(t.ink),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? t.ink
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(t.paper),
        side: BorderSide(color: t.ink, width: 1.5),
        shape: const RoundedRectangleBorder(),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: t.signal,
        textColor: t.onSignal,
        textStyle: mono(10, FontWeight.w600),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.panel,
        contentTextStyle: mono(12, FontWeight.w500).copyWith(color: t.onPanel),
        actionTextColor: t.signal,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.paper,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        titleTextStyle: display(
          24,
          FontWeight.w800,
          -.025,
        ).copyWith(color: t.ink),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.paper,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: t.paper,
        shape: const RoundedRectangleBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(side: BorderSide(color: t.ink)),
        textStyle: TextStyle(color: t.ink, fontSize: 15),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: t.ink,
        textColor: t.ink,
        titleTextStyle: display(
          17,
          FontWeight.w600,
          -.01,
        ).copyWith(color: t.ink),
        subtitleTextStyle: mono(
          11,
          FontWeight.w500,
        ).copyWith(color: t.graphite),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.paper,
        indicatorColor: t.wash,
        labelTextStyle: WidgetStatePropertyAll(mono(11, FontWeight.w600)),
      ),
      focusColor: t.signal.withValues(alpha: .24),
      splashFactory: InkRipple.splashFactory,
    );
  }
}

/// Editorial tokens. Read them with `PodpineTokens.of(context)`.
@immutable
class PodpineTokens extends ThemeExtension<PodpineTokens> {
  const PodpineTokens({
    required this.brightness,
    required this.paper,
    required this.ink,
    required this.signal,
    required this.signalText,
    required this.onSignal,
    required this.graphite,
    required this.dim,
    required this.rule,
    required this.wash,
    required this.panel,
    required this.panelRaised,
    required this.onPanel,
    required this.onPanelMuted,
    required this.danger,
  });

  static const light = PodpineTokens(
    brightness: Brightness.light,
    paper: Color(0xFFFAFAF7),
    ink: Color(0xFF111111),
    signal: Color(0xFFFF4F1A),
    signalText: Color(0xFFC2380A),
    onSignal: Color(0xFF111111),
    graphite: Color(0xFF55554F),
    dim: Color(0xFF8C8C85),
    rule: Color(0xFFDADAD4),
    wash: Color(0xFFF0EFEA),
    panel: Color(0xFF111111),
    panelRaised: Color(0xFF262624),
    onPanel: Color(0xFFEDEDE8),
    onPanelMuted: Color(0xFFA8A8A0),
    danger: Color(0xFFA3261B),
  );

  static const dark = PodpineTokens(
    brightness: Brightness.dark,
    paper: Color(0xFF111111),
    ink: Color(0xFFF2F1EC),
    signal: Color(0xFFFF5A28),
    signalText: Color(0xFFFF5A28),
    onSignal: Color(0xFF111111),
    graphite: Color(0xFFABABA3),
    dim: Color(0xFF75756F),
    rule: Color(0xFF2E2E2B),
    wash: Color(0xFF1B1B19),
    panel: Color(0xFF000000),
    panelRaised: Color(0xFF242422),
    onPanel: Color(0xFFEDEDE8),
    onPanelMuted: Color(0xFFA8A8A0),
    danger: Color(0xFFFF8A7A),
  );

  final Brightness brightness;

  /// Page background.
  final Color paper;

  /// Text, rules at section starts, primary buttons.
  final Color ink;

  /// Playback and new-episode counts only.
  final Color signal;

  /// Signal for text on paper. Light paper needs a deeper orange to pass
  /// 4.5:1 (signal itself is about 2.9:1); dark paper takes signal as is.
  final Color signalText;
  final Color onSignal;

  /// Metadata text (passes 4.5:1 on paper).
  final Color graphite;

  /// Inactive section tabs; large text only.
  final Color dim;

  /// Dividers between items.
  final Color rule;

  /// Faint fill for pressed and inactive surfaces.
  final Color wash;

  /// The black bottom bar and its contents.
  final Color panel;
  final Color panelRaised;
  final Color onPanel;
  final Color onPanelMuted;

  /// Destructive actions only.
  final Color danger;

  static PodpineTokens of(BuildContext context) =>
      Theme.of(context).extension<PodpineTokens>() ?? light;

  /// Metadata style: every number, date and duration is set in mono caps.
  TextStyle mono({
    double size = 11,
    FontWeight weight = FontWeight.w500,
    Color? color,
  }) => TextStyle(
    fontFamily: PodpineTheme.monoFamily,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: size * .05,
    height: 1.3,
    color: color ?? graphite,
  );

  @override
  PodpineTokens copyWith() => this;

  @override
  PodpineTokens lerp(ThemeExtension<PodpineTokens>? other, double t) =>
      t < .5 || other is! PodpineTokens ? this : other;
}
