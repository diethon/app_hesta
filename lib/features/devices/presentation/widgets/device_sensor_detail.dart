part of '../device_detail_screen.dart';

final _sensorHistoryProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, id) =>
          ref.read(devicesControllerProvider.notifier).getAuditHistory(id),
    );

class _SensorDetail extends ConsumerStatefulWidget {
  const _SensorDetail({required this.device, required this.accent});

  final Device device;
  final Color accent;

  @override
  ConsumerState<_SensorDetail> createState() => _SensorDetailState();
}

class _SensorDetailState extends ConsumerState<_SensorDetail> {
  int _days = 1;

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final vi = locale.languageCode == 'vi';
    final formatter = NumberFormat('0.#', locale.toLanguageTag());
    final historyProvider = _sensorHistoryProvider(device.id);
    final history = ref.watch(historyProvider);
    final info = ref.watch(deviceDetailInfoProvider(device.id)).valueOrNull;
    final state = info?['currentState'];
    final live = {
      if (state is Map) ...state,
      if (device.temperature != null) 'temperature': device.temperature,
      if (device.humidity != null) 'humidity': device.humidity,
    };
    final measurements = [
      (vi ? 'Nhiệt độ' : 'Temperature', '°C', ['temperature', 'temp']),
      (vi ? 'Độ ẩm' : 'Humidity', '%', ['humidity', 'hum', 'humid']),
      (vi ? 'Độ sáng' : 'Illuminance', 'lx', ['lux', 'illuminance']),
      (vi ? 'Khí gas' : 'Gas', 'ppm', ['gas_ppm', 'gas', 'mq2']),
      (vi ? 'Giá trị cảm biến' : 'Sensor reading', '', ['value']),
      ('CO₂', 'ppm', ['co2']),
      ('PM2.5', 'µg/m³', ['pm25', 'pm2_5']),
    ];
    final readings = [
      for (final (label, unit, keys) in measurements)
        (
          label: label,
          unit: unit,
          current: _reading(live, keys),
          values: [
            for (final event
                in history.valueOrNull ?? const <Map<String, dynamic>>[])
              if (DateTime.tryParse('${event['changedAt']}') case final date?)
                if (_reading(event['newState'], keys) case final value?)
                  (date: date, value: value),
          ]..sort((a, b) => a.date.compareTo(b.date)),
        ),
    ];
    final primary = readings.firstWhere(
      (entry) => entry.current != null,
      orElse: () => readings.firstWhere(
        (entry) => entry.values.isNotEmpty,
        orElse: () => readings.first,
      ),
    );
    final last = primary.values.lastOrNull?.date;
    final cutoff = last?.subtract(Duration(days: _days));
    final points = [
      if (cutoff != null)
        for (final entry in primary.values)
          if (!entry.date.isBefore(cutoff)) entry.value,
      if (primary.current case final value?) value,
    ];
    final sorted = [...points]..sort();
    String formatted(double value, String unit) =>
        '${formatter.format(value)} $unit'.trimRight();
    return GlassContainer(
      radius: AppRadius.card,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(primary.label, style: theme.textTheme.titleMedium),
          if (primary.current case final value?)
            Text(
              formatted(value, primary.unit),
              style: theme.textTheme.headlineSmall,
            ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 1, label: Text(vi ? '24 giờ' : '24 h')),
              ButtonSegment(value: 7, label: Text(vi ? '7 ngày' : '7 days')),
              ButtonSegment(value: 30, label: Text(vi ? '30 ngày' : '30 days')),
            ],
            selected: {_days},
            onSelectionChanged: (values) =>
                setState(() => _days = values.single),
          ),
          const SizedBox(height: AppSpacing.md),
          if (history.isLoading)
            const LinearProgressIndicator()
          else if (history.hasError)
            TextButton(
              onPressed: () => ref.invalidate(historyProvider),
              child: Text(context.l10n.retry),
            )
          else if (points.length < 2)
            Text(
              vi
                  ? 'Chưa đủ dữ liệu để vẽ biểu đồ'
                  : 'Not enough data for a chart',
            )
          else
            SizedBox(
              width: double.infinity,
              height: 110,
              child: CustomPaint(
                painter: _SensorTrendPainter(
                  points: points,
                  min: sorted.first,
                  max: sorted.last,
                  line: widget.accent,
                  grid: theme.colorScheme.outlineVariant,
                ),
              ),
            ),
          if (points.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                for (final (label, value) in [
                  (vi ? 'Thấp nhất' : 'Minimum', sorted.first),
                  (
                    vi ? 'Trung bình' : 'Average',
                    points.reduce((a, b) => a + b) / points.length,
                  ),
                  (vi ? 'Cao nhất' : 'Maximum', sorted.last),
                ])
                  Text(
                    '$label · ${formatted(value, primary.unit)}',
                    style: theme.textTheme.labelMedium,
                  ),
              ],
            ),
          ],
          if (readings.any(
            (entry) => entry != primary && entry.current != null,
          )) ...[
            const SizedBox(height: AppSpacing.sm),
            const Divider(),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                for (final entry in readings)
                  if (entry != primary)
                    if (entry.current case final current?)
                      Text(
                        '${entry.label} · ${formatted(current, entry.unit)}',
                      ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  double? _reading(Object? state, List<String> keys) {
    if (state is! Map) return null;
    for (final entry in state.entries) {
      if (!keys.contains(entry.key.toString().toLowerCase())) continue;
      final reading = double.tryParse(entry.value.toString());
      if (reading != null && reading.isFinite) return reading;
    }
    return null;
  }
}

class _SensorTrendPainter extends CustomPainter {
  const _SensorTrendPainter({
    required this.points,
    required this.min,
    required this.max,
    required this.line,
    required this.grid,
  });

  final List<double> points;
  final double min;
  final double max;
  final Color line;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = grid;
    for (final fraction in [0.15, 0.5, 0.85]) {
      final y = size.height * fraction;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final trend = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      final t = max == min ? 0.5 : (points[i] - min) / (max - min);
      final y = size.height * (0.85 - 0.7 * t);
      if (i == 0) {
        trend.moveTo(x, y);
      } else {
        trend.lineTo(x, y);
      }
    }
    final area = Path.from(trend)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = line.withValues(alpha: 0.10));
    canvas.drawPath(
      trend,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_SensorTrendPainter oldDelegate) =>
      points != oldDelegate.points ||
      line != oldDelegate.line ||
      grid != oldDelegate.grid;
}
