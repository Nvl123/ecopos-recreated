import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Kategori management screen with drag handles, color dots, delete actions,
/// and a floating add button.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  static const List<Color> _presetColors = [
    Color(0xFFD62B2B),
    Color(0xFF9C51E0),
    Color(0xFFE9B949),
    Color(0xFFF05E9B),
    Color(0xFF1B8A4E),
    Color(0xFF17A2F5),
    Color(0xFF5D2EC2),
    Color(0xFFD946D6),
    Color(0xFF8C6239),
    Color(0xFF3E9AB2),
    Color(0xFF832263),
    Color(0xFF5A5397),
    Color(0xFFF57C2A),
    Color(0xFF00B893),
    Color(0xFF5A6EE8),
  ];

  Future<void> _openCategoryDialog({CategoryItem? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    Color selectedColor = existing?.color ?? _presetColors.first;

    final result = await showDialog<({String name, Color color})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Tambah Kategori' : 'Ubah Kategori'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: ecoText(size: 14.5, color: EcoColors.textDark),
                cursorColor: EcoColors.greenDeep,
                decoration: InputDecoration(
                  labelText: 'Nama kategori',
                  labelStyle: ecoText(size: 14, color: EcoColors.text),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Warna',
                style: ecoText(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: EcoColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final color in _presetColors)
                    GestureDetector(
                      onTap: () => setDialogState(() => selectedColor = color),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: selectedColor == color
                              ? Border.all(color: Colors.black54, width: 2.5)
                              : null,
                        ),
                        child: selectedColor == color
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Batal',
                style: ecoText(
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: EcoColors.text,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                Navigator.of(ctx).pop((name: name, color: selectedColor));
              },
              child: Text(
                existing == null ? 'Tambah' : 'Simpan',
                style: ecoText(
                  size: 14.5,
                  weight: FontWeight.w700,
                  color: EcoColors.greenDeep,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    if (result == null || !mounted) return;
    final state = EcoScope.read(context);
    if (existing == null) {
      state.addCategory(result.name, result.color);
      showEcoSnack(context, 'Kategori "${result.name}" ditambahkan');
    } else {
      state.updateCategory(existing.id, result.name, result.color);
      showEcoSnack(context, 'Kategori "${result.name}" diperbarui');
    }
  }

  Future<void> _confirmDelete(CategoryItem cat) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Kategori',
      message: 'Hapus kategori "${cat.name}"?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    EcoScope.read(context).removeCategory(cat.id);
    showEcoSnack(context, 'Kategori "${cat.name}" dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final items = state.categoryItems;

    return EcoScaffold(
      bodyColor: Colors.white,
      header: EcoAppBar(
        title: 'Kategori',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Stack(
        children: [
          ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(top: 6, bottom: 88),
            itemCount: items.length,
            onReorderItem: state.reorderCategories,
            itemBuilder: (context, index) {
              final cat = items[index];
              return Material(
                key: ValueKey(cat.id),
                color: Colors.white,
                child: InkWell(
                  onTap: () => _openCategoryDialog(existing: cat),
                  child: SizedBox(
                    height: 54,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 10, right: 12),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 22,
                                color: Color(0xFF8A8A8A),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: cat.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              cat.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ecoText(
                                size: 16,
                                weight: FontWeight.w500,
                                color: const Color(0xFF666666),
                              ),
                            ),
                          ),
                          EcoIconButton(
                            icon: Icons.delete_forever_rounded,
                            size: 23,
                            color: const Color(0xFF8A8A8A),
                            boxSize: 40,
                            tooltip: 'Hapus ${cat.name}',
                            onTap: () => _confirmDelete(cat),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: EcoFab(onTap: () => _openCategoryDialog()),
          ),
        ],
      ),
    );
  }
}
