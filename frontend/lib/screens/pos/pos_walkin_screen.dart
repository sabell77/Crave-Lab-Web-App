import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:frontend/core/constants/api_constants.dart';
import 'package:frontend/core/services/api_service.dart';
import 'package:frontend/models/addon_model.dart';
import 'package:frontend/models/combo_model.dart';
import 'package:frontend/models/menu_item_model.dart';
import 'package:frontend/providers/catalog_provider.dart';
import 'package:frontend/widgets/cravelab_app_bar.dart';
import 'live_queue_screen.dart';

class _PosCartLine {
  final MenuItem? item;
  final Combo? combo;
  String? sweetness;
  String? iceLevel;
  Map<int, String> comboItemCustomisations;
  List<Addon> addons;
  String note;
  int qty;

  _PosCartLine({
    this.item,
    this.combo,
    this.sweetness,
    this.iceLevel,
    Map<int, String>? comboItemCustomisations,
    required this.addons,
    this.note = '',
    this.qty = 1,
  })  : assert(item != null || combo != null),
        comboItemCustomisations = comboItemCustomisations ?? {};

  bool get isCombo => combo != null;

  String get displayName => isCombo ? combo!.name : item!.name;

  double get basePrice => isCombo ? combo!.comboPrice : item!.price;

  double get addonsTotal =>
      addons.fold<double>(0.0, (sum, addon) => sum + addon.price);

  double get unitPrice => basePrice + addonsTotal;

  String get details {
    final parts = <String>[];

    if (isCombo) {
      final bundleParts = <String>[];
      for (int i = 0; i < combo!.items.length; i++) {
        final ci = combo!.items[i];
        final custom = comboItemCustomisations[i];
        final label = '${ci.quantity}x ${ci.menuItem.name}';
        bundleParts.add(
          (custom != null && custom.isNotEmpty) ? '$label ($custom)' : label,
        );
      }
      if (bundleParts.isNotEmpty) {
        parts.add(bundleParts.join(', '));
      } else {
        parts.add('Combo Bundle');
      }
    } else {
      final temp = item!.temperature.trim();
      final tempLower = temp.toLowerCase();
      final isDrink = tempLower == 'hot' || tempLower == 'iced';

      if (isDrink) {
        parts.add(temp);
        if (sweetness != null && sweetness!.isNotEmpty) {
          parts.add('$sweetness Sugar');
        }
        if (tempLower == 'iced' && iceLevel != null && iceLevel!.isNotEmpty) {
          parts.add(iceLevel!);
        }
      } else {
        parts.add(temp.isNotEmpty ? temp : 'Dessert');
      }
    }

    if (addons.isNotEmpty) {
      parts.add('+ ${addons.map((a) => a.name).join(', ')}');
    }

    if (note.trim().isNotEmpty) {
      parts.add('Note: ${note.trim()}');
    }

    return parts.join(' • ');
  }

  String get signature {
    final sortedIds = addons.map((a) => a.addonId).toList()..sort();
    if (isCombo) {
      final sortedCustom = comboItemCustomisations.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final customSig =
      sortedCustom.map((e) => '${e.key}:${e.value}').join(';');
      return 'COMBO|${combo!.name}|$customSig|${sortedIds.join(",")}|${note.trim()}';
    }
    return 'ITEM|${item!.itemId}|${sweetness ?? ''}|${iceLevel ?? ''}|${sortedIds.join(",")}|${note.trim()}';
  }
}

class PosWalkinScreen extends StatefulWidget {
  const PosWalkinScreen({super.key});

  @override
  State<PosWalkinScreen> createState() => _PosWalkinScreenState();
}

class _PosWalkinScreenState extends State<PosWalkinScreen> {
  static const Color _espresso = Color(0xFF1C1410);
  static const Color _matcha = Color(0xFF2E6F40);
  static const Color _caramel = Color(0xFFD97724);
  static const Color _oat = Color(0xFFFAF7F2);
  static const Color _sand = Color(0xFFEAE2D6);
  static const Color _terracotta = Color(0xFFDC2626);

  final List<_PosCartLine> _posCart = [];
  String _selectedCategory = 'All';
  String _paymentMethod = 'Cash'; // 'Cash' | 'DuitNow QR'
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncCatalogAndCombos();
    });
  }

  Future<void> _syncCatalogAndCombos() async {
    final catalog = context.read<CatalogProvider>();
    await Future.wait([
      catalog.fetchCatalog(),
      catalog.fetchCombos(),
    ]);
  }

  double get _posTotal =>
      _posCart.fold(0.0, (sum, line) => sum + (line.unitPrice * line.qty));

  Future<void> _openItemAddonDialog(
      MenuItem item, {
        _PosCartLine? existingLine,
      }) async {
    if (!item.isAvailable && existingLine == null) return;

    final tempLower = item.temperature.trim().toLowerCase();
    final isDrink = tempLower == 'hot' || tempLower == 'iced';
    final isIced = tempLower == 'iced';

    String selectedSweetness = existingLine?.sweetness ?? '100%';
    String selectedIce = existingLine?.iceLevel ?? 'Normal Ice';
    final selectedAddonIds = Set<int>.from(
      existingLine?.addons.map((a) => a.addonId) ?? const <int>[],
    );
    int qty = existingLine?.qty ?? 1;
    final noteController =
    TextEditingController(text: existingLine?.note ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return Consumer<CatalogProvider>(
          builder: (ctx, catalog, _) {
            final availableAddons = Addon.filterForCategory(
              catalog.addons,
              item.category,
            );

            return StatefulBuilder(
              builder: (ctx, setDialogState) {
                final selectedAddonObjects = availableAddons
                    .where((a) => selectedAddonIds.contains(a.addonId))
                    .toList();
                final addonsTotal = selectedAddonObjects.fold<double>(
                  0.0,
                      (sum, a) => sum + a.price,
                );
                final lineTotal = (item.price + addonsTotal) * qty;

                return AlertDialog(
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(20, 18, 14, 6),
                  contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                  title: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _espresso,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Base RM ${item.price.toStringAsFixed(2)} • ${item.category}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF78716C),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: _espresso),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isDrink) ...[
                            const Text(
                              'SWEETNESS LEVEL',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Color(0xFF78716C),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: const ['0%', '25%', '50%', '75%', '100%']
                                  .map((sugar) {
                                final active = selectedSweetness == sugar;
                                return ChoiceChip(
                                  label: Text(sugar),
                                  selected: active,
                                  selectedColor: _espresso,
                                  backgroundColor: _oat,
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active ? Colors.white : _espresso,
                                  ),
                                  onSelected: (_) => setDialogState(
                                        () => selectedSweetness = sugar,
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (isIced) ...[
                            const Text(
                              'ICE LEVEL',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Color(0xFF78716C),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: const [
                                'No Ice',
                                'Less Ice',
                                'Normal Ice',
                                'Extra Ice',
                              ].map((ice) {
                                final active = selectedIce == ice;
                                return ChoiceChip(
                                  label: Text(ice),
                                  selected: active,
                                  selectedColor: _espresso,
                                  backgroundColor: _oat,
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active ? Colors.white : _espresso,
                                  ),
                                  onSelected: (_) =>
                                      setDialogState(() => selectedIce = ice),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                          ],
                          ..._buildAddonChecklist(
                            catalog: catalog,
                            availableAddons: availableAddons,
                            selectedAddonIds: selectedAddonIds,
                            setDialogState: setDialogState,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: noteController,
                            decoration: InputDecoration(
                              labelText: 'Counter Note (optional)',
                              hintText: 'e.g. Separate cup, no straw...',
                              filled: true,
                              fillColor: _oat,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _sand),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildDialogQtyRow(qty, (next) {
                            setDialogState(() => qty = next);
                          }),
                        ],
                      ),
                    ),
                  ),
                  actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  actions: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _matcha,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        onPressed: () {
                          final sortedAddons = List<Addon>.from(
                            selectedAddonObjects,
                          )..sort((a, b) => a.addonId.compareTo(b.addonId));

                          final newLine = _PosCartLine(
                            item: item,
                            sweetness: isDrink ? selectedSweetness : null,
                            iceLevel: isIced ? selectedIce : null,
                            addons: sortedAddons,
                            note: noteController.text.trim(),
                            qty: qty,
                          );

                          _upsertCartLine(newLine, existingLine: existingLine);
                          Navigator.pop(ctx);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              existingLine != null
                                  ? 'Update Ticket Item'
                                  : 'Add to Ticket',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'RM ${lineTotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    noteController.dispose();
  }

  Future<void> _openComboAddonDialog(
      Combo combo, {
        _PosCartLine? existingLine,
      }) async {
    final available = combo.isActive && combo.isAvailable;
    if (!available && existingLine == null) return;

    final Map<int, String> sweetnessByIndex = {};
    final Map<int, String> iceByIndex = {};

    for (int i = 0; i < combo.items.length; i++) {
      final menuItem = combo.items[i].menuItem;
      final tempLower = menuItem.temperature.trim().toLowerCase();
      if (tempLower == 'hot' || tempLower == 'iced') {
        sweetnessByIndex[i] = '100%';
        if (tempLower == 'iced') {
          iceByIndex[i] = 'Normal Ice';
        }
      }
      final prev = existingLine?.comboItemCustomisations[i];
      if (prev != null && prev.isNotEmpty) {
        for (final part in prev.split('•')) {
          final trimmed = part.trim();
          if (trimmed.endsWith('Sugar')) {
            sweetnessByIndex[i] = trimmed.replaceAll(' Sugar', '');
          } else if (trimmed.contains('Ice')) {
            iceByIndex[i] = trimmed;
          }
        }
      }
    }

    final selectedAddonIds = Set<int>.from(
      existingLine?.addons.map((a) => a.addonId) ?? const <int>[],
    );
    int qty = existingLine?.qty ?? 1;
    final noteController =
    TextEditingController(text: existingLine?.note ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return Consumer<CatalogProvider>(
          builder: (ctx, catalog, _) {
            final availableAddons = Addon.filterForCategories(
              catalog.addons,
              combo.items.map((comboItem) => comboItem.menuItem.category),
            );

            return StatefulBuilder(
              builder: (ctx, setDialogState) {
                final selectedAddonObjects = availableAddons
                    .where((a) => selectedAddonIds.contains(a.addonId))
                    .toList();
                final addonsTotal = selectedAddonObjects.fold<double>(
                  0.0,
                      (sum, a) => sum + a.price,
                );
                final lineTotal = (combo.comboPrice + addonsTotal) * qty;

                return AlertDialog(
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                  titlePadding: const EdgeInsets.fromLTRB(20, 18, 14, 6),
                  contentPadding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                  title: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _caramel.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'COMBO BUNDLE',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: _caramel,
                                    ),
                                  ),
                                ),
                                if (combo.savings > 0) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    'Save RM ${combo.savings.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: _matcha,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              combo.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _espresso,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Bundle Price RM ${combo.comboPrice.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF78716C),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded, color: _espresso),
                      ),
                    ],
                  ),
                  content: SizedBox(
                    width: 440,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'INCLUDED ITEMS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: Color(0xFF78716C),
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...List.generate(combo.items.length, (i) {
                            final ci = combo.items[i];
                            final mItem = ci.menuItem;
                            final tempLower =
                            mItem.temperature.trim().toLowerCase();
                            final isDrink =
                                tempLower == 'hot' || tempLower == 'iced';
                            final isIced = tempLower == 'iced';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _oat,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _sand),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 15,
                                        color: _caramel,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${ci.quantity}x ${mItem.name}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: _espresso,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        mItem.temperature.isNotEmpty
                                            ? mItem.temperature
                                            : mItem.category,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF78716C),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (isDrink) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: const [
                                        '0%',
                                        '25%',
                                        '50%',
                                        '75%',
                                        '100%',
                                      ].map((sugar) {
                                        final active =
                                            sweetnessByIndex[i] == sugar;
                                        return ChoiceChip(
                                          label: Text('$sugar Sugar'),
                                          selected: active,
                                          selectedColor: _espresso,
                                          backgroundColor: Colors.white,
                                          visualDensity: VisualDensity.compact,
                                          labelStyle: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: active
                                                ? Colors.white
                                                : _espresso,
                                          ),
                                          onSelected: (_) => setDialogState(
                                                () => sweetnessByIndex[i] = sugar,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                  if (isIced) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: const [
                                        'No Ice',
                                        'Less Ice',
                                        'Normal Ice',
                                        'Extra Ice',
                                      ].map((ice) {
                                        final active = iceByIndex[i] == ice;
                                        return ChoiceChip(
                                          label: Text(ice),
                                          selected: active,
                                          selectedColor: _espresso,
                                          backgroundColor: Colors.white,
                                          visualDensity: VisualDensity.compact,
                                          labelStyle: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: active
                                                ? Colors.white
                                                : _espresso,
                                          ),
                                          onSelected: (_) => setDialogState(
                                                () => iceByIndex[i] = ice,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 6),
                          ..._buildAddonChecklist(
                            catalog: catalog,
                            availableAddons: availableAddons,
                            selectedAddonIds: selectedAddonIds,
                            setDialogState: setDialogState,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: noteController,
                            decoration: InputDecoration(
                              labelText: 'Counter Note (optional)',
                              hintText: 'e.g. Pack separately...',
                              filled: true,
                              fillColor: _oat,
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _sand),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildDialogQtyRow(qty, (next) {
                            setDialogState(() => qty = next);
                          }),
                        ],
                      ),
                    ),
                  ),
                  actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  actions: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _matcha,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        onPressed: () {
                          final sortedAddons = List<Addon>.from(
                            selectedAddonObjects,
                          )..sort((a, b) => a.addonId.compareTo(b.addonId));

                          final Map<int, String> customMap = {};
                          for (int i = 0; i < combo.items.length; i++) {
                            final temp =
                            combo.items[i].menuItem.temperature.trim();
                            final tempLower = temp.toLowerCase();
                            final itemParts = <String>[];
                            if (tempLower == 'hot' || tempLower == 'iced') {
                              itemParts.add(temp);
                              if (sweetnessByIndex[i] != null) {
                                itemParts.add('${sweetnessByIndex[i]} Sugar');
                              }
                              if (tempLower == 'iced' &&
                                  iceByIndex[i] != null) {
                                itemParts.add(iceByIndex[i]!);
                              }
                            }
                            if (itemParts.isNotEmpty) {
                              customMap[i] = itemParts.join(' • ');
                            }
                          }

                          final newLine = _PosCartLine(
                            combo: combo,
                            comboItemCustomisations: customMap,
                            addons: sortedAddons,
                            note: noteController.text.trim(),
                            qty: qty,
                          );

                          _upsertCartLine(newLine, existingLine: existingLine);
                          Navigator.pop(ctx);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              existingLine != null
                                  ? 'Update Combo Ticket'
                                  : 'Add Combo to Ticket',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'RM ${lineTotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    noteController.dispose();
  }

  List<Widget> _buildAddonChecklist({
    required CatalogProvider catalog,
    required List<Addon> availableAddons,
    required Set<int> selectedAddonIds,
    required StateSetter setDialogState,
  }) {
    return [
      const Text(
        'ADD-ONS',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: Color(0xFF78716C),
        ),
      ),
      const SizedBox(height: 8),
      if (catalog.isLoading && catalog.addons.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: CircularProgressIndicator(color: _espresso),
          ),
        )
      else if (catalog.addons.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'No add-ons available.',
            style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
          ),
        )
      else if (availableAddons.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'All add-ons are currently sold out.',
              style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
            ),
          )
        else
          ...availableAddons.map((addon) {
            final checked = selectedAddonIds.contains(addon.addonId);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () {
                  setDialogState(() {
                    if (checked) {
                      selectedAddonIds.remove(addon.addonId);
                    } else {
                      selectedAddonIds.add(addon.addonId);
                    }
                  });
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: checked ? const Color(0xFFFEF3C7) : _oat,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: checked ? _caramel : _sand),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        checked
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 19,
                        color: checked ? _caramel : _espresso,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          addon.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _espresso,
                          ),
                        ),
                      ),
                      Text(
                        '+ RM ${addon.price.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _caramel,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
    ];
  }

  Widget _buildDialogQtyRow(int qty, ValueChanged<int> onChanged) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'QUANTITY',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            color: Color(0xFF78716C),
          ),
        ),
        Row(
          children: [
            IconButton(
              onPressed: qty > 1 ? () => onChanged(qty - 1) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text(
              '$qty',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _espresso,
              ),
            ),
            IconButton(
              onPressed: () => onChanged(qty + 1),
              icon: const Icon(
                Icons.add_circle_outline,
                color: _espresso,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _upsertCartLine(_PosCartLine newLine, {_PosCartLine? existingLine}) {
    setState(() {
      if (existingLine != null) {
        final idx = _posCart.indexOf(existingLine);
        if (idx >= 0) {
          _posCart[idx] = newLine;
        }
      } else {
        final existingIdx = _posCart.indexWhere(
              (l) => l.signature == newLine.signature,
        );
        if (existingIdx >= 0) {
          _posCart[existingIdx].qty += newLine.qty;
        } else {
          _posCart.add(newLine);
        }
      }
    });
  }

  void _updateLineQty(_PosCartLine line, int delta) {
    setState(() {
      line.qty += delta;
      if (line.qty <= 0) {
        _posCart.remove(line);
      }
    });
  }

  Future<void> _submitWalkInOrder() async {
    if (_posCart.isEmpty || _isSubmitting) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select walk-in items first.'),
          backgroundColor: _caramel,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final rand = Random();
    final newOrderId = 'CL-${8843 + rand.nextInt(900)}';
    final pinCode = '${1000 + rand.nextInt(9000)}';
    final counterLabel = 'Walk-In Counter #${15 + rand.nextInt(40)}';
    final total = double.parse(_posTotal.toStringAsFixed(2));

    final orderItems = _posCart.map((line) {
      return CafeOrderItem(
        name: line.displayName,
        details: line.details,
        qty: line.qty,
        total: double.parse((line.unitPrice * line.qty).toStringAsFixed(2)),
      );
    }).toList();

    String savedOrderId = newOrderId;
    String savedPinCode = pinCode;

    try {
      final dynamic res = await ApiService.post(
        '${ApiConstants.baseUrl}/orders/create_walkin.php',
        {
          'order_id': newOrderId,
          'customer_name': counterLabel,
          'payment_method': _paymentMethod,
          'total_payable': total,
          'pin_code': pinCode,
          'items': _posCart.map((line) {
            final basePayload = <String, dynamic>{
              'is_combo': line.isCombo,
              'name': line.displayName,
              'addon_ids': line.addons.map((a) => a.addonId).toList(),
              'addons': line.addons
                  .map((a) => {
                'addon_id': a.addonId,
                'name': a.name,
                'price': a.price,
              })
                  .toList(),
              'details': line.details,
              'unit_price': double.parse(line.unitPrice.toStringAsFixed(2)),
              'qty': line.qty,
              'total': double.parse(
                (line.unitPrice * line.qty).toStringAsFixed(2),
              ),
            };

            if (line.isCombo) {
              basePayload['combo_items'] = line.combo!.items
                  .asMap()
                  .entries
                  .map((e) => {
                'item_id': e.value.menuItem.itemId,
                'name': e.value.menuItem.name,
                'qty': e.value.quantity,
                'customisation':
                line.comboItemCustomisations[e.key] ?? '',
              })
                  .toList();
            } else {
              basePayload['item_id'] = line.item!.itemId;
              basePayload['sweetness'] = line.sweetness;
              basePayload['ice_level'] = line.iceLevel;
            }

            return basePayload;
          }).toList(),
        },
      );

      if (res is Map) {
        final failed = res['success'] == false || res['status'] == 'error';
        if (failed) {
          final err = res['error'];
          final msg = (err is Map ? err['message'] : null) ??
              res['message'] ??
              'Server rejected walk-in order.';
          throw Exception(msg.toString());
        }

        final data = res['data'] is Map ? res['data'] as Map : res;
        final serverOrderId = data['order_code'] ?? data['order_id'];
        final serverPin = data['pin_code'] ?? data['handover_pin'];
        if (serverOrderId != null &&
            serverOrderId.toString().trim().isNotEmpty) {
          savedOrderId = serverOrderId.toString().trim();
        }
        if (serverPin != null && serverPin.toString().trim().isNotEmpty) {
          savedPinCode = serverPin.toString().trim();
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to save walk-in order: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: _terracotta,
        ),
      );
      return;
    }

    final displayOrderId =
    savedOrderId.startsWith('#') ? savedOrderId : '#$savedOrderId';

    final createdOrder = CafeOrder(
      orderId: savedOrderId,
      source: 'WALK-IN',
      customerName: counterLabel,
      customerPhone: 'Counter',
      items: orderItems,
      fulfilmentMethod: 'pickup',
      fulfilmentDetail: 'Counter Immediate',
      subtotal: total,
      totalPayable: total,
      paymentMethod: _paymentMethod,
      status: 'Preparing',
      pinCode: savedPinCode,
      timestamp: 'Just now',
    );

    CraveLabOrderStore.orders.insert(0, createdOrder);

    if (!mounted) return;
    setState(() {
      _posCart.clear();
      _isSubmitting = false;
    });

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Walk-In Order Sent to Kitchen',
          style: TextStyle(fontWeight: FontWeight.w800, color: _espresso),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Order $displayOrderId ($_paymentMethod) is now in the Live Kitchen Queue.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF57534E)),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _caramel, width: 1.5),
              ),
              child: Column(
                children: [
                  const Text(
                    'HANDOVER PIN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: Color(0xFF78350F),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    savedPinCode,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 8,
                      color: _espresso,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('New Walk-In'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _espresso,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LiveQueueScreen()),
              );
            },
            child: const Text('Open Live Queue →'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();

    final List<Combo> visibleCombos =
    (_selectedCategory == 'All' || _selectedCategory == 'Combos')
        ? catalog.combos
        : const <Combo>[];

    final List<MenuItem> visibleItems = _selectedCategory == 'Combos'
        ? const <MenuItem>[]
        : (_selectedCategory == 'All'
        ? catalog.menuItems
        : catalog.menuItems
        .where((i) => i.category == _selectedCategory)
        .toList());

    return Scaffold(
      backgroundColor: _oat,
      appBar: CraveLabAppBar(
        subtitle: 'Walk-In POS (FR-POS-01)',
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LiveQueueScreen()),
              );
            },
            icon: const Icon(Icons.kitchen_rounded, size: 18, color: _caramel),
            label: const Text(
              'Live Queue',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;

          final catalogPane = _buildCatalogPane(
            catalog: catalog,
            combos: visibleCombos,
            items: visibleItems,
            isWide: isWide,
          );
          final ticketPane = _buildTicketPane(isWide);

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 6, child: catalogPane),
                Container(width: 1, color: _sand),
                Expanded(flex: 4, child: ticketPane),
              ],
            );
          }

          return SingleChildScrollView(
            child: Column(
              children: [
                catalogPane,
                const Divider(height: 1, color: _sand),
                ticketPane,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCatalogPane({
    required CatalogProvider catalog,
    required List<Combo> combos,
    required List<MenuItem> items,
    required bool isWide,
  }) {
    final categoryTabs = <String>[
      'All',
      'Combos',
      ...catalog.categories.where((c) => c != 'All' && c != 'Combos'),
    ];

    final totalTiles = combos.length + items.length;
    Widget bodyContent;

    if (catalog.isLoading &&
        catalog.menuItems.isEmpty &&
        catalog.combos.isEmpty) {
      bodyContent = const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: CircularProgressIndicator(color: _espresso),
        ),
      );
    } else if (catalog.errorMessage != null &&
        catalog.menuItems.isEmpty &&
        catalog.combos.isEmpty) {
      bodyContent = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 36, color: _terracotta),
              const SizedBox(height: 8),
              const Text(
                'Failed to load menu from database',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _espresso,
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: _syncCatalogAndCombos,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    } else if (totalTiles == 0) {
      bodyContent = const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Text(
            'No items available in this category.',
            style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
          ),
        ),
      );
    } else {
      bodyContent = GridView.builder(
        shrinkWrap: !isWide,
        physics: isWide
            ? const BouncingScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        itemCount: totalTiles,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: isWide ? 3 : 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 92,
        ),
        itemBuilder: (_, idx) {
          if (idx < combos.length) {
            final combo = combos[idx];
            final available = combo.isActive && combo.isAvailable;

            return InkWell(
              onTap: available ? () => _openComboAddonDialog(combo) : null,
              borderRadius: BorderRadius.circular(14),
              child: Opacity(
                opacity: available ? 1.0 : 0.48,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: available
                        ? const Color(0xFFFFFBEB)
                        : const Color(0xFFF5F5F4),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color:
                      available ? _caramel.withValues(alpha: 0.45) : _sand,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        combo.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _espresso,
                          height: 1.2,
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            available
                                ? 'RM ${combo.comboPrice.toStringAsFixed(2)}'
                                : 'SOLD OUT',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: available ? _matcha : _terracotta,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _caramel.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'COMBO',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: _caramel,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final item = items[idx - combos.length];
          final tempUpper = item.temperature.trim().toUpperCase();
          final tag = tempUpper == 'DESSERT' || tempUpper.isEmpty
              ? 'DSRT'
              : tempUpper;

          return InkWell(
            onTap: item.isAvailable ? () => _openItemAddonDialog(item) : null,
            borderRadius: BorderRadius.circular(14),
            child: Opacity(
              opacity: item.isAvailable ? 1.0 : 0.48,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: item.isAvailable ? _oat : const Color(0xFFF5F5F4),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _sand),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _espresso,
                        height: 1.2,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          item.isAvailable
                              ? 'RM ${item.price.toStringAsFixed(2)}'
                              : 'SOLD OUT',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: item.isAvailable ? _caramel : _terracotta,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tag,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF57534E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'WALK-IN QUICK POS',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: _espresso,
                ),
              ),
              Row(
                children: [
                  const Text(
                    'Tap item or combo',
                    style: TextStyle(fontSize: 12, color: Color(0xFF78716C)),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Sync Menu, Combos & Add-Ons',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                    catalog.isLoading ? null : _syncCatalogAndCombos,
                    icon: const Icon(
                      Icons.sync_rounded,
                      size: 18,
                      color: _espresso,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categoryTabs.map((cat) {
                final selected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                    selectedColor: _espresso,
                    backgroundColor: _oat,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : _espresso,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                      side: const BorderSide(color: _sand),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          if (isWide) Expanded(child: bodyContent) else bodyContent,
        ],
      ),
    );
  }

  Widget _buildTicketPane(bool isWide) {
    final ticketCard = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sand),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Walk-In Ticket',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _espresso,
                ),
              ),
              if (_posCart.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _posCart.clear()),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _terracotta,
                    ),
                  ),
                ),
            ],
          ),
          const Divider(color: _sand),
          if (_posCart.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  'No walk-in items selected',
                  style: TextStyle(fontSize: 12, color: Color(0xFFA8A29E)),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _posCart.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, idx) {
                final line = _posCart[idx];
                return Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _oat,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _sand),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (line.isCombo) ...[
                                  Container(
                                    margin: const EdgeInsets.only(right: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _caramel.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'COMBO',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: _caramel,
                                      ),
                                    ),
                                  ),
                                ],
                                Expanded(
                                  child: Text(
                                    line.displayName,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _espresso,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              line.details,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF78716C),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'RM ${(line.unitPrice * line.qty).toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _caramel,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit Customisation & Add-Ons',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          if (line.isCombo) {
                            _openComboAddonDialog(
                              line.combo!,
                              existingLine: line,
                            );
                          } else {
                            _openItemAddonDialog(
                              line.item!,
                              existingLine: line,
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: _espresso,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _updateLineQty(line, -1),
                        icon: const Icon(Icons.remove_circle_outline, size: 18),
                      ),
                      Text(
                        '${line.qty}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _updateLineQty(line, 1),
                        icon: const Icon(
                          Icons.add_circle_outline,
                          size: 18,
                          color: _espresso,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildPaymentOption('Cash', Icons.payments_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildPaymentOption('DuitNow QR', Icons.qr_code_2),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _matcha,
                foregroundColor: Colors.white,
                padding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              onPressed: _isSubmitting ? null : _submitWalkInOrder,
              child: _isSubmitting
                  ? const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Submitting...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              )
                  : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Submit Walk-In Order',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'RM ${_posTotal.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      color: _oat,
      padding: const EdgeInsets.all(20),
      child: isWide ? SingleChildScrollView(child: ticketCard) : ticketCard,
    );
  }

  Widget _buildPaymentOption(String label, IconData icon) {
    final selected = _paymentMethod == label;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = label),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? _espresso : _oat,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _espresso : _sand),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: selected ? Colors.white : _espresso),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : _espresso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}