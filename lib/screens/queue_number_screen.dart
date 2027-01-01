import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

/// Nomor Antrian settings screen with disabled/enabled state styling.
class QueueNumberScreen extends StatefulWidget {
  const QueueNumberScreen({super.key});

  @override
  State<QueueNumberScreen> createState() => _QueueNumberScreenState();
}

class _QueueNumberScreenState extends State<QueueNumberScreen> {
  bool _initialized = false;
  late bool _enabled;
  late final TextEditingController _nextController;
  late final TextEditingController _startController;
  late String _schedule;
  late String _resetTime;

  static const List<String> _schedules = [
    'Harian',
    'Mingguan',
    'Bulanan',
    'Jangan atur ulang',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final state = EcoScope.read(context);
      _enabled = state.queueEnabled;
      _nextController = TextEditingController(
        text: state.nextQueueNumber.toString(),
      );
      _startController = TextEditingController(
        text: state.queueStartNumber.toString(),
      );
      _schedule = state.queueResetSchedule;
      _resetTime = state.queueResetTime;
    }
  }

  @override
  void dispose() {
    _nextController.dispose();
    _startController.dispose();
    super.dispose();
  }

  Future<void> _pickSchedule() async {
    if (!_enabled) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EcoSheetShell(
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Jadwal Atur Ulang',
              style: ecoText(
                size: 17,
                weight: FontWeight.w700,
                color: const Color(0xFF4D4D4D),
              ),
            ),
            const SizedBox(height: 6),
            for (final option in _schedules)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  option == _schedule
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: option == _schedule
                      ? EcoColors.greenDeep
                      : EcoColors.textSoft,
                ),
                title: Text(
                  option,
                  style: ecoText(
                    size: 15,
                    weight:
                        option == _schedule ? FontWeight.w700 : FontWeight.w400,
                    color: EcoColors.textDark,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(option),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _schedule = picked);
    }
  }

  Future<void> _pickTime() async {
    if (!_enabled) return;
    final parts = _resetTime.split('.');
    final initialHour = parts.length == 2 ? (int.tryParse(parts[0]) ?? 5) : 5;
    final initialMinute =
        parts.length == 2 ? (int.tryParse(parts[1]) ?? 0) : 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: EcoColors.greenDeep,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _resetTime = '${twoDigits(picked.hour)}.${twoDigits(picked.minute)}';
      });
    }
  }

  void _save() {
    final state = EcoScope.read(context);
    final parsedNext = int.tryParse(_nextController.text.trim()) ?? 1;
    final parsedStart = int.tryParse(_startController.text.trim()) ?? 1;
    state.setSetting(() {
      state.queueEnabled = _enabled;
      state.nextQueueNumber = parsedNext <= 0 ? 1 : parsedNext;
      state.queueResetSchedule = _schedule;
      state.queueStartNumber = parsedStart <= 0 ? 1 : parsedStart;
      state.queueResetTime = _resetTime;
      state.markQueueConfigured();
    });
    Navigator.of(context).pop();
    showEcoSnack(context, 'Pengaturan nomor antrian disimpan');
  }

  @override
  Widget build(BuildContext context) {
    return EcoScaffold(
      bodyColor: Colors.white,
      bottomColor: Colors.white,
      header: EcoAppBar(
        title: 'Nomor Antrian',
        leading: EcoIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Kembali',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      bottom: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: EcoPillButton(
          label: 'SIMPAN',
          onTap: _save,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: EcoColors.greenPale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.live_help_rounded,
                    size: 38,
                    color: Color(0xFF2E5E2A),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Nomor Antrian akan tercetak pada struk jika diaktifkan.',
                      style: ecoText(
                        size: 14,
                        color: const Color(0xFF2E5E2A),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            EcoLabeledSwitchRow(
              label: 'Aktifkan nomor antrian',
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            const SizedBox(height: 12),
            const _QueueLabel('Nomor Antrian Selanjutnya'),
            const SizedBox(height: 8),
            _QueuePillBox(
              enabled: _enabled,
              child: TextField(
                controller: _nextController,
                enabled: _enabled,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: ecoText(
                  size: 16,
                  color: _enabled
                      ? const Color(0xFF555555)
                      : const Color(0xFF707070),
                ),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _QueueLabel('Jadwal Atur Ulang'),
            const SizedBox(height: 8),
            _QueuePillBox(
              enabled: _enabled,
              onTap: _enabled ? _pickSchedule : null,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _schedule,
                      style: ecoText(
                        size: 16,
                        color: _enabled
                            ? const Color(0xFF555555)
                            : const Color(0xFF707070),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 25,
                    color: _enabled
                        ? const Color(0xFF666666)
                        : const Color(0xFF707070),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const _QueueLabel('Nomor Awal'),
            const SizedBox(height: 8),
            _QueuePillBox(
              enabled: _enabled,
              child: TextField(
                controller: _startController,
                enabled: _enabled,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: ecoText(
                  size: 16,
                  color: _enabled
                      ? const Color(0xFF555555)
                      : const Color(0xFF707070),
                ),
                cursorColor: EcoColors.greenDeep,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _QueueLabel('Waktu'),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Material(
                color: _enabled ? EcoColors.header : const Color(0xFFE0E0E0),
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _enabled ? _pickTime : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 19,
                          color: _enabled
                              ? EcoColors.greenDeep
                              : const Color(0xFF8A8A8A),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _resetTime,
                          style: ecoText(
                            size: 15,
                            weight: FontWeight.w700,
                            color: _enabled
                                ? EcoColors.greenDeep
                                : const Color(0xFF8A8A8A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueLabel extends StatelessWidget {
  const _QueueLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: ecoText(
        size: 15,
        weight: FontWeight.w700,
        color: const Color(0xFF555555),
      ),
    );
  }
}

class _QueuePillBox extends StatelessWidget {
  const _QueuePillBox({
    required this.enabled,
    required this.child,
    this.onTap,
  });

  final bool enabled;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (enabled) {
      return EcoOutlinedField(onTap: onTap, child: child);
    }
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFC2C2C2),
        borderRadius: BorderRadius.circular(25),
      ),
      child: child,
    );
  }
}
