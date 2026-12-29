import 'package:flutter/material.dart';

import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'add_customer_screen.dart';
import 'import_contacts_screen.dart';

/// Pelanggan screen: search bar, import contacts button, list/empty state, and add FAB.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddCustomer([Customer? customer]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddCustomerScreen(customer: customer),
      ),
    );
  }

  void _openImportContacts() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ImportContactsScreen()),
    );
  }

  Future<void> _confirmDelete(Customer customer) async {
    final ok = await showEcoConfirmDialog(
      context,
      title: 'Hapus Pelanggan',
      message: 'Hapus "${customer.name}" dari daftar pelanggan?',
      confirmLabel: 'Hapus',
      confirmColor: const Color(0xFFD9534F),
    );
    if (ok != true || !mounted) return;
    EcoScope.read(context).removeCustomer(customer.id);
    showEcoSnack(context, 'Pelanggan "${customer.name}" dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final q = _query.trim().toLowerCase();
    final customers = state.customers.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q) ||
          c.email.toLowerCase().contains(q);
    }).toList();

    return EcoScaffold(
      bodyColor: Colors.white,
      header: Column(
        children: [
          EcoAppBar(
            title: 'Pelanggan',
            leading: EcoIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Kembali',
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              EcoIconButton(
                icon: Icons.menu_book_rounded,
                tooltip: 'Impor kontak',
                onTap: _openImportContacts,
              ),
            ],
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
      body: Stack(
        children: [
          if (customers.isEmpty)
            Center(
              child: Text(
                q.isEmpty
                    ? 'Belum ada pelanggan'
                    : 'Pelanggan tidak ditemukan',
                style: ecoText(size: 16, color: EcoColors.text),
              ),
            )
          else
            ListView.separated(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: customers.length,
              separatorBuilder: (_, _) => const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Divider(height: 1, color: Color(0xFFEAEAEA)),
              ),
              itemBuilder: (context, index) {
                final c = customers[index];
                final subtitle = c.phone.isNotEmpty
                    ? c.phone
                    : (c.email.isNotEmpty
                        ? c.email
                        : 'Tidak Ada Nomor Telepon');
                return Material(
                  color: Colors.white,
                  child: InkWell(
                    onTap: () => _openAddCustomer(c),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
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
                                    color: const Color(0xFF555555),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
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
                          EcoIconButton(
                            icon: Icons.delete_forever_rounded,
                            size: 22,
                            color: const Color(0xFF8A8A8A),
                            boxSize: 40,
                            tooltip: 'Hapus ${c.name}',
                            onTap: () => _confirmDelete(c),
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
            child: EcoFab(onTap: () => _openAddCustomer()),
          ),
        ],
      ),
    );
  }
}
