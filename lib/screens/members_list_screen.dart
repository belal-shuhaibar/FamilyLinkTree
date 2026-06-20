import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../widgets/member_widgets.dart';
import 'member_profile_screen.dart';
import 'add_edit_member_screen.dart';

class MembersListScreen extends StatefulWidget {
  const MembersListScreen({super.key});

  @override
  State<MembersListScreen> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends State<MembersListScreen> {
  Gender? _genderFilter;

  List<FamilyMember> get _filtered {
    if (_genderFilter == null) return DummyData.members;
    return DummyData.members
        .where((m) => m.gender == _genderFilter)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Members'),
        actions: [
          PopupMenuButton<Gender?>(
            icon: const Icon(Icons.filter_list),
            onSelected: (val) => setState(() => _genderFilter = val),
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: null, child: Text('All Members')),
              const PopupMenuItem(value: Gender.male, child: Text('Male Only')),
              const PopupMenuItem(
                  value: Gender.female, child: Text('Female Only')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Summary bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                Text(
                  '${_filtered.length} member${_filtered.length != 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                if (_genderFilter != null) ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() => _genderFilter = null),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _genderFilter == Gender.male ? 'Male' : 'Female',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.accent),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.close,
                              size: 12, color: AppColors.accent),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _filtered.isEmpty
                ? _emptyState()
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80, top: 8),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final m = _filtered[i];
                      return Card(
                        child: MemberListTile(
                          member: m,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MemberProfileScreen(member: m),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddEditMemberScreen()),
        ),
        child: const Icon(Icons.person_add),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.people_outline,
              size: 64, color: AppColors.textLight.withOpacity(0.5)),
          const SizedBox(height: 16),
          const Text('No members found',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _genderFilter = null),
            child: const Text('Clear filter'),
          ),
        ],
      ),
    );
  }
}
