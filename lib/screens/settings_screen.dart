import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/browser_settings.dart';
import '../theme/app_colors.dart';
import '../widgets/menu_how_to_animation.dart';
import '../widgets/volume_how_to_animation.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<BrowserSettings>(context);
    final AppColors colors = context.colors;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.card,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Settings',
          style: TextStyle(color: colors.text, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colors.text),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          _buildSectionHeader(colors, 'DISPLAY & IMMERSIVE', Icons.fullscreen),
          const SizedBox(height: 8),

          // Tilt Auto-Rotate
          _buildSwitchTile(
            colors: colors,
            title: 'Tilt Auto-Rotate',
            value: settings.appAutoRotate,
            icon: Icons.screen_rotation,
            onChanged: (val) => settings.toggleAppAutoRotate(val),
          ),

          const SizedBox(height: 8),

          // Auto-Hide Delay
          _buildCard(
            colors: colors,
            child: ListTile(
              leading: Icon(Icons.timer, color: colors.accent),
              title: Text(
                'Auto-Hide Delay',
                style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
              ),
              trailing: DropdownButton<int>(
                value: settings.autoHideDelaySeconds,
                dropdownColor: colors.card,
                underline: const SizedBox(),
                style: TextStyle(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 14),
                items: const [
                  DropdownMenuItem(value: 3, child: Text('3s')),
                  DropdownMenuItem(value: 5, child: Text('5s')),
                  DropdownMenuItem(value: 8, child: Text('8s')),
                  DropdownMenuItem(value: 10, child: Text('10s')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    settings.setAutoHideDelaySeconds(val);
                  }
                },
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Refresh Rate
          _buildCard(
            colors: colors,
            child: ListTile(
              leading: Icon(Icons.speed, color: colors.accent),
              title: Text(
                'Refresh Rate',
                style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
              ),
              trailing: DropdownButton<String>(
                value: settings.fpsOption,
                dropdownColor: colors.card,
                underline: const SizedBox(),
                style: TextStyle(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 14),
                items: const [
                  DropdownMenuItem(value: 'MAX', child: Text('Max FPS')),
                  DropdownMenuItem(value: '60', child: Text('60 FPS')),
                  DropdownMenuItem(value: '90', child: Text('90 FPS')),
                  DropdownMenuItem(value: '120', child: Text('120 FPS')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    settings.setFpsOption(val);
                  }
                },
              ),
            ),
          ),

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'MENU FLOATING BUTTON', Icons.touch_app),
          const SizedBox(height: 8),

          // Control Method Card (Normal vs Brightness by Movement) + How-To Animation
          _buildControlMethodCard(
            colors: colors,
            selectedMode: settings.menuControlMode,
            segments: const [
              ButtonSegment(
                value: 'NORMAL',
                label: Text('Normal', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: 'BRIGHTNESS',
                label: Text('Brightness by Movement', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12)),
              ),
            ],
            onChanged: (mode) => settings.setMenuControlMode(mode),
            animation: MenuHowToAnimation(
              key: ValueKey(settings.menuControlMode),
              mode: settings.menuControlMode,
            ),
          ),

          const SizedBox(height: 8),

          // Menu Button Size Slider
          _buildSizeSliderTile(
            colors: colors,
            title: 'Size',
            value: settings.fabSize,
            icon: Icons.radio_button_checked,
            onChanged: (v) => settings.setFabSize(v),
          ),

          const SizedBox(height: 8),

          // Menu Button Opacity Slider (0% - 100%)
          _buildSliderTile(
            colors: colors,
            title: 'Opacity',
            value: settings.fabOpacity,
            icon: Icons.opacity,
            onChanged: (v) => settings.setFabOpacity(v),
          ),

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'ROTATION FLOATING BUTTON', Icons.screen_rotation),
          const SizedBox(height: 8),

          // Rotation Button Size Slider
          _buildSizeSliderTile(
            colors: colors,
            title: 'Size',
            value: settings.rotationBtnSize,
            icon: Icons.crop_rotate,
            onChanged: (v) => settings.setRotationBtnSize(v),
          ),

          const SizedBox(height: 8),

          // Rotation Button Opacity Slider (0% - 100%)
          _buildSliderTile(
            colors: colors,
            title: 'Opacity',
            value: settings.rotationBtnOpacity,
            icon: Icons.opacity,
            onChanged: (v) => settings.setRotationBtnOpacity(v),
          ),

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'VOLUME BOOSTER BUTTON', Icons.volume_up),
          const SizedBox(height: 8),

          // Control Method Card (Slider vs Button Movement) + How-To Animation
          _buildControlMethodCard(
            colors: colors,
            selectedMode: settings.volumeControlMode,
            segments: const [
              ButtonSegment(
                value: 'SLIDER',
                label: Text('Slider', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: 'POSITION',
                label: Text('Button Movement', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12)),
              ),
            ],
            onChanged: (mode) => settings.setVolumeControlMode(mode),
            animation: VolumeHowToAnimation(
              key: ValueKey(settings.volumeControlMode),
              mode: settings.volumeControlMode,
            ),
          ),

          const SizedBox(height: 8),

          // Volume Button Size Slider
          _buildSizeSliderTile(
            colors: colors,
            title: 'Button Size',
            value: settings.volumeBtnSize,
            icon: Icons.volume_up,
            onChanged: (v) => settings.setVolumeBtnSize(v),
          ),

          const SizedBox(height: 8),

          // Volume Button Opacity Slider (0% - 100%)
          _buildSliderTile(
            colors: colors,
            title: 'Button Opacity',
            value: settings.volumeBtnOpacity,
            icon: Icons.opacity,
            onChanged: (v) => settings.setVolumeBtnOpacity(v),
          ),

          if (settings.volumeControlMode == 'SLIDER') ...[
            const SizedBox(height: 8),

            // Volume Slider Opacity Slider (0% - 100%)
            _buildSliderTile(
              colors: colors,
              title: 'Slider Opacity',
              value: settings.volumeSliderOpacity,
              icon: Icons.tune,
              onChanged: (v) => settings.setVolumeSliderOpacity(v),
            ),

            const SizedBox(height: 8),

            // Slider Visibility Mode Card (Auto vs Manual)
            _buildCard(
              colors: colors,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.visibility, color: colors.accent, size: 20),
                        const SizedBox(width: 12),
                        Text(
                          'Slider Mode',
                          style: TextStyle(
                            color: colors.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const Spacer(),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'AUTO',
                              label: Text('Auto', style: TextStyle(fontSize: 12)),
                            ),
                            ButtonSegment(
                              value: 'MANUAL',
                              label: Text('Manual', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                          selected: {settings.volumeSliderMode},
                          onSelectionChanged: (Set<String> newSelection) {
                            settings.setVolumeSliderMode(newSelection.first);
                          },
                          style: _segmentedStyle(colors),
                        ),
                      ],
                    ),
                    if (settings.volumeSliderMode == 'AUTO') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const SizedBox(width: 32),
                          Expanded(
                            child: Text(
                              'Auto-Hide Delay',
                              style: TextStyle(color: colors.textSecondary, fontSize: 13),
                            ),
                          ),
                          DropdownButton<int>(
                            value: settings.volumeSliderAutoDelay,
                            dropdownColor: colors.card,
                            underline: const SizedBox(),
                            isDense: true,
                            items: [
                              DropdownMenuItem(value: 3, child: Text('3s', style: TextStyle(color: colors.text, fontSize: 13))),
                              DropdownMenuItem(value: 5, child: Text('5s', style: TextStyle(color: colors.text, fontSize: 13))),
                              DropdownMenuItem(value: 7, child: Text('7s', style: TextStyle(color: colors.text, fontSize: 13))),
                              DropdownMenuItem(value: 10, child: Text('10s', style: TextStyle(color: colors.text, fontSize: 13))),
                            ],
                            onChanged: (val) {
                              if (val != null) settings.setVolumeSliderAutoDelay(val);
                            },
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Text(
                          'Click to show and hide',
                          style: TextStyle(color: colors.textHint, fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'SLEEP TIMER (KILL APP)', Icons.timer_outlined),
          const SizedBox(height: 8),

          _buildCard(
            colors: colors,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (settings.isKillTimerActive) ...[
                    Row(
                      children: [
                        Icon(Icons.hourglass_top, color: colors.accent, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'App Closing In:',
                                style: TextStyle(color: colors.textSecondary, fontSize: 12),
                              ),
                              Text(
                                settings.formattedKillTimerRemaining,
                                style: TextStyle(
                                  color: colors.accent,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colors.error,
                            side: BorderSide(color: colors.error),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          ),
                          icon: const Icon(Icons.stop_circle_outlined, size: 16),
                          label: const Text('Reset', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            settings.resetKillTimer();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Kill timer cancelled', style: TextStyle(color: colors.text)),
                                backgroundColor: colors.card,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: settings.killTimerProgress,
                        backgroundColor: colors.border,
                        valueColor: AlwaysStoppedAnimation(colors.accent),
                        minHeight: 5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Divider(color: colors.border, height: 1),
                    const SizedBox(height: 12),
                  ],

                  Text(
                    'Select Duration to Auto-Kill App:',
                    style: TextStyle(color: colors.text, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),

                  // Options: 10m, 20m, 30m, 40m, 60m, Custom, Reset
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final minutes in [10, 20, 30, 40, 60])
                        Builder(
                          builder: (context) {
                            final bool isSelected =
                                settings.selectedKillAppMinutes == minutes &&
                                    settings.isKillTimerActive;
                            return ChoiceChip(
                              label: Text('${minutes}m'),
                              selected: isSelected,
                              selectedColor: colors.accent,
                              backgroundColor: colors.background,
                              checkmarkColor: colors.onAccent,
                              side: BorderSide(
                                color: isSelected ? colors.accent : colors.border,
                              ),
                              labelStyle: TextStyle(
                                color: isSelected ? colors.onAccent : colors.text,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              onSelected: (selected) {
                                if (selected) {
                                  settings.startKillTimer(minutes);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'App will close in $minutes minutes',
                                        style: TextStyle(color: colors.text),
                                      ),
                                      backgroundColor: colors.card,
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                } else {
                                  settings.resetKillTimer();
                                }
                              },
                            );
                          },
                        ),
                      ActionChip(
                        avatar: Icon(Icons.edit, size: 14, color: colors.accent),
                        label: const Text('Custom'),
                        backgroundColor: colors.background,
                        side: BorderSide(color: colors.border),
                        labelStyle: TextStyle(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 12),
                        onPressed: () => _showCustomTimerDialog(context, settings),
                      ),
                      if (settings.isKillTimerActive)
                        ActionChip(
                          avatar: Icon(Icons.close, size: 14, color: colors.error),
                          label: const Text('Reset'),
                          backgroundColor: colors.background,
                          side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
                          labelStyle: TextStyle(color: colors.error, fontWeight: FontWeight.bold, fontSize: 12),
                          onPressed: () => settings.resetKillTimer(),
                        ),
                    ],
                  ),

                  const SizedBox(height: 8),
                  Text(
                    'A floating moveable countdown widget will appear on screen when timer is active.',
                    style: TextStyle(color: colors.textHint, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'ADBLOCK & PRIVACY', Icons.security),
          const SizedBox(height: 8),

          // Ad Blocker
          _buildSwitchTile(
            colors: colors,
            title: 'Ad Blocker',
            value: settings.adBlockerEnabled,
            icon: Icons.block,
            onChanged: (val) => settings.toggleAdBlocker(val),
          ),

          const SizedBox(height: 8),

          // JavaScript
          _buildSwitchTile(
            colors: colors,
            title: 'JavaScript',
            value: settings.javaScriptEnabled,
            icon: Icons.code,
            onChanged: (val) => settings.toggleJavaScript(val),
          ),

          const SizedBox(height: 8),

          // Secure DNS (DoH)
          _SecureDnsSection(
            colors: colors,
            settings: settings,
            segmentedStyle: _segmentedStyle(colors),
          ),

          const SizedBox(height: 24),
          _buildSectionHeader(colors, 'RESET & DATA', Icons.cleaning_services),
          const SizedBox(height: 8),

          // Reset Protection Stats Card
          _buildCard(
            colors: colors,
            child: ListTile(
              leading: Icon(Icons.refresh, color: colors.error),
              title: Text(
                'Reset Protection Stats',
                style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
              ),
              onTap: () {
                settings.resetAdCount();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Protection stats reset!', style: TextStyle(color: colors.text)),
                    backgroundColor: colors.card,
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 32),
          Center(
            child: Text(
              'Movies Store v2026.12.24',
              style: TextStyle(color: colors.textHint, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _segmentedStyle(AppColors colors) {
    return ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.accent;
        return Colors.transparent;
      }),
      foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.onAccent;
        return colors.textSecondary;
      }),
      iconColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.selected)) return colors.onAccent;
        return colors.textSecondary;
      }),
      side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
    );
  }

  Widget _buildSectionHeader(AppColors colors, String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colors.accent),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              color: colors.accent,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({required AppColors colors, required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border, width: 1.0),
      ),
      child: child,
    );
  }

  Widget _buildSwitchTile({
    required AppColors colors,
    required String title,
    required bool value,
    required IconData icon,
    required ValueChanged<bool> onChanged,
  }) {
    return _buildCard(
      colors: colors,
      child: SwitchListTile(
        activeTrackColor: colors.accent,
        activeThumbColor: colors.onAccent,
        inactiveThumbColor: colors.textHint,
        inactiveTrackColor: colors.border,
        secondary: Icon(icon, color: colors.accent),
        title: Text(
          title,
          style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildControlMethodCard({
    required AppColors colors,
    required String selectedMode,
    required List<ButtonSegment<String>> segments,
    required ValueChanged<String> onChanged,
    required Widget animation,
  }) {
    return _buildCard(
      colors: colors,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune, color: colors.accent, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Control Method',
                    style: TextStyle(
                      color: colors.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: segments,
                selected: {selectedMode},
                onSelectionChanged: (Set<String> newSelection) {
                  onChanged(newSelection.first);
                },
                style: _segmentedStyle(colors),
              ),
            ),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: animation,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliderTile({
    required AppColors colors,
    required String title,
    required double value,
    required IconData icon,
    required ValueChanged<double> onChanged,
  }) {
    final int percent = (value * 100).round();
    return _buildCard(
      colors: colors,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
        child: Row(
          children: [
            Icon(icon, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
            SizedBox(
              width: 130,
              child: SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: colors.accent,
                  inactiveTrackColor: colors.border,
                  thumbColor: colors.accent,
                  overlayColor: colors.accent.withValues(alpha: 0.2),
                  trackHeight: 3.0,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
                ),
                child: Slider(
                  value: value.clamp(0.0, 1.0),
                  min: 0.0,
                  max: 1.0,
                  divisions: 100,
                  onChanged: onChanged,
                ),
              ),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$percent%',
                textAlign: TextAlign.end,
                style: TextStyle(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSizeSliderTile({
    required AppColors colors,
    required String title,
    required double value,
    required IconData icon,
    required ValueChanged<double> onChanged,
    double min = 30.0,
    double max = 70.0,
  }) {
    final int sizeDp = value.round();
    return _buildCard(
      colors: colors,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
        child: Row(
          children: [
            Icon(icon, color: colors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: colors.text, fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
            SizedBox(
              width: 120,
              child: SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: colors.accent,
                  inactiveTrackColor: colors.border,
                  thumbColor: colors.accent,
                  overlayColor: colors.accent.withValues(alpha: 0.2),
                  trackHeight: 3.0,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.0),
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  divisions: (max - min).round(),
                  onChanged: onChanged,
                ),
              ),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '${sizeDp}dp',
                textAlign: TextAlign.end,
                style: TextStyle(color: colors.accent, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomTimerDialog(BuildContext context, BrowserSettings settings) {
    final TextEditingController controller = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) {
        final AppColors colors = dialogContext.colors;
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.timer_outlined, color: colors.accent),
              const SizedBox(width: 8),
              Text(
                'Custom Kill Timer',
                style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter duration in minutes to auto-close the app:',
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  hintText: 'e.g. 45',
                  hintStyle: TextStyle(color: colors.textHint),
                  suffixText: 'mins',
                  suffixStyle: TextStyle(color: colors.accent),
                  filled: true,
                  fillColor: colors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Cancel', style: TextStyle(color: colors.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: colors.onAccent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                final int? minutes = int.tryParse(controller.text.trim());
                if (minutes != null && minutes > 0) {
                  settings.startKillTimer(minutes);
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'App will close in $minutes minutes',
                        style: TextStyle(color: colors.text),
                      ),
                      backgroundColor: colors.card,
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: const Text('Start Timer', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }
}

class _SecureDnsSection extends StatefulWidget {
  final AppColors colors;
  final BrowserSettings settings;
  final ButtonStyle segmentedStyle;

  const _SecureDnsSection({
    required this.colors,
    required this.settings,
    required this.segmentedStyle,
  });

  @override
  State<_SecureDnsSection> createState() => _SecureDnsSectionState();
}

class _SecureDnsSectionState extends State<_SecureDnsSection> {
  late final TextEditingController _customUrlController;
  String? _customUrlError;

  @override
  void initState() {
    super.initState();
    _customUrlController = TextEditingController(
      text: widget.settings.secureDnsCustomUrl,
    );
  }

  @override
  void didUpdateWidget(covariant _SecureDnsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String stored = widget.settings.secureDnsCustomUrl;
    if (_customUrlController.text.isEmpty && stored.isNotEmpty) {
      _customUrlController.text = stored;
    }
  }

  @override
  void dispose() {
    _customUrlController.dispose();
    super.dispose();
  }

  Future<void> _submitCustomUrl() async {
    final String text = _customUrlController.text.trim();
    if (!BrowserSettings.isValidDohUrl(text)) {
      setState(() {
        _customUrlError = 'Enter a valid https:// DNS URL';
      });
      return;
    }
    setState(() {
      _customUrlError = null;
    });
    final bool saved = await widget.settings.setSecureDnsCustomUrl(text);
    if (!mounted) return;
    if (saved) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Custom DNS provider saved',
            style: TextStyle(color: widget.colors.text),
          ),
          backgroundColor: widget.colors.card,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = widget.colors;
    final BrowserSettings settings = widget.settings;
    final bool supported = settings.secureDnsSupported;
    final bool canEdit = supported && settings.secureDnsEnabled;
    final bool isCustom = settings.secureDnsProvider == 'CUSTOM';

    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            activeTrackColor: colors.accent,
            activeThumbColor: colors.onAccent,
            inactiveThumbColor: colors.textHint,
            inactiveTrackColor: colors.border,
            secondary: Icon(
              Icons.dns_outlined,
              color: supported ? colors.accent : colors.textHint,
            ),
            title: Text(
              'Use secure DNS',
              style: TextStyle(
                color: supported ? colors.text : colors.textHint,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            subtitle: Text(
              supported
                  ? 'Encrypt DNS queries using DNS-over-HTTPS (DoH).'
                  : 'Secure DNS not supported. Please update Android System WebView.',
              style: TextStyle(
                color: supported ? colors.textSecondary : colors.error,
                fontSize: 12,
              ),
            ),
            value: supported && settings.secureDnsEnabled,
            onChanged: supported
                ? (bool val) => settings.setSecureDnsEnabled(val)
                : null,
          ),
          Divider(color: colors.border, height: 1),
          Opacity(
            opacity: canEdit ? 1.0 : 0.45,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Select DNS provider',
                          style: TextStyle(
                            color: colors.text,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      DropdownButton<String>(
                        value: settings.secureDnsProvider,
                        dropdownColor: colors.card,
                        underline: const SizedBox(),
                        isDense: true,
                        style: TextStyle(
                          color: colors.accent,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'CLOUDFLARE',
                            child: Text('Cloudflare'),
                          ),
                          DropdownMenuItem(
                            value: 'GOOGLE',
                            child: Text('Google'),
                          ),
                          DropdownMenuItem(
                            value: 'ADGUARD',
                            child: Text('AdGuard'),
                          ),
                          DropdownMenuItem(
                            value: 'CUSTOM',
                            child: Text('Custom'),
                          ),
                        ],
                        onChanged: canEdit
                            ? (String? val) {
                                if (val != null) {
                                  settings.setSecureDnsProvider(val);
                                }
                              }
                            : null,
                      ),
                    ],
                  ),
                  if (!isCustom) ...[
                    const SizedBox(height: 4),
                    Text(
                      settings.effectiveSecureDnsUrl,
                      style: TextStyle(color: colors.textHint, fontSize: 11),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customUrlController,
                            enabled: canEdit,
                            keyboardType: TextInputType.url,
                            style: TextStyle(color: colors.text, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'https://example.com/dns-query',
                              hintStyle: TextStyle(color: colors.textHint, fontSize: 12),
                              errorText: _customUrlError,
                              filled: true,
                              fillColor: colors.background,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: colors.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: colors.border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(color: colors.accent),
                              ),
                            ),
                            onChanged: (String value) {
                              final String trimmed = value.trim();
                              setState(() {
                                if (trimmed.isEmpty ||
                                    BrowserSettings.isValidDohUrl(trimmed)) {
                                  _customUrlError = null;
                                } else {
                                  _customUrlError =
                                      'Enter a valid https:// DNS URL';
                                }
                              });
                            },
                            onSubmitted: canEdit ? (_) => _submitCustomUrl() : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.accent,
                            foregroundColor: colors.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                          onPressed: canEdit ? _submitCustomUrl : null,
                          child: const Text(
                            'Apply',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        'Mode',
                        style: TextStyle(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const Spacer(),
                      IgnorePointer(
                        ignoring: !canEdit,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'AUTO',
                              label: Text('Automatic', style: TextStyle(fontSize: 12)),
                            ),
                            ButtonSegment(
                              value: 'STRICT',
                              label: Text('Strict', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                          selected: {settings.secureDnsMode},
                          onSelectionChanged: (Set<String> newSelection) {
                            settings.setSecureDnsMode(newSelection.first);
                          },
                          style: widget.segmentedStyle,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settings.secureDnsMode == 'STRICT'
                        ? 'No fallback. Shows an error if DoH fails.'
                        : 'Falls back to system DNS if DoH fails.',
                    style: TextStyle(color: colors.textHint, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          if (supported &&
              settings.secureDnsEnabled &&
              settings.secureDnsError != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: colors.error, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      settings.secureDnsError!,
                      style: TextStyle(color: colors.error, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
