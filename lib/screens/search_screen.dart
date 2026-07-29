import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';
import 'member_profile_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  List<FamilyMember> get _results {
    if (_query.isEmpty) return [];
    final q = _query.toLowerCase();
    return appState.members.where((m) {
      return m.name.toLowerCase().contains(q) ||
          m.nameAr.contains(q) ||
          (m.notes?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Members')),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search by name (English or Arabic)...',
                prefixIcon:
                    const Icon(Icons.search, color: AppColors.textLight),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_query.isEmpty) {
      return _emptyPrompt();
    }
    if (_results.isEmpty) {
      return _noResults();
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: _results.length,
      itemBuilder: (_, i) {
        final m = _results[i];
        return Card(
          child: MemberListTile(
            member: m,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MemberProfileScreen(member: m),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GenderBadge(gender: m.gender),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppColors.textLight),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _emptyPrompt() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.manage_search,
              size: 72, color: AppColors.primary.withOpacity(0.25)),
          const SizedBox(height: 16),
          const Text(
            'Search the family tree',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Type a name in English or Arabic\nto find family members',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: appState.members
                  .take(4)
                  .map((m) => GestureDetector(
                        onTap: () {
                          _controller.text = m.name.split(' ').first;
                          setState(() => _query = _controller.text);
                        },
                        child: Chip(
                          avatar: MemberAvatar(member: m, radius: 12),
                          backgroundColor: AppColors.cardBg,
                          side: BorderSide(color: AppColors.divider),
                          label: Text(
                            m.name.split(' ').first,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noResults() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off,
              size: 64, color: AppColors.textLight.withOpacity(0.5)),
          const SizedBox(height: 16),
          Text(
            'No results for "$_query"',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try a different spelling or name',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
