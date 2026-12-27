import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

class _UnitEntry {
  const _UnitEntry(this.name, this.description);

  final String name;
  final String description;
}

/// Satuan screen: list of measurement units with an add button.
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
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Satuan'),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: ecoText(size: 14.5, color: EcoColors.textDark),
          cursorColor: EcoColors.greenDeep,
          decoration: InputDecoration(
            labelText: 'Nama satuan',
            labelStyle: ecoText(size: 14, color: EcoColors.text),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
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
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(
              'Tambah',
              style: ecoText(
                size: 14.5,
                weight: FontWeight.w700,
                color: EcoColors.greenDeep,
              ),
            ),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    if (_units.any((unit) => unit.name.toLowerCase() == name.toLowerCase())) {
      showEcoSnack(context, 'Satuan "$name" sudah ada');
      return;
    }
    setState(() => _units.add(_UnitEntry(name, 'Pecahan')));
    showEcoSnack(context, 'Satuan "$name" ditambahkan (demo)');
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
