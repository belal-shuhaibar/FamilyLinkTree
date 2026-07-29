import 'dart:collection';
import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';
import 'member_profile_screen.dart';
import 'add_edit_member_screen.dart';
import '../utils/age_utils.dart';

/// Marriage colors matching those used in the tree screen,
/// so badge colors are consistent across both views.
const List<Color> kMarriageColors = [
  Color(0xFFB8860B), // gold — 1st
  Color(0xFF7B2D8B), // purple — 2nd
  Color(0xFF1A7A6E), // teal — 3rd
  Color(0xFFB85C00), // orange — 4th
  Color(0xFF1A3F8B), // blue — 5th
];

/// MembersListScreen displays the family in a structured, hierarchical
/// layout rather than a flat alphabetical list. Members are grouped by
/// generation (Generation 1, Generation 2, etc.), and within each
/// generation, married couples appear as a single "family unit" card
/// that can be expanded to reveal their children. This makes it much
/// easier to understand the family structure at a glance compared to
/// a plain scrollable list.
class MembersListScreen extends StatefulWidget {
  const MembersListScreen({super.key});

  @override
  State<MembersListScreen> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends State<MembersListScreen> {
  Gender? _genderFilter;

  /// Tracks which family unit cards are currently expanded.
  /// Key is the "primary" member's id (the one with the lower
  /// sort position in the couple), value is whether it's open.
  final Map<String, bool> _expanded = {};

  /// True when every family unit that has children is currently
  /// expanded. Used to decide which icon to show on the toggle button.
  bool get _allExpanded {
    final gens = _buildGenerations();
    final unitsWithChildren = gens
        .expand((g) => g.units)
        .where((u) => u.children.isNotEmpty);
    if (unitsWithChildren.isEmpty) return false;
    return unitsWithChildren.every((u) =>
        _expanded['${u.primary.id}_${u.spouse?.id ?? 'none'}'] == true);
  }

  /// Expands all family units if any are collapsed, or collapses all
  /// if everything is already expanded.
  void _toggleAll() {
    final gens = _buildGenerations();
    final units = gens.expand((g) => g.units).where((u) => u.children.isNotEmpty);
    final shouldExpand = !_allExpanded;
    setState(() {
      for (final unit in units) {
        _expanded['${unit.primary.id}_${unit.spouse?.id ?? 'none'}'] = shouldExpand;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Listen to appState so the list rebuilds whenever members
    // are added, edited, or deleted from any screen.
    appState.addListener(_onStateChange);
  }

  @override
  void dispose() {
    appState.removeListener(_onStateChange);
    super.dispose();
  }

  void _onStateChange() => setState(() {});

  /// Returns the filtered list of members based on the gender filter.
  List<FamilyMember> get _filtered {
    if (_genderFilter == null) return appState.members;
    return appState.members
        .where((m) => m.gender == _genderFilter)
        .toList();
  }

  /// Assigns every member a generation number using BFS (breadth-
  /// first search) starting from the true root members. This is the
  /// most reliable way to assign generations because it correctly
  /// handles spouses from different family branches, preventing the
  /// same member appearing in multiple generations.
  ///
  /// Key design decisions:
  ///   - A member's generation is determined by the FULL unfiltered
  ///     tree (via parentId chains), not the filtered subset. This
  ///     prevents filtering to one gender from incorrectly promoting
  ///     children to generation 1.
  ///   - Spouses inherit each other's generation number (a couple
  ///     always appears together in the same generation card).
  ///   - The filtered view only affects WHICH units are shown, not
  ///     which generation they belong to.
  List<_Generation> _buildGenerations() {
    final allMembers = appState.members;
    if (allMembers.isEmpty) return [];

    // Step 1: Assign generation numbers to EVERY member in the full
    // tree using BFS from root members (those with no parent at all).
    final Map<String, int> genMap = {};
    final Queue<String> queue = Queue();

    // Build a set of all member IDs who appear as a spouse in
    // someone else's spouseIds list. These are "married-in" members
    // who should inherit their spouse's generation number rather
    // than being treated as independent roots.
    // We track which member they are married to so we can assign
    // them the correct generation during BFS.
    final marriedIntoIds = <String>{};
    for (final m in allMembers) {
      for (final sid in m.spouseIds) {
        // If this spouse has no parent in the tree, they married in.
        final spouse = appState.findById(sid);
        if (spouse != null &&
            (spouse.parentId == null ||
                appState.findById(spouse.parentId!) == null)) {
          marriedIntoIds.add(sid);
        }
      }
    }

    // Find true roots — members with no parent who are NOT
    // married-in to someone else.
    // We prefer the member who has MORE spouses as the root
    // (i.e. belal with 2 spouses is the root, not ghada with 1).
    // If two married-in candidates exist for the same person,
    // the one with fewer spouseIds is the married-in one.
    final roots = allMembers.where((m) {
      final hasNoParent = m.parentId == null ||
          appState.findById(m.parentId!) == null;
      if (!hasNoParent) return false;

      // Check if this member is in someone else's spouseIds AND
      // that person has MORE or equal spouses (meaning they are
      // the primary). The one with MORE spouses is the anchor.
      for (final other in allMembers) {
        if (other.id == m.id) continue;
        if (!other.spouseIds.contains(m.id)) continue;
        // other claims m as a spouse. Is other the "primary"?
        // other is primary if they have more spouseIds than m,
        // OR if m has no parent but other does (other is more
        // established in the tree).
        final otherHasParent = other.parentId != null &&
            appState.findById(other.parentId!) != null;
        final moreSpouses = other.spouseIds.length > m.spouseIds.length;
        final sameSpousesButOtherHasParent = other.spouseIds.length ==
            m.spouseIds.length && otherHasParent;
        if (moreSpouses || sameSpousesButOtherHasParent) return false;
      }
      return true;
    });

    for (final root in roots) {
      if (!genMap.containsKey(root.id)) {
        genMap[root.id] = 1;
        queue.add(root.id);
      }
    }

    // BFS: assign each child the generation number of their parent + 1.
    while (queue.isNotEmpty) {
      final currentId = queue.removeFirst();
      final currentGen = genMap[currentId]!;
      final current = appState.findById(currentId);
      if (current == null) continue;

      // Process spouse — same generation as their partner.
      // Assign same generation to all spouses.
      for (final sid in current.spouseIds) {
        if (!genMap.containsKey(sid)) {
          genMap[sid] = currentGen;
          queue.add(sid);
        }
      }

      // Process children — one generation deeper.
      final children = allMembers.where((m) =>
          m.parentId == currentId ||
          current.spouseIds.contains(m.parentId));
      for (final child in children) {
        if (!genMap.containsKey(child.id)) {
          genMap[child.id] = currentGen + 1;
          queue.add(child.id);
        }
      }
    }

    // Step 2: Now build the visible generations using only the
    // FILTERED members, but using their pre-computed generation
    // numbers from the full tree above.
    final filtered = _filtered;
    if (filtered.isEmpty) return [];

    // Group filtered members by their generation number.
    final Map<int, List<FamilyMember>> byGen = {};
    for (final m in filtered) {
      final gen = genMap[m.id] ?? 1;
      byGen.putIfAbsent(gen, () => []).add(m);
    }

    // Step 3: Within each generation, group members into family units
    // (couples sharing the same card).
    final generations = <_Generation>[];
    for (final genNum in (byGen.keys.toList()..sort())) {
      final membersInGen = byGen[genNum]!;
      final units = _buildFamilyUnits(membersInGen);
      if (units.isNotEmpty) {
        generations.add(_Generation(number: genNum, units: units));
      }
    }

    return generations;
  }

  /// Groups a list of same-generation members into family units.
  /// Spouses are merged into one unit and each unit lists all
  /// children belonging to that couple (from the full unfiltered
  /// member list so expansion always shows complete families).
  List<_FamilyUnit> _buildFamilyUnits(List<FamilyMember> gen) {
    final units = <_FamilyUnit>[];
    final usedIds = <String>{};

    for (final member in gen) {
      if (usedIds.contains(member.id)) continue;
      usedIds.add(member.id);

      // Collect all spouses present in this generation's list.
      final spousesInGen = member.spouseIds
          .map((sid) => appState.findById(sid))
          .whereType<FamilyMember>()
          .where((s) => gen.any((m) => m.id == s.id) && !usedIds.contains(s.id))
          .toList();

      if (spousesInGen.isEmpty) {
        final children = _childrenForUnit(member, null);
        units.add(_FamilyUnit(
            primary: member, spouse: null,
            children: children, marriageIndex: 0));
      } else {
        for (int i = 0; i < spousesInGen.length; i++) {
          final spouse = spousesInGen[i];
          usedIds.add(spouse.id);
          final children = _childrenForUnit(member, spouse);
          // Find the actual index of this spouse in member's spouseIds
          // so the badge number matches the tree's numbering.
          final actualIndex = member.spouseIds.indexOf(spouse.id);
          units.add(_FamilyUnit(
            primary: member,
            spouse: spouse,
            children: children,
            marriageIndex: actualIndex >= 0 ? actualIndex : i,
          ));
        }
      }
    }

    return units;
  }

  /// Returns the children for a specific couple in the members list.
  List<FamilyMember> _childrenForUnit(
      FamilyMember member, FamilyMember? spouse) {
    return appState.members.where((m) {
      if (m.parentId == null) return false;
      if (m.parentId != member.id && m.parentId != (spouse?.id ?? ''))
        return false;
      if (spouse == null) {
        // Single parent — only include children not claimed by
        // any of this member's spouses via childrenIds.
        return !member.spouseIds.any((sid) {
          final s = appState.findById(sid);
          return s != null && s.childrenIds.contains(m.id);
        });
      }
      // Two parents — child must be claimed by this specific spouse
      // OR have the spouse as their direct parentId.
      if (m.parentId == spouse.id) return true;
      if (m.parentId != member.id) return false;
      // If spouse has child in their list, it's their shared child.
      if (spouse.childrenIds.contains(m.id)) return true;
      // Fallback: if member has no other spouses who claim this
      // child, assign to this marriage.
      return !member.spouseIds
          .where((sid) => sid != spouse.id)
          .any((sid) {
            final s = appState.findById(sid);
            return s != null && s.childrenIds.contains(m.id);
          });
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Members'),
        actions: [
          // Expand/collapse all family units at once
          IconButton(
            icon: Icon(_allExpanded
                ? Icons.unfold_less
                : Icons.unfold_more),
            tooltip: _allExpanded ? 'Collapse all' : 'Expand all',
            onPressed: _toggleAll,
          ),
          // Gender filter button — uses a bottom sheet instead of
          // PopupMenuButton because PopupMenuButton has a known Flutter
          // bug where onSelected is never called when the value is null
          // (which is what "All Members" needs to set).
          IconButton(
            icon: Icon(
              Icons.filter_list,
              // Tint the icon when a filter is active so the user
              // knows something is being filtered.
              color: _genderFilter != null
                  ? AppColors.accent
                  : Colors.white,
            ),
            tooltip: 'Filter by gender',
            onPressed: () {
              showModalBottomSheet(
                context: context,
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(20)),
                ),
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Filter Members',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      // Each option is a full-width tappable tile
                      // that sets the filter and closes the sheet.
                      _filterOption(ctx, null, 'All Members',
                          Icons.people),
                      _filterOption(ctx, Gender.male, 'Male Only',
                          Icons.male),
                      _filterOption(ctx, Gender.female, 'Female Only',
                          Icons.female),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: appState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(),
      floatingActionButton: FloatingActionButton(
        heroTag: 'members_fab',
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AddEditMemberScreen()),
          );
          // Refresh the list when returning from add/edit screen
          // in case a DOB or other field was changed.
          await appState.loadMembers();
        },
        child: const Icon(Icons.person_add),
      ),
    );
  }

  /// Builds one option row inside the filter bottom sheet.
  /// Tapping it sets [value] as the active gender filter and
  /// closes the sheet. A checkmark appears next to the currently
  /// active option so the user knows which filter is on.
  Widget _filterOption(
      BuildContext ctx, Gender? value, String label, IconData icon) {
    final isSelected = _genderFilter == value;
    final color = value == Gender.male
        ? AppColors.maleColor
        : value == Gender.female
            ? AppColors.femaleColor
            : AppColors.primary;

    return ListTile(
      leading: Icon(icon, color: isSelected ? color : AppColors.textSecondary),
      title: Text(
        label,
        style: TextStyle(
          color: isSelected ? color : AppColors.textPrimary,
          fontWeight:
              isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      trailing: isSelected
          ? Icon(Icons.check_circle, color: color)
          : null,
      onTap: () {
        // Set the new filter value and close the sheet.
        setState(() => _genderFilter = value);
        Navigator.pop(ctx);
      },
    );
  }

  Widget _buildBody() {
    final members = _filtered;
    if (members.isEmpty) return _emptyState();

    final generations = _buildGenerations();
    if (generations.isEmpty) return _emptyState();

    return ListView(
      padding: const EdgeInsets.only(bottom: 100, top: 8),
      children: [
        // Summary bar showing total count and active filter
        _buildSummaryBar(members.length),

        // One section per generation
        for (final gen in generations) ...[
          _GenerationHeader(
            number: gen.number,
            memberCount: gen.units
                .map((u) => 1 + (u.spouse != null ? 1 : 0))
                .fold(0, (a, b) => a + b),
          ),
          for (final unit in gen.units)
            _FamilyUnitCard(
              unit: unit,
              isExpanded: _expanded['${unit.primary.id}_${unit.spouse?.id ?? 'none'}'] ?? false,
              onToggle: () => setState(() {
                _expanded['${unit.primary.id}_${unit.spouse?.id ?? 'none'}'] =
                    !(_expanded['${unit.primary.id}_${unit.spouse?.id ?? 'none'}'] ?? false);
              }),
              onMemberTap: (m) async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => MemberProfileScreen(member: m)),
                );
                // Refresh in case the member was edited from the profile.
                await appState.loadMembers();
              },
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildSummaryBar(int total) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Text(
            '$total member${total != 1 ? 's' : ''}',
            style: const TextStyle(
                color: AppColors.textSecondary, fontSize: 13),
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
          const Text('No members yet',
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 16)),
          const SizedBox(height: 8),
          const Text('Tap + to add your first family member',
              style: TextStyle(
                  color: AppColors.textLight, fontSize: 13)),
        ],
      ),
    );
  }
}

// ─── Data models for the structured list ─────────────────────────────────────

/// Represents one generation (e.g. "Generation 1 — Grandparents")
/// containing one or more family units.
class _Generation {
  final int number;
  final List<_FamilyUnit> units;
  const _Generation({required this.number, required this.units});
}

/// Represents one family unit in the list: a couple (or single parent)
/// plus their children. The "primary" member is whoever the unit is
/// anchored to — the other spouse (if any) is stored separately.
/// Represents one family unit in the list: a couple (or single parent)
/// plus their children. marriageIndex tracks which marriage number
/// this is for the primary member (0 = first, 1 = second, etc.)
/// so the spouse card can show the right badge color and number.
class _FamilyUnit {
  final FamilyMember primary;
  final FamilyMember? spouse;
  final List<FamilyMember> children;
  final int marriageIndex; // 0-based index of this marriage
  const _FamilyUnit({
    required this.primary,
    this.spouse,
    this.children = const [],
    this.marriageIndex = 0,
  });
}

// ─── Widgets ──────────────────────────────────────────────────────────────────

/// Sticky-looking section header showing the generation number and
/// how many members are in it.
class _GenerationHeader extends StatelessWidget {
  final int number;
  final int memberCount;

  const _GenerationHeader({
    required this.number,
    required this.memberCount,
  });

  String get _label {
    switch (number) {
      case 1: return 'Generation 1 — Grandparents';
      case 2: return 'Generation 2 — Parents';
      case 3: return 'Generation 3 — Children';
      case 4: return 'Generation 4 — Grandchildren';
      default: return 'Generation $number';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Row(
        children: [
          // Colored accent bar on the left, matching the generation
          // number so each generation has a distinct visual identity.
          Container(
            width: 4, height: 20,
            decoration: BoxDecoration(
              color: _generationColor(number),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _generationColor(number),
                  letterSpacing: 0.3,
                )),
          ),
          // Badge showing the number of members in this generation.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _generationColor(number).withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$memberCount',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: _generationColor(number)),
            ),
          ),
        ],
      ),
    );
  }

  /// Returns a distinct color per generation so headers are
  /// immediately recognizable as you scroll down.
  Color _generationColor(int gen) {
    switch (gen) {
      case 1: return AppColors.primary;
      case 2: return AppColors.accent;
      case 3: return AppColors.maleColor;
      case 4: return AppColors.femaleColor;
      default: return AppColors.textSecondary;
    }
  }
}

/// A card representing one family unit (couple or single parent).
/// Shows both spouses side by side at the top, with an expand
/// button if they have children. When expanded, children are listed
/// below with a subtle left indent and a vertical connector line to
/// make the parent-child relationship visually clear.
class _FamilyUnitCard extends StatelessWidget {
  final _FamilyUnit unit;
  final bool isExpanded;
  final VoidCallback onToggle;
  final void Function(FamilyMember) onMemberTap;

  const _FamilyUnitCard({
    required this.unit,
    required this.isExpanded,
    required this.onToggle,
    required this.onMemberTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasChildren = unit.children.isNotEmpty;

    // Marriage color — gold for 1st, purple for 2nd, teal for 3rd, etc.
    // Only 2nd+ marriages get a colored indicator; first marriage uses
    // the default styling.
    final isSecondaryMarriage = unit.marriageIndex > 0;
    final marriageColor = isSecondaryMarriage
        ? kMarriageColors[unit.marriageIndex.clamp(0, kMarriageColors.length - 1)]
        : null;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            // Use marriage color for the card border on 2nd+ marriages.
            color: marriageColor?.withOpacity(0.5) ??
                (isExpanded
                    ? AppColors.primary.withOpacity(0.3)
                    : AppColors.divider),
            width: isSecondaryMarriage ? 1.5 : 1.0),
        boxShadow: [
          BoxShadow(
              color: (marriageColor ?? Colors.black).withOpacity(0.06),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        children: [
          // ── Couple row ──────────────────────────────────────────
          IntrinsicHeight(
            child: Row(
              children: [
                // Primary member
                Expanded(child: _memberTile(unit.primary)),
                // Spouse divider — colored by marriage index.
                if (unit.spouse != null) ...[
                  Container(
                    width: 1.5,
                    color: (marriageColor ?? AppColors.accent).withOpacity(0.5),
                  ),
                  // Spouse tile wrapped in Stack for the badge overlay.
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _memberTile(unit.spouse!),
                        // Badge in top-right corner for 2nd+ marriages.
                        if (isSecondaryMarriage)
                          Positioned(
                            top: -6,
                            right: -6,
                            child: Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: marriageColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: Colors.white, width: 1.5),
                                boxShadow: [BoxShadow(
                                    color: marriageColor!.withOpacity(0.4),
                                    blurRadius: 4)],
                              ),
                              child: Center(
                                child: Text(
                                  '${unit.marriageIndex + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (hasChildren)
                  GestureDetector(
                    onTap: onToggle,
                    child: Container(
                      width: 44,
                      color: Colors.transparent,
                      alignment: Alignment.center,
                      child: AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.keyboard_arrow_down,
                          color: marriageColor ?? AppColors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // ── Children section (only visible when expanded) ──────
          if (hasChildren && isExpanded) ...[
            Divider(
                height: 1,
                color: AppColors.primary.withOpacity(0.15)),
            // Children label
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Icon(Icons.subdirectory_arrow_right,
                      size: 14,
                      color: AppColors.primary.withOpacity(0.5)),
                  const SizedBox(width: 6),
                  Text(
                    'Children (${unit.children.length})',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.3),
                  ),
                ],
              ),
            ),
            // Each child shown as a compact indented row with a
            // vertical connector line on the left to visually link
            // them to the parents above.
            ...unit.children.map((child) => _childTile(child)),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }

  /// Builds a tappable tile for a parent/spouse inside the card.
  Widget _memberTile(FamilyMember member) {
    return InkWell(
      onTap: () => onMemberTap(member),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            MemberAvatar(member: member, radius: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    appState.displayName(member),
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    member.dateOfBirth != null
                    ? '${member.dateOfBirth!}  •  ${calculateAge(member.dateOfBirth) ?? ''}'
                    : 'Date of birth unknown',
                    style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds a compact, indented tile for a child inside the
  /// expanded section. The left border acts as a visual connector
  /// line linking the child back to the parents above.
  Widget _childTile(FamilyMember child) {
    return InkWell(
      onTap: () => onMemberTap(child),
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 16,
            top: 4, bottom: 4),
        child: Row(
          children: [
            // Vertical connector line + indent
            Container(
              width: 2,
              height: 36,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.2),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            MemberAvatar(member: child, radius: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(appState.displayName(child),
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary)),
                  Text(
                    child.dateOfBirth != null
                  ? '${child.dateOfBirth!}  •  ${calculateAge(child.dateOfBirth) ?? ''}'
                  : 'Date of birth unknown',
                    style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            GenderBadge(gender: child.gender),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right,
                color: AppColors.textLight, size: 18),
          ],
        ),
      ),
    );
  }
}
