import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

class _UnitEntry {
  const _UnitEntry(this.name, this.description);

  final String name;
  final String description;
}

/// Satuan screen: list of measurement units with an add dialog.
class UnitsScreen extends StatefulWidget {
  const UnitsScreen({super.key});

  @override
  State<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends State<UnitsScreen> {
  final List<_UnitEntry> _units = const [
    _UnitEntry('pcs', 'Nilai bulat'),
    _UnitEntry('mg', 'Pecahan'),
    _UnitEntry('g', 'Pecahan'),
    _UnitEntry('kg', 'Pecahan'),
    _UnitEntry('oz', 'Pecahan'),
    _UnitEntry('lb', 'Pecahan'),
    _UnitEntry('mL', 'Pecahan'),
    _UnitEntry('L', 'Pecahan'),
    _UnitEntry('qt', 'Pecahan'),
    _UnitEntry('gal', 'Pecahan'),
  ].toList();

  Future<void> _addUnit() async {
    final result = await showDialog<({String name, bool isFraction})>(
      context: context,
      builder: (_) => const _AddUnitDialog(),
    );
    if (result == null || !mounted) return;
    if (_units.any(
      (unit) => unit.name.toLowerCase() == result.name.toLowerCase(),
    )) {
      showEcoSnack(context, 'Satuan "${result.name}" sudah ada');
      return;
    }
    setState(
      () => _units.add(
        _UnitEntry(result.name, result.isFraction ? 'Pecahan' : 'Nilai bulat'),
      ),
    );
    showEcoSnack(context, 'Satuan "${result.name}" ditambahkan (demo)');
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      header: EcoAppBar(
        title: 'Satuan',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Stack(
        children: [
          ListView.builder(
            padding: const EdgeInsets.only(top: 10, bottom: 90),
            itemCount: _units.length,
            itemBuilder: (context, index) {
              final unit = _units[index];
              return InkWell(
                onTap: () => showEcoSnack(
                  context,
                  '${unit.name} · ${unit.description}',
                ),
                child: SizedBox(
                  height: 64,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 17, right: 17, top: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          unit.name,
                          style: ecoText(
                            size: 14.2,
                            weight: FontWeight.w700,
                            color: const Color(0xFF757575),
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          unit.description,
                          style: ecoText(
                            size: 12.5,
                            color: const Color(0xFF757575),
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: EcoFab(onTap: _addUnit),
          ),
        ],
      ),
    );
  }
}

class _AddUnitDialog extends StatefulWidget {
  const _AddUnitDialog();

  @override
  State<_AddUnitDialog> createState() => _AddUnitDialogState();
}

class _AddUnitDialogState extends State<_AddUnitDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _isFraction = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 30, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tambah Satuan',
              style: ecoText(
                size: 21,
                weight: FontWeight.w700,
                color: const Color(0xFF757575),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: EcoColors.header, width: 1.8),
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                style: ecoText(size: 15.5, color: const Color(0xFF555555)),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _isFraction = !_isFraction),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color:
                            _isFraction ? EcoColors.blue : Colors.transparent,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _isFraction
                              ? EcoColors.blue
                              : const Color(0xFF6B6B6B),
                          width: 1.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: _isFraction
                          ? const Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Pecahan',
                      style: ecoText(
                        size: 15,
                        weight: FontWeight.w700,
                        color: const Color(0xFF5A647B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'BATAL',
                    style: ecoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: const Color(0xFF7FD075),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  onPressed: () {
                    final trimmed = _controller.text.trim();
                    if (trimmed.isEmpty) return;
                    Navigator.of(context).pop(
                      (name: trimmed, isFraction: _isFraction),
                    );
                  },
                  child: Text(
                    'TAMBAH',
                    style: ecoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: const Color(0xFF7FD075),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
