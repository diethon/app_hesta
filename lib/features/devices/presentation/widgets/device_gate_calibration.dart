part of '../device_detail_screen.dart';

class _GateCalibration extends ConsumerStatefulWidget {
  const _GateCalibration({required this.device, required this.enabled});

  final Device device;
  final bool enabled;

  @override
  ConsumerState<_GateCalibration> createState() => _GateCalibrationState();
}

class _GateCalibrationState extends ConsumerState<_GateCalibration> {
  var _expanded = false;
  var _saving = false;

  Future<void> _send(String action, String key, int value) async {
    if (_saving || !widget.enabled) return;
    setState(() => _saving = true);
    await ref
        .read(devicesControllerProvider.notifier)
        .updateDevice(
          widget.device.id,
          DeviceCommand(customAction: action, customParams: {key: value}),
        );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    final device = widget.device;
    final info = _expanded
        ? ref.watch(deviceDetailInfoProvider(device.id)).valueOrNull
        : null;
    final raw = info?['currentState'];
    final state = raw is Map ? raw : const {};
    final enabled =
        widget.enabled && !_saving && info?['accessLevel'] != 'VIEW';
    final fields = [
      (
        vi ? 'Thời gian mở (giây)' : 'Opening time (seconds)',
        'SET_OPEN_DURATION',
        'openDurationMs',
        1,
        30,
        3,
        1000,
      ),
      (
        vi ? 'Thời gian đóng (giây)' : 'Closing time (seconds)',
        'SET_CLOSE_DURATION',
        'closeDurationMs',
        1,
        30,
        3,
        1000,
      ),
      (
        vi ? 'Tốc độ motor (PWM)' : 'Motor speed (PWM)',
        'SET_SPEED',
        'speed',
        80,
        255,
        220,
        1,
      ),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        title: Text(
          vi
              ? 'Hiệu chỉnh hành trình và tốc độ'
              : 'Travel and speed calibration',
        ),
        leading: const Icon(Icons.tune_rounded),
        onExpansionChanged: (value) => setState(() => _expanded = value),
        childrenPadding: const EdgeInsets.all(AppSpacing.md),
        children: [
          if (device.isDoor) ...[
            Text(vi ? 'Tốc độ quay servo (ms/độ)' : 'Servo speed (ms/degree)'),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final (label, speed) in [
                  (vi ? 'Nhanh' : 'Fast', 10),
                  (vi ? 'Chuẩn' : 'Standard', 20),
                  (vi ? 'Êm' : 'Quiet', 35),
                ])
                  OutlinedButton(
                    onPressed: enabled
                        ? () => _send('SET_SPEED', 'speed', speed)
                        : null,
                    child: Text('$label (${speed}ms)'),
                  ),
              ],
            ),
          ] else
            for (final (label, action, key, min, max, fallback, multiplier)
                in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _GateCalibrationField(
                  key: ValueKey(key),
                  label: label,
                  initial: state[key] is num
                      ? ((state[key] as num) / multiplier).round().clamp(
                          min,
                          max,
                        )
                      : fallback,
                  min: min,
                  max: max,
                  enabled: enabled,
                  onSubmit: (value) => _send(action, key, value * multiplier),
                ),
              ),
        ],
      ),
    );
  }
}

class _GateCalibrationField extends StatefulWidget {
  const _GateCalibrationField({
    required this.label,
    required this.initial,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onSubmit,
    super.key,
  });

  final String label;
  final int initial;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onSubmit;

  @override
  State<_GateCalibrationField> createState() => _GateCalibrationFieldState();
}

class _GateCalibrationFieldState extends State<_GateCalibrationField> {
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final vi = Localizations.localeOf(context).languageCode == 'vi';
    return Form(
      key: _form,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              key: ValueKey(widget.initial),
              initialValue: widget.initial.toString(),
              enabled: widget.enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: widget.label),
              validator: (text) {
                final value = int.tryParse(text ?? '');
                if (value == null || value < widget.min || value > widget.max) {
                  return vi
                      ? 'Nhập từ ${widget.min} đến ${widget.max}'
                      : 'Enter ${widget.min} to ${widget.max}';
                }
                return null;
              },
              onSaved: (text) => widget.onSubmit(int.parse(text!)),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton.tonal(
            onPressed: widget.enabled
                ? () {
                    final form = _form.currentState!;
                    if (form.validate()) form.save();
                  }
                : null,
            child: Text(vi ? 'Lưu' : 'Save'),
          ),
        ],
      ),
    );
  }
}
