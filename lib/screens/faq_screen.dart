import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';

/// Pertanyaan Umum (FAQ) screen matching the ECO POS reference.
class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bodyStyle = ecoText(
      size: 15,
      color: const Color(0xFF707070),
      height: 1.4,
    );

    final items = <(String, Widget)>[
      (
        'Apakah Eco POS akan selalu gratis?',
        Text(
          'Saat ini, kami tidak berencana untuk mengubah Eco POS menjadi sistem berbayar. Jika suatu saat sistem ini berubah, fitur yang telah ada saat akan tetap gratis.',
          style: bodyStyle,
        ),
      ),
      (
        'Bagaimana caranya menghilangkan iklan?',
        Text(
          'Untuk sementara, tidak ada opsi untuk menonaktifkan iklan karena ini adalah sumber pendapatan utama untuk aplikasi ini.',
          style: bodyStyle,
        ),
      ),
      (
        'Bagaimana caranya menghubungkan Eco POS pada beberapa perangkat?',
        Text(
          'Karena fokus utama aplikasi ini adalah tanpa akses internet (offline), Eco POS tidak dapat melakukan sinkronisasi dengan perangkat lainnya.',
          style: bodyStyle,
        ),
      ),
      (
        'Bagaimana caranya mengaktifkan sen pada harga produk?',
        Text.rich(
          TextSpan(
            style: bodyStyle,
            children: const [
              TextSpan(text: 'Kamu dapat mengaktifkannya di '),
              TextSpan(
                text: 'Pengaturan > Pakai angka desimal.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
      (
        'Bagaimana caranya mengaktifkan desimal pada kuantiti produk?',
        Text.rich(
          TextSpan(
            style: bodyStyle,
            children: const [
              TextSpan(text: 'Semua unit dengan '),
              TextSpan(
                text: 'Pecahan',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
              TextSpan(
                text: ' yang aktif dapat menggunakan desimal. Anda dapat menggantinya di menu ',
              ),
              TextSpan(
                text: 'Unit.',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    ];

    return EcoScaffold(
      bodyColor: Colors.white,
      header: EcoAppBar(
        title: 'Pertanyaan Umum',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: items.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: Color(0xFFE6E6E6)),
        itemBuilder: (context, index) {
          final (question, answer) = items[index];
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question,
                  style: ecoText(
                    size: 21,
                    weight: FontWeight.w700,
                    color: const Color(0xFF757575),
                    height: 1.24,
                  ),
                ),
                const SizedBox(height: 8),
                answer,
              ],
            ),
          );
        },
      ),
    );
  }
}
