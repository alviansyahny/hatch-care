import 'package:flutter/material.dart';
import 'package:hatch_care/core/constants/app_colors.dart';

/// Kartu kontrol manual lampu pemanas (Auto / ON / OFF) dan dinamo pembalik telur.
class IncubatorManualControlCard extends StatelessWidget {
  const IncubatorManualControlCard({
    super.key,
    required this.lampMode,
    required this.lampOn,
    required this.motorRunning,
    required this.motorPaused,
    required this.serverMotorPaused,
    required this.busy,
    required this.onLampModeChanged,
    required this.onTriggerMotor,
  });

  final String? lampMode;
  final bool? lampOn;
  final bool? motorRunning;
  final bool? motorPaused;
  final bool serverMotorPaused;
  final bool busy;
  final ValueChanged<String> onLampModeChanged;
  final VoidCallback onTriggerMotor;

  bool get _isMotorPaused => motorPaused == true || serverMotorPaused;

  @override
  Widget build(BuildContext context) {
    final activeLampMode = lampMode ?? 'auto';
    final lampStatusText = switch (lampOn) {
      true => 'Nyala',
      false => 'Mati',
      null => 'Belum melapor',
    };
    final motorStatusText = _isMotorPaused
        ? 'Dijeda'
        : switch (motorRunning) {
            true => 'Berputar',
            false => 'Standby',
            null => 'Belum melapor',
          };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.tune_rounded, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kontrol Manual',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Lampu pemanas
          Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 16,
                color: Color(0xFFB45309),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Lampu Pemanas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _StatusChip(
                    label: lampStatusText,
                    active: lampOn == true,
                    activeColor: const Color(0xFFD97706),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final entry in const [
                ('auto', 'Auto'),
                ('on', 'ON'),
                ('off', 'OFF'),
              ]) ...[
                if (entry.$1 != 'auto') const SizedBox(width: 8),
                Expanded(
                  child: _LampModeButton(
                    label: entry.$2,
                    selected: activeLampMode == entry.$1,
                    enabled: !busy,
                    onTap: () => onLampModeChanged(entry.$1),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 12),

          // Dinamo pembalik telur
          Row(
            children: [
              const Icon(
                Icons.sync_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Dinamo Pembalik',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _StatusChip(
                    label: motorStatusText,
                    active: motorRunning == true && !_isMotorPaused,
                    warning: _isMotorPaused,
                    activeColor: const Color(0xFF059669),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: busy || _isMotorPaused ? null : onTriggerMotor,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Putar Dinamo Sekarang'),
              ),
            ),
          ),
          if (_isMotorPaused) ...[
            const SizedBox(height: 6),
            const Text(
              'Dinamo sedang dijeda. Lanjutkan motor terlebih dahulu untuk memutar manual.',
              style: TextStyle(fontSize: 11, color: Color(0xFF92400E)),
            ),
          ],
        ],
      ),
    );
  }
}

class _LampModeButton extends StatelessWidget {
  const _LampModeButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: selected
          ? FilledButton(
              onPressed: enabled ? onTap : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            )
          : OutlinedButton(
              onPressed: enabled ? onTap : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.active,
    required this.activeColor,
    this.warning = false,
  });

  final String label;
  final bool active;
  final Color activeColor;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final bg = warning
        ? const Color(0xFFFEF3C7)
        : active
        ? activeColor.withValues(alpha: 0.14)
        : const Color(0xFFF1F5F9);
    final fg = warning
        ? const Color(0xFF92400E)
        : active
        ? activeColor
        : const Color(0xFF64748B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }
}
