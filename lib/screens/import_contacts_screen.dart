import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class _ContactEntry {
  const _ContactEntry({
    required this.id,
    required this.name,
    required this.phone,
  });

  final String id;
  final String name;
  final String phone;
}

/// Impor Kontak screen with selectable sample contacts and IMPOR button.
class ImportContactsScreen extends StatefulWidget {
  const ImportContactsScreen({super.key});

  @override
  State<ImportContactsScreen> createState() => _ImportContactsScreenState();
}

class _ImportContactsScreenState extends State<ImportContactsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  final Set<String> _selectedIds = {};

  static const List<_ContactEntry> _contacts = [
    _ContactEntry(id: 'ct1', name: 'Mahruz', phone: '+6285233919751'),
    _ContactEntry(id: 'ct2', name: '08118005858', phone: '08118005858'),
    _ContactEntry(id: 'ct3', name: 'Novil Modem', phone: '081233686511'),
    _ContactEntry(id: 'ct4', name: 'Rha_desfrenza', phone: '+6281916398828'),
    _ContactEntry(id: 'ct5', name: 'Rozy', phone: '+6283833877896'),
    _ContactEntry(id: 'ct6', name: '085334469875', phone: '085334469875'),
    _ContactEntry(id: 'ct7', name: 'Novilalamsyah@gmail.com', phone: ''),
    _ContactEntry(id: 'ct8', name: '+6285843519084', phone: '+6285843519084'),
    _ContactEntry(
      id: 'ct9',
      name: 'novilalamsyah+anime@gmail.com',
      phone: '',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _import() {
    if (_selectedIds.isEmpty) {
      showEcoSnack(context, 'Pilih minimal satu kontak untuk diimpor');
      return;
    }
    final state = EcoScope.read(context);
    final selected = _contacts.where((c) => _selectedIds.contains(c.id)).map(
          (c) => Customer(
            id: 'cust-${c.id}-${DateTime.now().microsecondsSinceEpoch}',
            name: c.name,
            phone: c.phone,
            email: c.name.contains('@') ? c.name : '',
          ),
        );
    state.addCustomers(selected);
    Navigator.of(context).pop();
    showEcoSnack(context, '${_selectedIds.length} kontak diimpor');
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _contacts.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q);
    }).toList();

    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: Column(
        children: [
          EcoAppBar(
            title: 'Impor Kontak',
            leading: EcoIconButton(
              icon: Icons.close_rounded,
              tooltip: 'Tutup',
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: EcoSearchField(
              controller: _searchController,
              hint: 'Nama / Nomor Telepon',
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ],
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: 'IMPOR',
          onTap: _import,
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Divider(height: 1, color: Color(0xFFEEEEEE)),
        ),
        itemBuilder: (context, index) {
          final c = filtered[index];
          final checked = _selectedIds.contains(c.id);
          return InkWell(
            onTap: () => _toggle(c.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ecoText(
                            size: 15.5,
                            weight: FontWeight.w700,
                            color: const Color(0xFF666666),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.phone.isEmpty ? 'Tidak Ada Nomor Telepon' : c.phone,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ecoText(
                            size: 13.5,
                            color: const Color(0xFF757575),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: checked ? EcoColors.blue : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: checked
                            ? EcoColors.blue
                            : const Color(0xFF757575),
                        width: 1.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: checked
                        ? const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
