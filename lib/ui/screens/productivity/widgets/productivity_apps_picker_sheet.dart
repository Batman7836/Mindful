/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/apps/apps_info_provider.dart';
import 'package:mindful/ui/common/application_icon.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_list_tile.dart';
import 'package:mindful/ui/common/styled_text.dart';

/// Opens a modal bottom sheet allowing the user to choose distracting apps
/// to lock until a habit or task is completed.
Future<List<String>?> showProductivityAppsPickerSheet({
  required BuildContext context,
  required List<String> initialSelectedPackages,
}) async {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppConstants.defaultAnimDuration,
      curve: Curves.easeOutBack,
      reverseDuration: AppConstants.defaultAnimDuration,
      reverseCurve: Curves.easeOutBack.flipped,
    ),
    builder: (sheetContext) => _ProductivityAppsPickerSheet(
      initialSelectedPackages: initialSelectedPackages,
    ),
  );
}

class _ProductivityAppsPickerSheet extends ConsumerStatefulWidget {
  const _ProductivityAppsPickerSheet({
    required this.initialSelectedPackages,
  });

  final List<String> initialSelectedPackages;

  @override
  ConsumerState<_ProductivityAppsPickerSheet> createState() =>
      _ProductivityAppsPickerSheetState();
}

class _ProductivityAppsPickerSheetState
    extends ConsumerState<_ProductivityAppsPickerSheet> {
  late final Set<String> _selected;
  String _query = "";

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.initialSelectedPackages);
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(appsInfoProvider);
    final allApps = appsAsync.value?.values.toList() ?? const [];

    final filteredApps = allApps.where((app) {
      if (app.packageName == AppConstants.removedAppPackage ||
          app.packageName == AppConstants.tetheringAppPackage) {
        return false;
      }
      if (_query.isEmpty) return true;
      return app.name.toLowerCase().contains(_query) ||
          app.packageName.toLowerCase().contains(_query);
    }).toList()
      ..sort((a, b) {
        final aSel = _selected.contains(a.packageName);
        final bSel = _selected.contains(b.packageName);
        if (aSel != bSel) return aSel ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            /// Header + Done button
            Row(
              children: [
                Expanded(
                  child: ContentSectionHeader(
                    title: context.locale.productivity_apps_picker_title,
                    padding: const EdgeInsets.only(bottom: 8),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () =>
                      Navigator.of(context).pop(_selected.toList()),
                  child: Text(
                    "${context.locale.productivity_apps_done_button} (${_selected.length})",
                  ),
                ),
              ],
            ),
            8.vBox,

            /// Search field
            TextField(
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: context.locale.productivity_apps_search_hint,
                prefixIcon: const Icon(FluentIcons.search_20_regular),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            12.vBox,

            /// Apps list
            Expanded(
              child: appsAsync.isLoading && filteredApps.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: filteredApps.length,
                      itemBuilder: (context, index) {
                        final app = filteredApps[index];
                        final isSelected = _selected.contains(app.packageName);
                        return DefaultListTile(
                          position:
                              getItemPositionInList(index, filteredApps.length),
                          leading: ApplicationIcon(appInfo: app, size: 16),
                          title: StyledText(
                            app.name,
                            fontSize: 15,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isSelected: isSelected,
                          onPressed: () => setState(() {
                            if (isSelected) {
                              _selected.remove(app.packageName);
                            } else {
                              _selected.add(app.packageName);
                            }
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
