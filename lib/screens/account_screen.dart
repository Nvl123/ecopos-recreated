import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/cloud/cloud_auth_controller.dart';
import '../data/cloud/cloud_models.dart';
import '../data/sync/sync_controller.dart';
import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/sync_status_badge.dart';

enum _AuthMode { login, register, pair }

/// Akun & Perangkat screen: store account auth, pairing new cashier devices,
/// and revoking lost devices.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final TextEditingController _storeNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _deviceNameController = TextEditingController(
    text: 'Perangkat Kasir',
  );
  final TextEditingController _pairingCodeController = TextEditingController();

  _AuthMode _mode = _AuthMode.login;
  String? _localError;
  bool _restoreRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restoreRequested) {
      _restoreRequested = true;
      final auth = EcoScope.read(context).auth;
      unawaited(auth.restoreSession());
    }
  }

  @override
  void dispose() {
    _storeNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _deviceNameController.dispose();
    _pairingCodeController.dispose();
    super.dispose();
  }

  void _selectMode(CloudAuthController auth, _AuthMode mode) {
    if (_mode == mode) return;
    auth.clearError();
    setState(() {
      _mode = mode;
      _localError = null;
    });
  }

  String _deviceName() {
    final value = _deviceNameController.text.trim();
    return value.isEmpty ? 'Perangkat Kasir' : value;
  }

  Future<void> _submit(CloudAuthController auth) async {
    if (auth.isBusy) return;
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final storeName = _storeNameController.text.trim();
    final code = _pairingCodeController.text.trim().toUpperCase();
    final deviceName = _deviceName();

    String? localError;
    switch (_mode) {
      case _AuthMode.register:
        if (storeName.length < 2) {
          localError = 'Nama toko minimal 2 karakter.';
        } else if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
          localError = 'Format email tidak valid.';
        } else if (password.length < 8) {
          localError = 'Kata sandi minimal 8 karakter.';
        }
      case _AuthMode.login:
        if (email.isEmpty || password.isEmpty) {
          localError = 'Email dan kata sandi wajib diisi.';
        }
      case _AuthMode.pair:
        if (code.length < 4) {
          localError = 'Masukkan kode pairing dari perangkat toko.';
        }
    }

    setState(() => _localError = localError);
    if (localError != null) return;
    auth.clearError();

    bool ok;
    String successMessage;
    switch (_mode) {
      case _AuthMode.register:
        ok = await auth.register(
          storeName: storeName,
          email: email,
          password: password,
          deviceName: deviceName,
        );
        successMessage = 'Akun toko berhasil dibuat';
      case _AuthMode.login:
        ok = await auth.login(
          email: email,
          password: password,
          deviceName: deviceName,
        );
        successMessage = 'Berhasil masuk ke akun toko';
      case _AuthMode.pair:
        ok = await auth.pairDevice(code: code, deviceName: deviceName);
        successMessage = 'Perangkat berhasil dihubungkan';
    }

    if (!mounted) return;
    if (ok) {
      _passwordController.clear();
      _pairingCodeController.clear();
      setState(() => _localError = null);
      showEcoSnack(context, successMessage);
    }
  }

  Future<void> _createPairingCode(CloudAuthController auth) async {
    final ok = await auth.createPairingCode();
    if (!mounted) return;
    if (!ok && auth.errorMessage != null) {
      showEcoSnack(context, auth.errorMessage!);
    }
  }

  Future<void> _refreshDevices(CloudAuthController auth) async {
    final ok = await auth.refreshDevices();
    if (!mounted) return;
    if (ok) {
      showEcoSnack(context, 'Daftar perangkat diperbarui');
    } else if (auth.errorMessage != null) {
      showEcoSnack(context, auth.errorMessage!);
    }
  }

  Future<void> _revokeDevice(
    CloudAuthController auth,
    CloudDevice device,
  ) async {
    final isCurrent = device.isCurrent ||
        auth.currentDevice?.id == device.id;
    final confirmed = await showEcoConfirmDialog(
      context,
      title: 'Cabut Perangkat',
      message: isCurrent
          ? 'Perangkat ini akan dikeluarkan dari akun toko dan tidak bisa sinkron lagi. Lanjutkan?'
          : 'Perangkat "${device.name}" tidak akan bisa mengakses data toko lagi. Lanjutkan?',
      confirmLabel: 'Cabut',
      confirmColor: const Color(0xFFD9534F),
    );
    if (confirmed != true || !mounted) return;

    final ok = await auth.revokeDevice(device.id);
    if (!mounted) return;
    if (ok) {
      showEcoSnack(
        context,
        isCurrent
            ? 'Perangkat ini telah dicabut'
            : 'Perangkat "${device.name}" dicabut',
      );
    } else if (auth.errorMessage != null) {
      showEcoSnack(context, auth.errorMessage!);
    }
  }

  Future<void> _logout(CloudAuthController auth) async {
    final confirmed = await showEcoConfirmDialog(
      context,
      title: 'Keluar Akun',
      message:
          'Token sesi akan dihapus dari perangkat ini dan perangkat dicabut dari akun toko. Data lokal tetap tersimpan.',
      confirmLabel: 'Keluar',
      confirmColor: const Color(0xFFD9534F),
    );
    if (confirmed != true || !mounted) return;
    await auth.logout();
    if (!mounted) return;
    _passwordController.clear();
    showEcoSnack(context, 'Berhasil keluar dari akun toko');
  }

  Future<void> _syncNow(SyncController sync) async {
    final result = await sync.syncNow(manual: true);
    if (!mounted) return;
    if (result.success) {
      showEcoSnack(
        context,
        'Sinkronisasi selesai (${result.pushedCount} kirim, ${result.pulledCount} tarik)',
      );
    } else if (result.errorMessage != null) {
      showEcoSnack(context, result.errorMessage!);
    }
  }

  Future<void> _copyPairingCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    showEcoSnack(context, 'Kode pairing disalin');
  }

  @override
  Widget build(BuildContext context) {
    final state = EcoScope.of(context);
    final auth = state.auth;
    final sync = state.sync;

    return EcoScaffold(
      header: EcoAppBar(
        title: 'Akun & Perangkat',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: AnimatedBuilder(
        animation: auth,
        builder: (context, _) {
          if (!auth.isInitialized && auth.isBusy) {
            return const Center(child: CircularProgressIndicator());
          }
          if (auth.isSignedIn) {
            return _buildSignedIn(context, auth, sync);
          }
          return _buildSignedOut(context, auth);
        },
      ),
    );
  }

  Widget _buildSignedOut(BuildContext context, CloudAuthController auth) {
    final error = _localError ?? auth.errorMessage;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: EcoColors.greenPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  size: 27,
                  color: EcoColors.greenDeep,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sinkronisasi Multi-Perangkat',
                        style: ecoText(
                          size: 15.5,
                          weight: FontWeight.w700,
                          color: EcoColors.greenDeep,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Masuk ke akun toko untuk menghubungkan perangkat kasir lain ke data toko yang sama. Token sesi disimpan aman di perangkat ini.',
                        style: ecoText(
                          size: 12.8,
                          color: EcoColors.greenHeading,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _ModeSelector(
            mode: _mode,
            onChanged: (mode) => _selectMode(auth, mode),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE5E5E5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode == _AuthMode.register) ...[
                  _CloudField(
                    fieldKey: const ValueKey('auth-store-name'),
                    label: 'Nama Toko',
                    controller: _storeNameController,
                    hint: 'Contoh: Toko Berkah Jaya',
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_mode != _AuthMode.pair) ...[
                  _CloudField(
                    fieldKey: const ValueKey('auth-email'),
                    label: 'Email Akun Toko',
                    controller: _emailController,
                    hint: 'nama@toko.com',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  _CloudField(
                    fieldKey: const ValueKey('auth-password'),
                    label: 'Kata Sandi',
                    controller: _passwordController,
                    hint: _mode == _AuthMode.register
                        ? 'Minimal 8 karakter'
                        : 'Masukkan kata sandi',
                    obscureText: true,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_mode == _AuthMode.pair) ...[
                  _CloudField(
                    fieldKey: const ValueKey('auth-pairing-code'),
                    label: 'Kode Pairing',
                    controller: _pairingCodeController,
                    hint: 'Contoh: ABC234',
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                ],
                _CloudField(
                  fieldKey: const ValueKey('auth-device-name'),
                  label: 'Nama Perangkat Ini',
                  controller: _deviceNameController,
                  hint: 'Perangkat Kasir',
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(auth),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  _ErrorBanner(message: error),
                ],
                const SizedBox(height: 16),
                EcoPillButton(
                  key: const ValueKey('auth-submit'),
                  label: auth.isBusy ? 'MEMPROSES...' : _submitLabel,
                  onTap: auth.isBusy ? null : () => _submit(auth),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Server: ${auth.baseUrl}',
            textAlign: TextAlign.center,
            style: ecoText(size: 11.5, color: EcoColors.textFaint),
          ),
        ],
      ),
    );
  }

  String get _submitLabel {
    switch (_mode) {
      case _AuthMode.register:
        return 'BUAT AKUN';
      case _AuthMode.login:
        return 'MASUK KE AKUN';
      case _AuthMode.pair:
        return 'HUBUNGKAN PERANGKAT';
    }
  }

  Widget _buildSignedIn(
    BuildContext context,
    CloudAuthController auth,
    SyncController sync,
  ) {
    final session = auth.session!;
    final store = session.store;
    final currentDevice = auth.currentDevice ?? session.device;
    final pairingCode = auth.pairingCode;
    final error = auth.errorMessage;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: EcoColors.greenPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: EcoColors.greenDeep,
                    size: 27,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.name,
                        style: ecoText(
                          size: 17,
                          weight: FontWeight.w700,
                          color: EcoColors.greenDeep,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        store.email,
                        style: ecoText(
                          size: 12.8,
                          color: EcoColors.greenHeading,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'TERSAMBUNG',
                    style: ecoText(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: EcoColors.greenDeep,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _SectionLabel('PERANGKAT INI'),
          const SizedBox(height: 8),
          _SurfaceCard(
            child: Row(
              children: [
                const Icon(
                  Icons.smartphone_rounded,
                  color: EcoColors.blueGray,
                  size: 27,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentDevice.name,
                        style: ecoText(
                          size: 14.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFF555555),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${currentDevice.platform} • ID ${_shortId(currentDevice.id)}',
                        style: ecoText(
                          size: 12,
                          color: EcoColors.textSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            _ErrorBanner(message: error),
          ],
          const SizedBox(height: 18),
          _SectionLabel('SINKRONISASI'),
          const SizedBox(height: 8),
          AnimatedBuilder(
            animation: sync,
            builder: (context, _) {
              final lastAt = sync.lastSyncedAt;
              return _SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SyncStatusBadge(
                          key: const ValueKey('account-sync-badge'),
                          sync: sync,
                        ),
                        const Spacer(),
                        Text(
                          '${sync.pendingCount} tertunda',
                          key: const ValueKey('sync-pending-count'),
                          style: ecoText(
                            size: 12,
                            color: EcoColors.textSoft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      lastAt != null
                          ? 'Terakhir sinkron: ${formatJamMenit(lastAt)}'
                          : 'Terakhir sinkron: Belum pernah',
                      style: ecoText(size: 12.5, color: EcoColors.text),
                    ),
                    if (sync.lastError != null) ...[
                      const SizedBox(height: 10),
                      _ErrorBanner(message: sync.lastError!),
                    ],
                    const SizedBox(height: 12),
                    EcoPillButton(
                      key: const ValueKey('sync-now-button'),
                      label: sync.isSyncing
                          ? 'MENYINKRONKAN...'
                          : 'SINKRONKAN SEKARANG',
                      height: 42,
                      fontSize: 14,
                      onTap: sync.isSyncing ? null : () => _syncNow(sync),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          _SectionLabel('TAMBAH PERANGKAT KASIR'),
          const SizedBox(height: 8),
          _SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Buat kode pairing di perangkat ini, lalu buka menu Akun & Perangkat → Kode Pairing di perangkat kasir baru dan masukkan kodenya.',
                  style: ecoText(
                    size: 12.8,
                    color: EcoColors.text,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                EcoPillButton(
                  key: const ValueKey('pairing-create-button'),
                  label: auth.isBusy
                      ? 'MEMPROSES...'
                      : 'BUAT KODE PAIRING',
                  height: 42,
                  fontSize: 14.5,
                  onTap: auth.isBusy ? null : () => _createPairingCode(auth),
                ),
                if (pairingCode != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: EcoColors.blueLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              pairingCode.code,
                              key: const ValueKey('pairing-code-value'),
                              style: ecoText(
                                size: 27,
                                weight: FontWeight.w700,
                                color: EcoColors.blueDark,
                                letterSpacing: 5,
                              ),
                            ),
                            const SizedBox(width: 6),
                            EcoIconButton(
                              key: const ValueKey('pairing-copy-button'),
                              icon: Icons.copy_rounded,
                              tooltip: 'Salin kode pairing',
                              color: EcoColors.blueDark,
                              onTap: () => _copyPairingCode(pairingCode.code),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pairingCode.isExpired
                              ? 'Kode sudah kedaluwarsa'
                              : 'Berlaku sampai ${formatJamMenit(pairingCode.expiresAtDate)} (${pairingCode.expiresInMinutes} menit)',
                          style: ecoText(
                            size: 12,
                            color: EcoColors.blueGraySoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _SectionLabel(
                  'PERANGKAT TERDAFTAR (${auth.devices.length})',
                ),
              ),
              EcoIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Muat ulang perangkat',
                color: EcoColors.blueGray,
                onTap: auth.isBusy ? null : () => _refreshDevices(auth),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (auth.devices.isEmpty)
            _SurfaceCard(
              child: Text(
                auth.isBusy
                    ? 'Memuat daftar perangkat...'
                    : 'Daftar perangkat belum tersedia. Muat ulang saat koneksi internet tersedia.',
                style: ecoText(
                  size: 12.8,
                  color: EcoColors.textSoft,
                  height: 1.35,
                ),
              ),
            )
          else
            ...auth.devices.map(
              (device) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _DeviceTile(
                  device: device,
                  onRevoke: () => _revokeDevice(auth, device),
                ),
              ),
            ),
          const SizedBox(height: 14),
          EcoPillButton(
            key: const ValueKey('auth-logout'),
            label: 'KELUAR AKUN',
            height: 42,
            fontSize: 14.5,
            backgroundColor: const Color(0xFFFCE8E8),
            foregroundColor: const Color(0xFFD9534F),
            onTap: auth.isBusy ? null : () => _logout(auth),
          ),
        ],
      ),
    );
  }

  static String _shortId(String id) {
    if (id.length <= 8) return id;
    return id.substring(0, 8);
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onChanged});

  final _AuthMode mode;
  final ValueChanged<_AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFEDEDED),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          _ModeTab(
            key: const ValueKey('auth-mode-login'),
            label: 'Masuk',
            selected: mode == _AuthMode.login,
            onTap: () => onChanged(_AuthMode.login),
          ),
          _ModeTab(
            key: const ValueKey('auth-mode-register'),
            label: 'Daftar',
            selected: mode == _AuthMode.register,
            onTap: () => onChanged(_AuthMode.register),
          ),
          _ModeTab(
            key: const ValueKey('auth-mode-pair'),
            label: 'Kode Pairing',
            selected: mode == _AuthMode.pair,
            onTap: () => onChanged(_AuthMode.pair),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 38,
            child: Center(
              child: Text(
                label,
                style: ecoText(
                  size: 13,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? EcoColors.greenDeep
                      : const Color(0xFF777777),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloudField extends StatelessWidget {
  const _CloudField({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.onSubmitted,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: ecoText(
            size: 12.5,
            weight: FontWeight.w700,
            color: const Color(0xFF666666),
          ),
        ),
        const SizedBox(height: 6),
        EcoOutlinedField(
          height: 46,
          child: TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            textCapitalization: textCapitalization,
            obscureText: obscureText,
            autocorrect: false,
            enableSuggestions: !obscureText,
            onSubmitted: onSubmitted,
            style: ecoText(size: 14.5, color: const Color(0xFF444444)),
            cursorColor: EcoColors.greenDeep,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: hint,
              hintStyle: ecoText(size: 13.8, color: EcoColors.textFaint),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('auth-error'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFECEC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF2C4C4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 19,
            color: Color(0xFFD9534F),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: ecoText(
                size: 12.8,
                color: const Color(0xFF9B3A36),
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: ecoText(
        size: 12.5,
        weight: FontWeight.w700,
        color: EcoColors.greenHeading,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE5E5E5)),
      ),
      child: child,
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.onRevoke});

  final CloudDevice device;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final active = device.isActive;
    final platformIcon = switch (device.platform) {
      'windows' || 'macos' || 'linux' => Icons.computer_rounded,
      'web' => Icons.language_rounded,
      _ => Icons.smartphone_rounded,
    };

    return _SurfaceCard(
      child: Row(
        children: [
          Icon(platformIcon, size: 25, color: EcoColors.blueGray),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ecoText(
                          size: 14,
                          weight: FontWeight.w700,
                          color: active
                              ? const Color(0xFF555555)
                              : EcoColors.textFaint,
                        ),
                      ),
                    ),
                    if (device.isCurrent) ...[
                      const SizedBox(width: 6),
                      _StatusChip(
                        label: 'INI',
                        color: EcoColors.greenDeep,
                        background: EcoColors.greenPale,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${device.platform} • ID ${device.id.length > 8 ? device.id.substring(0, 8) : device.id}',
                  style: ecoText(size: 11.5, color: EcoColors.textSoft),
                ),
                const SizedBox(height: 3),
                _StatusChip(
                  label: active ? 'AKTIF' : 'DICABUT',
                  color: active
                      ? EcoColors.greenDeep
                      : const Color(0xFFD9534F),
                  background: active
                      ? EcoColors.greenPale
                      : const Color(0xFFFCE8E8),
                ),
              ],
            ),
          ),
          if (active)
            TextButton(
              key: ValueKey('revoke-${device.id}'),
              onPressed: onRevoke,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFD9534F),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 36),
              ),
              child: Text(
                'CABUT',
                style: ecoText(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: const Color(0xFFD9534F),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: ecoText(size: 9.5, weight: FontWeight.w700, color: color),
      ),
    );
  }
}
