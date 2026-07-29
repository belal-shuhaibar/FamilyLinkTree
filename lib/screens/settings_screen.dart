import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../services/share_service.dart';
import '../services/pdf_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {

  @override
  void initState() {
    super.initState();
    appState.addListener(_onStateChange);
  }

  @override
  void dispose() {
    appState.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() => setState(() {});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          // App header
          Container(
            color: AppColors.primary,
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.account_tree_rounded,
                      color: Colors.white, size: 36),
                ),
                const SizedBox(height: 10),
                const Text('FamilyLink Tree',
                    style: TextStyle(color: Colors.white, fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('Version 0.1.0 – Horizontal Prototype',
                    style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
              ],
            ),
          ),

          _sectionHeader('Language / اللغة'),
          _languageOption('en', 'English', 'Primary language'),
          _languageOption('ar', 'العربية', 'Arabic – right-to-left support'),

          _sectionHeader('Display Options'),
          _switchTile(
            icon: Icons.cake_outlined,
            title: 'Show Birth Dates',
            subtitle: 'Display dates of birth in member profiles',
            value: appState.showBirthDates,
            onChanged: (v) => appState.setShowBirthDates(v),
          ),
          _switchTile(
            icon: Icons.notes,
            title: 'Show Notes',
            subtitle: 'Show notes on member profiles',
            value: appState.showNotes,
            onChanged: (v) => appState.setShowNotes(v),
          ),

          _sectionHeader('Default Tree View'),
          _radioTile('all', 'Complete Family Tree',
              'Show all members when opening the tree', Icons.account_tree),
          _radioTile('male', 'Males Only',
              'Show only males by default', Icons.male),
          _radioTile('female', 'Females Only',
              'Show only females by default', Icons.female),

          // Active setting indicator
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primary.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Tree will open in: ${_viewLabel(appState.defaultTreeView)}',
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.primary,
                      fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          _sectionHeader('Data Management'),
          _actionTile(Icons.upload_outlined, 'Export Family Tree',
              'Save a backup of your family data', AppColors.primary,
              _exportTree),
          _actionTile(Icons.picture_as_pdf_outlined, 'Export as PDF',
              'Generate a printable family report', AppColors.primary,
              _exportPdf),
          _actionTile(Icons.download_outlined, 'Import Family Tree',
              'Restore from a backup file', AppColors.primary,
              _importTree),
          _actionTile(Icons.delete_forever_outlined, 'Clear All Data',
              'Remove all family members', AppColors.error,
              () => _confirmClear()),

          _sectionHeader('About'),
          _infoTile('Developer', 'COSC 6362 – Mobile Dev'),
          _infoTile('Course', 'Summer 2026'),
          _infoTile('Platform', 'Android (Flutter)'),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  String _viewLabel(String val) {
    switch (val) {
      case 'male': return 'Males Only';
      case 'female': return 'Females Only';
      default: return 'Complete Tree';
    }
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(title.toUpperCase(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
              color: AppColors.primary, letterSpacing: 1.2)),
    );
  }

  Widget _languageOption(String value, String label, String subtitle) {
    final selected = appState.language == value;
    return ListTile(
      tileColor: selected ? AppColors.primary.withOpacity(0.05) : null,
      leading: Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: (selected ? AppColors.primary : AppColors.textLight).withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(value == 'en' ? 'EN' : 'ع',
              style: TextStyle(fontWeight: FontWeight.bold,
                  color: selected ? AppColors.primary : AppColors.textSecondary)),
        ),
      ),
      title: Text(label),
      subtitle: Text(subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: selected
          ? const Icon(Icons.check_circle, color: AppColors.primary) : null,
      onTap: () {
        appState.setLanguage(value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value == 'en'
              ? 'Language set to English'
              : 'تم تغيير اللغة إلى العربية'),
          backgroundColor: AppColors.primary,
        ));
      },
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title),
      subtitle: Text(subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeColor: AppColors.primary,
      ),
    );
  }

  Widget _radioTile(String value, String title, String subtitle, IconData icon) {
    final selected = appState.defaultTreeView == value;
    return ListTile(
      leading: Icon(icon,
          color: selected ? AppColors.primary : AppColors.textLight),
      title: Text(title),
      subtitle: Text(subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: Radio<String>(
        value: value,
        groupValue: appState.defaultTreeView,
        onChanged: (v) => appState.setDefaultTreeView(v!),
        activeColor: AppColors.primary,
      ),
      onTap: () => appState.setDefaultTreeView(value),
    );
  }

  Widget _actionTile(IconData icon, String title, String subtitle,
      Color color, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      subtitle: Text(subtitle,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      trailing: const Icon(Icons.chevron_right, color: AppColors.textLight),
      onTap: onTap,
    );
  }

  Widget _infoTile(String label, String value) {
    return ListTile(
      title: Text(label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 14)),
      trailing: Text(value,
          style: const TextStyle(fontWeight: FontWeight.w500,
              color: AppColors.textPrimary)),
    );
  }

  void _comingSoon(String f) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$f — coming in a future version')));

  /// Shows export options: share via apps or save directly to Downloads.
  Future<void> _exportTree() async {
    if (appState.members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No members to export.'),
        backgroundColor: AppColors.accent,
      ));
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export Family Tree'),
        content: const Text(
            'How would you like to export your family tree?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save to Device'),
            onPressed: () => Navigator.pop(ctx, 'save'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share'),
            onPressed: () => Navigator.pop(ctx, 'share'),
          ),
        ],
      ),
    );

    if (action == null || !mounted) return;

    try {
      if (action == 'share') {
        await ShareService.exportAndShare();
      } else {
        await ShareService.exportToDownloads();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Saved to Downloads folder'),
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () async {
              // Open the Downloads folder in the device file manager.
              await ShareService.openDownloadsFolder();
            },
          ),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Export failed: $e'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  Future<void> _exportPdf() async {
    if (appState.members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Add some family members first'),
        backgroundColor: AppColors.accent,
      ));
      return;
    }

    // Step 1: Capture tree images FIRST (before any dialog).
    // The tree widget is in the background - we need to pop back to it temporarily.
    // Instead, use a loading dialog while capturing.
    Map<String, Uint8List?> treeImages = {};

    // Show capturing dialog.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 16),
          Expanded(child: Text('Capturing tree views...')),
        ]),
      ),
    );

    try {
      treeImages = appState.captureAllFilteredTrees != null
          ? await appState.captureAllFilteredTrees!()
          : {};
    } catch (e) {
      debugPrint('Capture error: $e');
    }

    if (mounted) Navigator.pop(context); // dismiss loading
    if (!mounted) return;

    // Step 2: Ask share/save.
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export as PDF'),
        content: const Text(
            'Generate a printable family report as a PDF file.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save to Device'),
            onPressed: () => Navigator.pop(ctx, 'save'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share'),
            onPressed: () => Navigator.pop(ctx, 'share'),
          ),
        ],
      ),
    );

    if (action == null || !mounted) return;

    try {
      if (action == 'share') {
        await PdfService.exportAndShare(treeImages);
      } else {
        final path = await PdfService.exportToDownloads(treeImages);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('PDF saved to Downloads folder'),
          backgroundColor: AppColors.primary,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () async {
              await ShareService.openDownloadsFolder();
            },
          ),
        ));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('PDF export failed: $e'),
        backgroundColor: AppColors.error,
      ));
    }
  }
  /// a .familylink file directly from their device storage.
  Future<void> _importTree() async {
    final mode = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Family Tree'),
        content: const Text(
          'How would you like to import?\n\n'
          '• Replace — clears your current tree\n'
          '• Merge — adds to your existing tree',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Merge'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Replace'),
          ),
        ],
      ),
    );

    if (mode == null || !mounted) return;

    try {
      final count = await ShareService.importFromPicker(mergeMode: mode);
      if (!mounted) return;
      if (count == null) return; // user cancelled picker
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Imported $count members successfully!'),
        backgroundColor: AppColors.primary,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text(
          'Could not import — make sure it is a valid FamilyLink export.',
        ),
        backgroundColor: AppColors.error,
      ));
    }
  }

  void _confirmClear() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text(
            'This will permanently delete all family members.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              // Actually delete all members from the database.
              await appState.clearAllMembers();
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('All data cleared'),
                  backgroundColor: AppColors.error));
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }
}
