import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../utils/age_utils.dart';
import '../widgets/member_widgets.dart';
import 'add_edit_member_screen.dart';

class MemberProfileScreen extends StatefulWidget {
  final FamilyMember member;
  const MemberProfileScreen({super.key, required this.member});

  @override
  State<MemberProfileScreen> createState() => _MemberProfileScreenState();
}

class _MemberProfileScreenState extends State<MemberProfileScreen> {

  @override
  void initState() {
    super.initState();
    // Listen to appState so UI rebuilds when member data changes
    // (e.g. after photo is saved or member is edited).
    appState.addListener(_onStateChange);
  }

  @override
  void dispose() {
    appState.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() => setState(() {});

  /// Pull-to-refresh handler.
  Future<void> _onRefresh() async {
    await appState.loadMembers();
  }

  /// Pick a photo from gallery or camera and save it permanently.
  Future<void> _pickPhoto(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    // Copy photo to app's permanent documents directory so it
    // survives app restarts (cache directory gets cleared by Android).
    final appDir = await getApplicationDocumentsDirectory();
    final photoDir = Directory('${appDir.path}/photos');
    if (!await photoDir.exists()) await photoDir.create();
    final fileName = '${widget.member.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final permanentPath = '${photoDir.path}/$fileName';
    await File(picked.path).copy(permanentPath);

    final liveMember = appState.findById(widget.member.id) ?? widget.member;
    final updated = liveMember.copyWith(photoPath: permanentPath);
    await appState.updateMember(updated);
    if (mounted) setState(() {});
  }

  /// Show a bottom sheet to choose camera or gallery.
  void _showPhotoOptions() {
    final liveMember = appState.findById(widget.member.id) ?? widget.member;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Profile Photo',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined,
                  color: AppColors.primary),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primary),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto(ImageSource.gallery);
              },
            ),
            if (liveMember.photoPath != null)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: AppColors.error),
                title: const Text('Remove photo',
                    style: TextStyle(color: AppColors.error)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final updated =
                      liveMember.copyWith(clearPhoto: true);
                  await appState.updateMember(updated);
                  if (mounted) setState(() {});
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Re-fetch live member data from appState so we always show
    // the latest info including any recently updated photo.
    final liveMember = appState.findById(widget.member.id) ?? widget.member;

    // Look up all spouses (now a list, supports multiple marriages).
    final spouses = liveMember.spouseIds
        .map((id) => appState.findById(id))
        .whereType<FamilyMember>()
        .toList();

    // Look up parent — only one is stored as parentId; the second
    // parent is inferred as the stored parent's spouse(s).
    final parent = liveMember.parentId != null
        ? appState.findById(liveMember.parentId!)
        : null;

    // The second parent = the stored parent's spouse who ALSO has
    // this child in their childrenIds list. This is more accurate
    // than showing ALL of the parent's spouses, since in multiple-
    // marriage scenarios only ONE spouse is the actual other parent.
    final otherParents = parent != null
        ? parent.spouseIds
            .map((id) => appState.findById(id))
            .whereType<FamilyMember>()
            .where((s) =>
                // Only include spouses who have this child in their
                // own childrenIds list — this identifies who the
                // actual co-parent is vs. a different-marriage spouse.
                s.childrenIds.contains(liveMember.id) ||
                // Fallback: if no spouse has the child in childrenIds
                // yet (e.g. old data), show the first spouse only.
                parent.spouseIds.length == 1)
            .toList()
        : <FamilyMember>[];

    // Show only this member's OWN children (stored in their
    // childrenIds). We don't combine with spouse's children here
    // because each spouse only has their shared children in their
    // own childrenIds list — combining would incorrectly show
    // children from a different marriage on the wrong parent's profile.
    final children = liveMember.childrenIds
        .map((id) => appState.findById(id))
        .whereType<FamilyMember>()
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: _onRefresh,
        color: AppColors.primary,
        child: CustomScrollView(
          slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: liveMember.gender == Gender.male
                ? AppColors.maleColor
                : AppColors.femaleColor,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: liveMember.gender == Gender.male
                        ? [AppColors.maleColor, AppColors.maleColor.withOpacity(0.7)]
                        : [AppColors.femaleColor, AppColors.femaleColor.withOpacity(0.7)],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 40),
                    // Tappable avatar — shows photo if set, else initials.
                    // Camera icon overlay indicates it's tappable.
                    GestureDetector(
                      onTap: _showPhotoOptions,
                      child: Stack(
                        children: [
                          liveMember.photoPath != null &&
                                  File(liveMember.photoPath!).existsSync()
                              ? CircleAvatar(
                                  radius: 48,
                                  backgroundImage:
                                      FileImage(File(liveMember.photoPath!)),
                                )
                              : CircleAvatar(
                                  radius: 48,
                                  backgroundColor:
                                      Colors.white.withOpacity(0.2),
                                  child: Text(
                                    liveMember.initials,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                          // Camera badge in bottom-right corner.
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: Colors.white, width: 1.5),
                              ),
                              child: const Icon(Icons.camera_alt,
                                  size: 14, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      appState.displayName(liveMember),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      liveMember.nameAr,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.white),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddEditMemberScreen(member: liveMember),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.white),
                onPressed: () => _confirmDelete(context),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                // Basic info card
                _infoCard(context, [
                  _infoRow(Icons.wc, 'Gender',
                      liveMember.gender == Gender.male ? 'Male' : 'Female'),
                  if (appState.showBirthDates)
                  _infoRow(Icons.cake_outlined, 'Date of Birth',
                      liveMember.dateOfBirth != null
                          ? '${liveMember.dateOfBirth!}  •  ${calculateAge(liveMember.dateOfBirth) ?? ''}'
                          : 'Unknown'),
                  if (appState.showNotes && liveMember.notes != null && liveMember.notes!.isNotEmpty)
                    _infoRow(Icons.notes, 'Notes', liveMember.notes!),
                ]),

                // Family connections
                const SectionHeader(title: 'Family Connections'),

                // Show parent(s) — the stored parent plus any of
                // their spouses who are also in the tree.
                if (parent != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 4),
                    child: _relationLabel(
                        otherParents.isNotEmpty ? 'Parents' : 'Parent'),
                  ),
                  Card(
                    child: MemberListTile(
                      member: parent,
                      onTap: () => Navigator.pushReplacement(context,
                          MaterialPageRoute(builder: (_) =>
                              MemberProfileScreen(member: parent))),
                    ),
                  ),
                  ...otherParents.map((p) => Card(
                    child: MemberListTile(
                      member: p,
                      onTap: () => Navigator.pushReplacement(context,
                          MaterialPageRoute(builder: (_) =>
                              MemberProfileScreen(member: p))),
                    ),
                  )),
                ],

                // Show all spouses (supports multiple marriages).
                if (spouses.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _relationLabel(
                        spouses.length > 1 ? 'Spouses' : 'Spouse'),
                  ),
                  ...spouses.map((spouse) => Card(
                    child: MemberListTile(
                      member: spouse,
                      onTap: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MemberProfileScreen(member: spouse),
                        ),
                      ),
                    ),
                  )),
                ],

                if (children.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _relationLabel(
                        'Children (${children.length})'),
                  ),
                  ...children.map((child) => Card(
                        child: MemberListTile(
                          member: child,
                          onTap: () => Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  MemberProfileScreen(member: child),
                            ),
                          ),
                        ),
                      )),
                ],

                const SizedBox(height: 30),
              ],
            ),
          ),
        ],
      ),
      ), // RefreshIndicator
    );
  }

  Widget _infoCard(BuildContext context, List<Widget> rows) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: rows),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary)),
              Text(value,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _relationLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Member?'),
        content: Text(
            'Are you sure you want to remove \${widget.member.name} from the family tree? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await appState.deleteMember(widget.member.id);
              if (!context.mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${widget.member.name} removed'),
                  backgroundColor: AppColors.error,
                ),
              );
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
