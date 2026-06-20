import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';
import 'add_edit_member_screen.dart';

class MemberProfileScreen extends StatelessWidget {
  final FamilyMember member;

  const MemberProfileScreen({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final spouse = member.spouseId != null
        ? DummyData.findById(member.spouseId!)
        : null;
    final parent = member.parentId != null
        ? DummyData.findById(member.parentId!)
        : null;
    final children = member.childrenIds
        .map((id) => DummyData.findById(id))
        .whereType<FamilyMember>()
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: member.gender == Gender.male
                ? AppColors.maleColor
                : AppColors.femaleColor,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: member.gender == Gender.male
                        ? [AppColors.maleColor, AppColors.maleColor.withOpacity(0.7)]
                        : [AppColors.femaleColor, AppColors.femaleColor.withOpacity(0.7)],
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 40),
                    CircleAvatar(
                      radius: 48,
                      backgroundColor: Colors.white.withOpacity(0.2),
                      child: Text(
                        member.initials,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      member.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      member.nameAr,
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
                    builder: (_) => AddEditMemberScreen(member: member),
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
                      member.gender == Gender.male ? 'Male' : 'Female'),
                  if (appState.showBirthDates)
                  _infoRow(Icons.cake_outlined, 'Date of Birth',
                      member.dateOfBirth ?? 'Unknown'),
                  if (appState.showNotes && member.notes != null && member.notes!.isNotEmpty)
                    _infoRow(Icons.notes, 'Notes', member.notes!),
                ]),

                // Family connections
                const SectionHeader(title: 'Family Connections'),

                if (parent != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: _relationLabel('Parent'),
                  ),
                  Card(
                    child: MemberListTile(
                      member: parent,
                      onTap: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MemberProfileScreen(member: parent),
                        ),
                      ),
                    ),
                  ),
                ],

                if (spouse != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: _relationLabel('Spouse'),
                  ),
                  Card(
                    child: MemberListTile(
                      member: spouse,
                      onTap: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MemberProfileScreen(member: spouse),
                        ),
                      ),
                    ),
                  ),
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
            'Are you sure you want to remove ${member.name} from the family tree? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${member.name} removed'),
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
