import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:strack_rec/l10n/app_localizations.dart';
import 'package:strack_rec/notifiers/track_settings_notifier.dart';
import 'package:strack_rec/theme/app_colors.dart';
import 'package:strack_rec/widgets/colors/track_color_picker_dialog.dart';
import 'package:strack_rec/widgets/custom_settings_card.dart';

class TrackSettingsTab extends ConsumerWidget {
  const TrackSettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(trackSettingsProvider);
    final t = AppLocalizations.of(context)!;

    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height;

    final colorCard = Container(
      padding: EdgeInsets.all(isLandscape ? 14 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: isLandscape
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: settings.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black12),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t.trackColor,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (!isLandscape) const SizedBox(height: 20),
          CustomPaint(
            size: const Size(double.infinity, 20),
            painter: TrackPathPainter(color: settings.color, strokeWidth: 6),
          ),
          if (!isLandscape) const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.palette_outlined, size: 18),
              label: Text(
                t.changeTrackColor,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () async {
                final color = await showTrackColorPickerDialog(
                  context: context,
                  initialColor: settings.color,
                );

                if (color != null) {
                  ref.read(trackSettingsProvider.notifier).setColor(color);
                }
              },
            ),
          ),
        ],
      ),
    );

    final widthCard = SettingsCard(
      title: t.trackWidth,
      valueText: "${settings.width.toStringAsFixed(1)} px",
      value: settings.width,
      min: 1,
      max: 10,
      divisions: 18,
      onChanged: (v) => ref.read(trackSettingsProvider.notifier).setWidth(v),
      extraChild: Column(
        children: [
          SizedBox(height: isLandscape ? 6 : 12),
          Container(
            width: double.infinity,
            height: isLandscape ? 32 : 40,
            decoration: BoxDecoration(
              color: Colors.grey.withAlpha(10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: CustomPaint(
              painter: TrackPathPainter(
                color: settings.color,
                strokeWidth: settings.width,
              ),
            ),
          ),
        ],
      ),
    );

    final maxSpeedCard = SettingsCard(
      title: t.maxSpeedThreshold,
      valueText: "${settings.maxSpeedThresholdKmh.toStringAsFixed(0)} km/h",
      value: settings.maxSpeedThresholdKmh,
      min: 1,
      max: 100,
      divisions: 99,
      onChanged: (value) => ref
          .read(trackSettingsProvider.notifier)
          .setMaxSpeedThreshold(value),
      extraChild: Text(
        t.maxSpeedThresholdDescription,
        maxLines: isLandscape ? 4 : null,
        overflow: isLandscape ? TextOverflow.ellipsis : null,
        style: isLandscape ? const TextStyle(fontSize: 12) : null,
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F7),
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        elevation: 0,
        centerTitle: isLandscape,
        toolbarHeight: isLandscape ? 46 : null,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          t.trackTab,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: isLandscape
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(18),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // 1. Color del track
                      Row(
                        children: [
                          SizedBox(
                            width: 170,
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: settings.color,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.black12),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    t.trackColor,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1F3B4D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: CustomPaint(
                              size: const Size(double.infinity, 20),
                              painter: TrackPathPainter(
                                color: settings.color,
                                strokeWidth: settings.width,
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF2B678F),
                              side: const BorderSide(
                                color: Color(0xFF2B678F),
                                width: 1.2,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.palette_outlined, size: 18),
                            label: const Text(
                              'CANVIA EL COLOR',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () async {
                              final color = await showTrackColorPickerDialog(
                                context: context,
                                initialColor: settings.color,
                              );
                              if (color != null) {
                                ref
                                    .read(trackSettingsProvider.notifier)
                                    .setColor(color);
                              }
                            },
                          ),
                        ],
                      ),

                      const Divider(height: 1, color: Color(0xFFE5E5EA)),

                      // 2. Gruix del traç
                      TrackLandscapeSliderRow(
                        label: t.trackWidth,
                        value: settings.width,
                        min: 1,
                        max: 10,
                        divisions: 18,
                        valueText: "${settings.width.toStringAsFixed(1)} px",
                        onChanged: (v) => ref
                            .read(trackSettingsProvider.notifier)
                            .setWidth(v),
                      ),

                      const Divider(height: 1, color: Color(0xFFE5E5EA)),

                      // 3. Llindar de velocitat + descripció
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TrackLandscapeSliderRow(
                            label: t.maxSpeedThreshold,
                            value: settings.maxSpeedThresholdKmh,
                            min: 1,
                            max: 100,
                            divisions: 99,
                            valueText:
                                "${settings.maxSpeedThresholdKmh.toStringAsFixed(0)} km/h",
                            onChanged: (value) => ref
                                .read(trackSettingsProvider.notifier)
                                .setMaxSpeedThreshold(value),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t.maxSpeedThresholdDescription,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionTitle(t.trackColor),
                colorCard,
                const SizedBox(height: 8),
                SectionTitle(t.trackWidth),
                widthCard,
                SectionTitle(t.maxSpeedThreshold),
                maxSpeedCard,
                const SizedBox(height: 40),
              ],
            ),
    );
  }
}

class TrackLandscapeSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String valueText;
  final ValueChanged<double> onChanged;

  const TrackLandscapeSliderRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final step = (max - min) / divisions;
    const primaryBlue = AppColors.primary;

    return Row(
      children: [
        SizedBox(
          width: 170,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1F3B4D),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: value > min
              ? () => onChanged((value - step).clamp(min, max))
              : null,
          icon: const Icon(Icons.remove_circle_outline, size: 26),
          color: primaryBlue,
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: primaryBlue,
              inactiveTrackColor: primaryBlue.withAlpha(35),
              trackHeight: 5,
              thumbColor: primaryBlue,
              overlayColor: primaryBlue.withAlpha(30),
              tickMarkShape: SliderTickMarkShape.noTickMark,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ),
        IconButton(
          onPressed: value < max
              ? () => onChanged((value + step).clamp(min, max))
              : null,
          icon: const Icon(Icons.add_circle_outline, size: 26),
          color: primaryBlue,
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 8),
        Container(
          width: 80,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: primaryBlue,
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            valueText,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class TrackPathPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  TrackPathPainter({required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant TrackPathPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}
