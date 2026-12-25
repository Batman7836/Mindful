/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:mindful/config/navigation/app_routes.dart';
import 'package:mindful/config/app_themes.dart';
import 'package:mindful/config/navigation/app_routes_observer.dart';
import 'package:mindful/config/navigation/navigation_service.dart';
import 'package:mindful/l10n/generated/app_localizations.dart';
import 'package:mindful/providers/system/advanced_config_provider.dart';
import 'package:mindful/providers/system/mindful_settings_provider.dart';

class MindfulApp extends ConsumerWidget {
  const MindfulApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode =
        ref.watch(mindfulSettingsProvider.select((v) => v.themeMode));

    final accentColor =
        ref.watch(mindfulSettingsProvider.select((v) => v.accentColor));

    final localeCode =
        ref.watch(mindfulSettingsProvider.select((v) => v.localeCode));

    final useAmoledDark =
        ref.watch(mindfulSettingsProvider.select((v) => v.useAmoledDark));

    final useDynamicColors =
        ref.watch(mindfulSettingsProvider.select((v) => v.useDynamicColors));

    final disableAnimations =
        ref.watch(advancedConfigProvider.select((v) => v.disableAnimations));

    final overlayAccentSync =
        ref.watch(advancedConfigProvider.select((v) => v.overlayAccentSync));

    final currentOverlayArgb = ref
        .watch(advancedConfigProvider.select((v) => v.overlayAccentColorArgb));

    return DynamicColorBuilder(
      builder: (light, dark) {
        final effectiveSeed = useDynamicColors
            ? (dark?.primary ?? light?.primary)
            : AppTheme.materialColors[accentColor];

        // Keep native overlay accent color synchronized with app theme (#186)
        if (overlayAccentSync && effectiveSeed != null) {
          final seedArgb = effectiveSeed.toARGB32();
          if (seedArgb != currentOverlayArgb) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              ref
                  .read(advancedConfigProvider.notifier)
                  .updateConfig((c) => c.copyWith(overlayAccentColorArgb: seedArgb));
            });
          }
        }

        /// Apply transparent color to system ui background
        WidgetsBinding.instance.addPostFrameCallback(
          (timeStamp) => SystemChrome.setSystemUIOverlayStyle(
            const SystemUiOverlayStyle(
              systemNavigationBarContrastEnforced: true,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            ),
          ),
        );

        return MaterialApp(
          debugShowCheckedModeBanner: false,

          /// Themes
          themeAnimationDuration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 200),
          themeAnimationCurve: Curves.ease,
          themeMode: ThemeMode.values[themeMode.index],
          darkTheme: AppTheme.darkTheme(
            isAmoled: useAmoledDark,
            seedColor: useDynamicColors
                ? dark?.primary
                : AppTheme.materialColors[accentColor],
          ),
          theme: AppTheme.lightTheme(
            seedColor: useDynamicColors
                ? light?.primary
                : AppTheme.materialColors[accentColor],
          ),

          /// Localization
          locale: Locale(localeCode),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],

          /// Navigation
          initialRoute: AppRoutes.rootSplashPath,
          routes: AppRoutes.routes,
          navigatorKey: NavigationService.navigatorKey,
          navigatorObservers: [AppRoutesObserver.instance],
          builder: (context, child) {
            Widget wrapped = SkeletonizerConfig(
              data: AppTheme.skeletonizerConfig(
                isDark: Theme.of(context).brightness == Brightness.dark,
              ),
              child: child ?? const SizedBox.shrink(),
            );
            if (disableAnimations) {
              wrapped = MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: wrapped,
              );
            }
            return wrapped;
          },
        );
      },
    );
  }
}
