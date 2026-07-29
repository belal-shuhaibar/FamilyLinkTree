import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';

/// Screen for adding a new family member or editing an existing one.
///
/// Relationships handled here:
///   - Parent: one parent selected from existing members
///   - Spouses: a LIST of spouses (supports multiple marriages)
///   - When saved, the database is updated on both sides of every
///     relationship (e.g. the selected parent gets this member in
///     their children_ids, each selected spouse gets this member
///     in their spouse_ids)
class AddEditMemberScreen extends StatefulWidget {
  final FamilyMember? member;           // null = adding new member
  final String? presetParentId;         // pre-fill parent (from tree +)
  final String? presetSpouseId;         // pre-fill spouse (from tree +)
  final String? presetOtherParentId;    // the other parent of a child
  final String? presetLinkedSiblingId;  // id of sibling this was added from

  const AddEditMemberScreen({
    super.key,
    this.member,
    this.presetParentId,
    this.presetSpouseId,
    this.presetOtherParentId,
    this.presetLinkedSiblingId,
  });

  @override
  State<AddEditMemberScreen> createState() => _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends State<AddEditMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _nameArController;
  late TextEditingController _dobController;
  late TextEditingController _notesController;

  Gender _gender = Gender.male;
  bool _dobUnknown = false;
  bool _isSaving = false;

  String? _selectedParentId;
  // Supports multiple spouses — user can add/remove from this list.
  List<String> _selectedSpouseIds = [];

  // Photo path — null means no photo, keeps existing on edit if unchanged.
  String? _photoPath;

  bool get _isEditing => widget.member != null;

  /// Pick a photo from camera or gallery and save to permanent storage.
  Future<void> _pickPhoto(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    // Copy to permanent storage so it survives app restarts.
    final appDir = await getApplicationDocumentsDirectory();
    final photoDir = Directory('${appDir.path}/photos');
    if (!await photoDir.exists()) await photoDir.create();
    final fileName =
        'member_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final permanentPath = '${photoDir.path}/$fileName';
    await File(picked.path).copy(permanentPath);

    setState(() => _photoPath = permanentPath);
  }

  /// Show bottom sheet to pick photo source or remove existing photo.
  void _showPhotoOptions() {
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
            if (_photoPath != null)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: AppColors.error),
                title: const Text('Remove photo',
                    style: TextStyle(color: AppColors.error)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _photoPath = null);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _nameController = TextEditingController(text: m?.name ?? '');
    _nameArController = TextEditingController(text: m?.nameAr ?? '');
    _dobController = TextEditingController(text: m?.dateOfBirth ?? '');
    _notesController = TextEditingController(text: m?.notes ?? '');
    _gender = m?.gender ?? Gender.male;
    _dobUnknown = m?.dateOfBirth == null;

    // Pre-fill from existing member (editing) or preset (quick-add).
    _selectedParentId = m?.parentId ?? widget.presetParentId;
    _selectedSpouseIds = List<String>.from(
      m?.spouseIds ?? (widget.presetSpouseId != null ? [widget.presetSpouseId!] : []),
    );
    _photoPath = m?.photoPath;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameArController.dispose();
    _dobController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final name = _nameController.text.trim();
    final nameAr = _nameArController.text.trim();
    final dob = _dobUnknown ? null : _dobController.text.trim();
    final notes = _notesController.text.trim();

    try {
      FamilyMember resultMember;

      if (_isEditing) {
        // When editing, update the member with new values including
        // the potentially changed spouse list.
        resultMember = widget.member!.copyWith(
          name: name,
          nameAr: nameAr.isEmpty ? name : nameAr,
          gender: _gender,
          dateOfBirth: dob,
          notes: notes.isEmpty ? null : notes,
          parentId: _selectedParentId,
          spouseIds: _selectedSpouseIds,
          photoPath: _photoPath,
          clearPhoto: _photoPath == null && widget.member!.photoPath != null,
        );
        await appState.updateMember(resultMember);
      } else {
        // When adding, pass only the first spouse (if any) to addMember
        // since it handles the bidirectional link for one spouse.
        // Additional spouses are linked below via updateMember.
        resultMember = await appState.addMember(
          name: name,
          nameAr: nameAr.isEmpty ? name : nameAr,
          gender: _gender,
          dateOfBirth: dob,
          notes: notes.isEmpty ? null : notes,
          parentId: _selectedParentId,
          spouseId: _selectedSpouseIds.isNotEmpty
              ? _selectedSpouseIds.first
              : null,
          otherParentId: widget.presetOtherParentId,
          linkedSiblingId: widget.presetLinkedSiblingId,
          photoPath: _photoPath,
        );
        // If there are additional spouses beyond the first, update
        // the member with the full list so all links are created.
        if (_selectedSpouseIds.length > 1) {
          final updated = resultMember.copyWith(
              spouseIds: _selectedSpouseIds);
          await appState.updateMember(updated);
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$name ${_isEditing ? 'updated' : 'added'} successfully'),
        backgroundColor: AppColors.primary,
      ));
      Navigator.pop(context, resultMember);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error: $e'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  /// Opens a member picker dialog and adds the chosen member to
  /// the spouse list (if not already in it).
  Future<void> _addSpouse() async {
    // Exclude self and already-selected spouses from the picker.
    final excluded = {
      widget.member?.id ?? '',
      ..._selectedSpouseIds,
    };
    final result = await showDialog<FamilyMember>(
      context: context,
      builder: (ctx) => _MemberPickerDialog(
        title: 'Select Spouse',
        excludeIds: excluded,
      ),
    );
    if (result != null) {
      setState(() => _selectedSpouseIds.add(result.id));
    }
  }

  /// Removes a spouse from the list by their id.
  void _removeSpouse(String spouseId) {
    setState(() => _selectedSpouseIds.remove(spouseId));
  }

  Future<void> _pickParent() async {
    final excluded = {widget.member?.id ?? ''};
    final result = await showDialog<FamilyMember?>(
      context: context,
      builder: (ctx) => _MemberPickerDialog(
        title: 'Select Parent',
        excludeIds: excluded,
        allowNone: true,
      ),
    );
    if (result != false) {
      setState(() => _selectedParentId = result?.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parent = _selectedParentId != null
        ? appState.findById(_selectedParentId!)
        : null;

    // Look up FamilyMember objects for each selected spouse id.
    final spouses = _selectedSpouseIds
        .map((id) => appState.findById(id))
        .whereType<FamilyMember>()
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Member' : 'Add Member'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: const Text('Save',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Avatar preview — updates as the user types their name.
            Center(
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _showPhotoOptions,
                    child: Stack(
                      children: [
                        _photoPath != null && File(_photoPath!).existsSync()
                            ? CircleAvatar(
                                radius: 44,
                                backgroundImage: FileImage(File(_photoPath!)),
                              )
                            : CircleAvatar(
                                radius: 44,
                                backgroundColor: (_gender == Gender.male
                                        ? AppColors.maleColor
                                        : AppColors.femaleColor)
                                    .withOpacity(0.15),
                                child: Text(
                                  _nameController.text.isNotEmpty
                                      ? _nameController.text.trim()[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: _gender == Gender.male
                                        ? AppColors.maleColor
                                        : AppColors.femaleColor,
                                  ),
                                ),
                              ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                            child: const Icon(Icons.camera_alt,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _photoPath != null ? 'Tap to change photo' : 'Tap to add photo',
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 24),

            _sectionLabel('Full Name (English) *'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                hintText: 'e.g. Ibrahim Al-Hassan',
                prefixIcon: Icon(Icons.person_outline),
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Name is required' : null,
            ),
            const SizedBox(height: 16),

            _sectionLabel('Full Name (Arabic) — Optional'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nameArController,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                hintText: 'إبراهيم الحسن',
                prefixIcon: Icon(Icons.translate),
              ),
            ),
            const SizedBox(height: 16),

            _sectionLabel('Gender *'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                    child: _genderOption(Gender.male, 'Male', Icons.male)),
                const SizedBox(width: 12),
                Expanded(
                    child: _genderOption(
                        Gender.female, 'Female', Icons.female)),
              ],
            ),
            const SizedBox(height: 16),

            _sectionLabel('Date of Birth'),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _dobUnknown,
                  activeColor: AppColors.primary,
                  onChanged: (val) =>
                      setState(() => _dobUnknown = val ?? false),
                ),
                const Text('Unknown / Not available',
                    style: TextStyle(color: AppColors.textSecondary)),
              ],
            ),
            if (!_dobUnknown)
              TextFormField(
                controller: _dobController,
                readOnly: true,
                decoration: const InputDecoration(
                  hintText: 'YYYY-MM-DD',
                  prefixIcon: Icon(Icons.cake_outlined),
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: DateTime(1980),
                    firstDate: DateTime(1800),
                    lastDate: DateTime.now(),
                  );
                  if (date != null) {
                    _dobController.text =
                        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                  }
                },
              ),
            const SizedBox(height: 16),

            // ── Relationships ─────────────────────────────────────────
            _sectionLabel('Relationships'),
            const SizedBox(height: 8),

            // Parent selector (single selection).
            _relationshipButton(
              icon: Icons.people_outline,
              label: 'Parent',
              currentValue: parent?.name ?? 'Not assigned',
              isSet: parent != null,
              onTap: _pickParent,
              onClear: parent != null
                  ? () => setState(() => _selectedParentId = null)
                  : null,
            ),
            const SizedBox(height: 12),

            // Spouses section — shows each selected spouse as a
            // removable chip, plus an "Add Spouse" button so the
            // user can keep adding more spouses for remarriage.
            _sectionLabel('Spouses'),
            const SizedBox(height: 8),
            if (spouses.isNotEmpty)
              ...spouses.map((spouse) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _spouseTile(spouse),
                  )),
            OutlinedButton.icon(
              onPressed: _addSpouse,
              icon: const Icon(Icons.favorite_outline),
              label: Text(spouses.isEmpty
                  ? 'Add Spouse'
                  : 'Add Another Spouse'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                side: const BorderSide(color: AppColors.accent),
              ),
            ),
            const SizedBox(height: 16),

            _sectionLabel('Notes — Optional'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Add any notes about this family member...',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 40),
                  child: Icon(Icons.notes),
                ),
              ),
            ),
            const SizedBox(height: 32),

            ElevatedButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Icon(_isEditing ? Icons.save : Icons.person_add),
              label: Text(_isSaving
                  ? 'Saving...'
                  : (_isEditing ? 'Save Changes' : 'Add to Family Tree')),
            ),

            if (_isEditing) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _confirmDelete(context),
                icon: const Icon(Icons.delete_outline,
                    color: AppColors.error),
                label: const Text('Remove Member',
                    style: TextStyle(color: AppColors.error)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(text,
        style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary));
  }

  Widget _genderOption(Gender value, String label, IconData icon) {
    final selected = _gender == value;
    final color =
        value == Gender.male ? AppColors.maleColor : AppColors.femaleColor;
    return GestureDetector(
      onTap: () => setState(() => _gender = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? color : AppColors.divider,
              width: selected ? 2 : 1),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: selected ? color : AppColors.textLight),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected ? color : AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _relationshipButton({
    required IconData icon,
    required String label,
    required String currentValue,
    required bool isSet,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSet ? AppColors.primary.withOpacity(0.05) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color:
                  isSet ? AppColors.primary.withOpacity(0.4) : AppColors.divider),
        ),
        child: Row(
          children: [
            Icon(icon,
                color: isSet ? AppColors.primary : AppColors.textSecondary,
                size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w500, fontSize: 14)),
                  Text(currentValue,
                      style: TextStyle(
                          fontSize: 12,
                          color: isSet
                              ? AppColors.primary
                              : AppColors.textSecondary)),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                icon: const Icon(Icons.close,
                    size: 18, color: AppColors.textLight),
                onPressed: onClear,
                visualDensity: VisualDensity.compact,
              )
            else
              const Icon(Icons.chevron_right, color: AppColors.textLight),
          ],
        ),
      ),
    );
  }

  /// A tile showing one selected spouse with a remove button.
  Widget _spouseTile(FamilyMember spouse) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          MemberAvatar(member: spouse, radius: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spouse.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14)),
                Text(spouse.gender == Gender.male ? 'Male' : 'Female',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          // Remove this spouse from the list.
          IconButton(
            icon: const Icon(Icons.close,
                size: 18, color: AppColors.error),
            onPressed: () => _removeSpouse(spouse.id),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Member?'),
        content: const Text(
            'This will permanently remove this member from the family tree.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              if (widget.member != null) {
                await appState.deleteMember(widget.member!.id);
              }
              if (!mounted) return;
              Navigator.pop(context);
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

// ─── Member Picker Dialog ─────────────────────────────────────────────────────

class _MemberPickerDialog extends StatelessWidget {
  final String title;
  final Set<String> excludeIds;
  final bool allowNone;

  const _MemberPickerDialog({
    required this.title,
    required this.excludeIds,
    this.allowNone = false,
  });

  @override
  Widget build(BuildContext context) {
    final members = appState.members
        .where((m) => !excludeIds.contains(m.id))
        .toList();

    return Dialog(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          const Divider(height: 1),
          if (members.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('No members available',
                  style: TextStyle(color: AppColors.textSecondary)),
            )
          else
            SizedBox(
              height: 350,
              child: ListView(
                children: [
                  if (allowNone)
                    ListTile(
                      leading: const Icon(Icons.close,
                          color: AppColors.textLight),
                      title: const Text('None'),
                      onTap: () => Navigator.pop(context, null),
                    ),
                  ...members.map((m) => ListTile(
                        leading: MemberAvatar(member: m),
                        title: Text(m.name),
                        subtitle: Text(
                            m.gender == Gender.male ? 'Male' : 'Female'),
                        onTap: () => Navigator.pop(context, m),
                      )),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ─── Sibling Linker Dialog ────────────────────────────────────────────────────

/// Shown when a parent is assigned to a member and there are other
/// unparented members who might be siblings. Lets the user select
/// which members to also link to the same parent.
class _SiblingLinkerDialog extends StatefulWidget {
  final String parentName;
  final String memberName;
  final List<FamilyMember> candidates;

  const _SiblingLinkerDialog({
    required this.parentName,
    required this.memberName,
    required this.candidates,
  });

  @override
  State<_SiblingLinkerDialog> createState() => _SiblingLinkerDialogState();
}

class _SiblingLinkerDialogState extends State<_SiblingLinkerDialog> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.family_restroom,
                color: AppColors.primary, size: 28),
            const SizedBox(height: 10),
            Text('Any other children of ${widget.parentName}?',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(
              'These members have no parent yet. Select any who are '
              "also ${widget.parentName}'s children "
              '(siblings of ${widget.memberName}).',
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: SingleChildScrollView(
                child: Column(
                  children: widget.candidates
                      .map((m) => CheckboxListTile(
                            value: _selected.contains(m.id),
                            onChanged: (val) => setState(() => val == true
                                ? _selected.add(m.id)
                                : _selected.remove(m.id)),
                            title: Text(m.name),
                            subtitle: Text(
                                m.gender == Gender.male ? 'Male' : 'Female'),
                            secondary: MemberAvatar(member: m),
                            activeColor: AppColors.primary,
                          ))
                      .toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, <FamilyMember>[]),
                  child: const Text('None'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    widget.candidates
                        .where((m) => _selected.contains(m.id))
                        .toList(),
                  ),
                  child: const Text('Link Selected'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
