import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';
import 'hairline_divider.dart';

/// Option item shown in a searchable bottom-sheet picker.
class SearchablePickerOption<T> {
  const SearchablePickerOption({
    required this.value,
    required this.label,
    this.subtitle,
  });

  final T value;
  final String label;
  final String? subtitle;
}

/// Opens a modal bottom sheet with a live search bar for large option lists.
Future<T?> showSearchablePickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<SearchablePickerOption<T>> options,
  T? selectedValue,
  String? searchHint,
  String? emptyText,
}) {
  final c = context.bbcColors;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(BbcRadius.container),
      ),
    ),
    builder: (sheetContext) => _SearchablePickerSheet<T>(
      title: title,
      options: options,
      selectedValue: selectedValue,
      searchHint: searchHint,
      emptyText: emptyText,
    ),
  );
}

/// Dropdown-like field that opens a searchable bottom sheet on tap.
class SearchablePickerField<T> extends StatelessWidget {
  const SearchablePickerField({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onChanged,
    required this.sheetTitle,
    this.labelText,
    this.placeholder,
    this.searchHint,
    this.emptyText,
  });

  final List<SearchablePickerOption<T>> options;
  final T? selectedValue;
  final ValueChanged<T> onChanged;
  final String sheetTitle;
  final String? labelText;
  final String? placeholder;
  final String? searchHint;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    SearchablePickerOption<T>? current;
    for (final option in options) {
      if (option.value == selectedValue) {
        current = option;
        break;
      }
    }
    final displayText = current?.label ?? placeholder ?? '';
    final hasSelection = current != null;

    return InkWell(
      borderRadius: BorderRadius.circular(BbcRadius.control),
      onTap: options.isEmpty
          ? null
          : () async {
              final picked = await showSearchablePickerSheet<T>(
                context,
                title: sheetTitle,
                options: options,
                selectedValue: selectedValue,
                searchHint: searchHint,
                emptyText: emptyText,
              );
              if (picked != null) {
                onChanged(picked);
              }
            },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: labelText,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.sm,
            vertical: 12,
          ),
          suffixIcon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: c.inkSecondary,
          ),
        ),
        child: Text(
          displayText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BbcTypography.body.copyWith(
            color: hasSelection ? c.inkPrimary : c.inkTertiary,
          ),
        ),
      ),
    );
  }
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  const _SearchablePickerSheet({
    required this.title,
    required this.options,
    this.selectedValue,
    this.searchHint,
    this.emptyText,
  });

  final String title;
  final List<SearchablePickerOption<T>> options;
  final T? selectedValue;
  final String? searchHint;
  final String? emptyText;

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<_SearchablePickerSheet<T>> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SearchablePickerOption<T>> get _filtered {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return widget.options;
    return widget.options.where((option) {
      if (option.label.toLowerCase().contains(q)) return true;
      final sub = option.subtitle;
      return sub != null && sub.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final items = _filtered;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.78;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                BbcSpacing.md,
                BbcSpacing.sm,
                BbcSpacing.xs,
                BbcSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: BbcTypography.sectionTitle
                          .copyWith(color: c.inkPrimary),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: c.inkSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                BbcSpacing.md,
                0,
                BbcSpacing.md,
                BbcSpacing.sm,
              ),
              child: TextField(
                controller: _searchController,
                autofocus: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: c.inkTertiary,
                    size: 20,
                  ),
                  hintText: widget.searchHint ?? 'Suchen...',
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            size: 18,
                            color: c.inkTertiary,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
            const HairlineDivider(),
            Flexible(
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(BbcSpacing.xl),
                      child: Text(
                        widget.emptyText ?? 'Keine Treffer',
                        textAlign: TextAlign.center,
                        style: BbcTypography.body.copyWith(color: c.inkSecondary),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const HairlineDivider(),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isSelected = item.value == widget.selectedValue;
                        return ListTile(
                          title: Text(
                            item.label,
                            style: BbcTypography.body.copyWith(
                              color: isSelected ? c.brandPrimary : c.inkPrimary,
                              fontWeight:
                                  isSelected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                          subtitle: item.subtitle != null &&
                                  item.subtitle!.trim().isNotEmpty
                              ? Text(
                                  item.subtitle!,
                                  style: BbcTypography.caption
                                      .copyWith(color: c.inkSecondary),
                                )
                              : null,
                          trailing: isSelected
                              ? Icon(Icons.check_rounded, color: c.brandPrimary)
                              : null,
                          onTap: () => Navigator.of(context).pop(item.value),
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
