import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/app_settings.dart';
import '../services/phone_pdf_library.dart';
import '../widgets/app_wallpaper.dart';

/// Matches `version:` in pubspec.yaml.
const appVersion = '1.0.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final library = PhonePdfLibrary.instance;

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('settingsTitle'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, library]),
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              _SectionHeader(context.tr('appearance')),
              _Padded(
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(context.tr('themeSystem')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(context.tr('themeLight')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text(context.tr('themeDark')),
                    ),
                  ],
                  selected: {settings.themeMode},
                  onSelectionChanged: (selection) =>
                      settings.setThemeMode(selection.first),
                ),
              ),
              _Padded(
                top: 8,
                child: Text(
                  context.tr('themeNote'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 16),
              _Padded(
                child: Text(
                  context.tr('wallpaper'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    for (final preset in wallpaperPresets)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _WallpaperTile(
                            preset: preset,
                            selected: settings.wallpaperId == preset.id,
                            onTap: () => settings.setWallpaper(preset.id),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(context.tr('language')),
                subtitle: Text(
                  AppStrings.languageNames[settings.languageCode] ?? 'English',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _pickLanguage(context),
              ),
              const Divider(),
              _SectionHeader(context.tr('filesTitle')),
              SwitchListTile(
                secondary: const Icon(Icons.search),
                title: Text(context.tr('scanPhonePdfs')),
                subtitle: Text(context.tr('scanSubtitle')),
                value: settings.scanPhonePdfs,
                onChanged: (value) {
                  settings.setScanPhonePdfs(value);
                  if (value) library.refresh();
                },
              ),
              if (settings.scanPhonePdfs) _buildScanStatus(context, library),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(context.tr('about')),
                subtitle: Text('${context.tr('version')} $appVersion'),
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'Marginalia',
                  applicationVersion: appVersion,
                  applicationIcon: const Icon(Icons.auto_stories, size: 40),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(context.tr('aboutDescription')),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildScanStatus(BuildContext context, PhonePdfLibrary library) {
    if (!library.hasAccess) {
      return ListTile(
        leading: const Icon(Icons.folder_open),
        title: Text(context.tr('scanAccessNeeded')),
        trailing: FilledButton(
          onPressed: () {
            library.requestAccess();
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(context.tr('accessHint'))));
          },
          child: Text(context.tr('allowAccess')),
        ),
      );
    }

    return ListTile(
      leading: library.scanning
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.picture_as_pdf_outlined),
      title: Text(
        library.scanning
            ? context.tr('scanning')
            : context.tr('scanFound', {'n': '${library.files.length}'}),
      ),
      trailing: TextButton(
        onPressed: library.scanning ? null : library.scan,
        child: Text(context.tr('scanNow')),
      ),
    );
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final settings = AppSettings.instance;
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(ctx.tr('language')),
        children: [
          for (final entry in AppStrings.languageNames.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, entry.key),
              child: Row(
                children: [
                  Expanded(child: Text(entry.value)),
                  if (entry.key == settings.languageCode)
                    const Icon(Icons.check),
                ],
              ),
            ),
        ],
      ),
    );
    if (chosen != null) settings.setLanguage(chosen);
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;

  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _Padded extends StatelessWidget {
  final Widget child;
  final double top;

  const _Padded({required this.child, this.top = 0});

  @override
  Widget build(BuildContext context) {
    return Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), child: child);
  }
}

class _WallpaperTile extends StatelessWidget {
  final WallpaperPreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _WallpaperTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 0.62,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WallpaperBackdrop(preset: preset, cacheWidth: 240),
                    if (selected)
                      Center(
                        child: CircleAvatar(
                          radius: 14,
                          backgroundColor: theme.colorScheme.primary,
                          child: Icon(
                            Icons.check,
                            size: 18,
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(preset.nameKey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
