import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';
import 'member_profile_screen.dart';
import 'add_edit_member_screen.dart';

enum LineageFilter { all, maleLineage, femaleLineage }

class TreeScreen extends StatefulWidget {
  const TreeScreen({super.key});
  @override
  State<TreeScreen> createState() => _TreeScreenState();
}

class _TreeScreenState extends State<TreeScreen> {
  LineageFilter get _defaultFilter {
    switch (appState.defaultTreeView) {
      case 'male': return LineageFilter.maleLineage;
      case 'female': return LineageFilter.femaleLineage;
      default: return LineageFilter.all;
    }
  }
  late LineageFilter _filter;
  final TransformationController _transformController = TransformationController();
  double _currentScale = 1.0;
  static const double _minScale = 0.1;
  static const double _maxScale = 3.0;
  static const double _scaleStep = 0.2;

  @override
  void initState() {
    super.initState();
    _filter = _defaultFilter;
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  List<FamilyMember> get _filteredMembers {
    if (_filter == LineageFilter.all) return DummyData.members;
    if (_filter == LineageFilter.maleLineage) {
      return DummyData.members.where((m) => m.gender == Gender.male).toList();
    }
    return DummyData.members.where((m) => m.gender == Gender.female).toList();
  }

  void _zoomIn() {
    final s = (_currentScale + _scaleStep).clamp(_minScale, _maxScale);
    _transformController.value = Matrix4.identity()..scale(s);
    setState(() => _currentScale = s);
  }

  void _zoomOut() {
    final s = (_currentScale - _scaleStep).clamp(_minScale, _maxScale);
    _transformController.value = Matrix4.identity()..scale(s);
    setState(() => _currentScale = s);
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
    setState(() => _currentScale = 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F0E8),
      appBar: AppBar(
        title: const Text('Family Tree'),
        actions: [
          IconButton(icon: const Icon(Icons.filter_list), onPressed: _showFilterSheet),
          IconButton(
            icon: const Icon(Icons.compare_arrows),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const RelationshipFinderScreen())),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterChips(),
          Expanded(
            child: Stack(
              children: [
                // Tree — FittedBox auto-scales to fit, InteractiveViewer allows pan/zoom
                LayoutBuilder(
                  builder: (context, constraints) {
                    final treeWidget = FamilyTreeWidget(
                      members: _filteredMembers,
                      onMemberTap: (m) => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => MemberProfileScreen(member: m)),
                      ),
                      onAddRelative: (m, rel) => _showAddRelativeSheet(m, rel),
                      onRemoveMember: (m) => _confirmRemove(m),
                    );
                    return InteractiveViewer(
                      transformationController: _transformController,
                      boundaryMargin: const EdgeInsets.all(500),
                      minScale: _minScale,
                      maxScale: _maxScale,
                      constrained: false,
                      onInteractionEnd: (_) {
                        setState(() {
                          _currentScale = _transformController.value.getMaxScaleOnAxis();
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: treeWidget,
                      ),
                    );
                  },
                ),

                // Zoom controls
                Positioned(
                  right: 16,
                  bottom: 110,
                  child: Column(
                    children: [
                      _zoomButton(Icons.add, _zoomIn, enabled: _currentScale < _maxScale),
                      const SizedBox(height: 6),
                      _zoomButton(Icons.remove, _zoomOut, enabled: _currentScale > _minScale),
                      const SizedBox(height: 6),
                      _zoomButton(Icons.fit_screen, _resetZoom, enabled: true),
                    ],
                  ),
                ),

                // Legend
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: _buildLegend(),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddEditMemberScreen()),
        ),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Member'),
      ),
    );
  }

  Widget _zoomButton(IconData icon, VoidCallback onTap, {required bool enabled}) {
    return Material(
      color: enabled ? Colors.white : Colors.white60,
      elevation: enabled ? 3 : 0,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 20,
              color: enabled ? AppColors.primary : AppColors.textLight),
        ),
      ),
    );
  }

  Widget _buildLegend() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _legendItem(AppColors.maleColor, 'Male'),
          const SizedBox(height: 4),
          _legendItem(AppColors.femaleColor, 'Female'),
          const SizedBox(height: 4),
          Row(children: [
            Container(width: 24, height: 2, color: AppColors.primary.withOpacity(0.6)),
            const SizedBox(width: 6),
            const Text('Parent-Child', style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Container(width: 8, height: 2, color: AppColors.accent),
            Container(width: 4, height: 0),
            Container(width: 8, height: 2, color: AppColors.accent),
            const SizedBox(width: 6),
            const Text('Spouse', style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
          ]),
        ],
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      children: [
        Container(width: 12, height: 12,
            decoration: BoxDecoration(
                color: color.withOpacity(0.2), shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.5))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }

  Widget _buildFilterChips() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Text('View:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(width: 10),
          _filterChip('All', LineageFilter.all, Icons.account_tree),
          const SizedBox(width: 8),
          _filterChip('Male', LineageFilter.maleLineage, Icons.male),
          const SizedBox(width: 8),
          _filterChip('Female', LineageFilter.femaleLineage, Icons.female),
        ],
      ),
    );
  }

  Widget _filterChip(String label, LineageFilter value, IconData icon) {
    final selected = _filter == value;
    final chipColor = value == LineageFilter.maleLineage
        ? AppColors.maleColor
        : value == LineageFilter.femaleLineage
            ? AppColors.femaleColor
            : AppColors.primary;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? chipColor : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? chipColor : AppColors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? Colors.white : chipColor),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                color: selected ? Colors.white : chipColor)),
          ],
        ),
      ),
    );
  }

  void _confirmRemove(FamilyMember member) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Member?'),
        content: Text(
            'Are you sure you want to remove ${member.name} from the family tree?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${member.name} removed'),
                  backgroundColor: AppColors.error,
                ),
              );
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showAddRelativeSheet(FamilyMember member, String rel) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              MemberAvatar(member: member),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Add relative to', style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary)),
                Text(member.name, style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
              ]),
            ]),
            const SizedBox(height: 20),
            _addRelOption(ctx, Icons.arrow_upward, 'Add Parent',
                'Add a parent above ${member.name}', AppColors.primary),
            const SizedBox(height: 10),
            _addRelOption(ctx, Icons.favorite_outline, 'Add Spouse',
                'Add a spouse next to ${member.name}', AppColors.accent),
            const SizedBox(height: 10),
            _addRelOption(ctx, Icons.arrow_downward, 'Add Child',
                'Add a child below ${member.name}', AppColors.primaryLight),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _addRelOption(BuildContext ctx, IconData icon, String title,
      String subtitle, Color color) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddEditMemberScreen()));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(title, style: TextStyle(
                fontWeight: FontWeight.w600, color: color)),
            Text(subtitle, style: const TextStyle(
                fontSize: 12, color: AppColors.textSecondary)),
          ])),
          Icon(Icons.chevron_right, color: color.withOpacity(0.5)),
        ]),
      ),
    );
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Lineage Filter', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 16),
            _filterOption(ctx, 'Complete Family Tree', 'Show all members',
                Icons.account_tree, LineageFilter.all, AppColors.primary),
            const SizedBox(height: 12),
            _filterOption(ctx, 'Male Lineage', 'Show only male members',
                Icons.male, LineageFilter.maleLineage, AppColors.maleColor),
            const SizedBox(height: 12),
            _filterOption(ctx, 'Female Lineage', 'Show only female members',
                Icons.female, LineageFilter.femaleLineage, AppColors.femaleColor),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _filterOption(BuildContext ctx, String title, String subtitle,
      IconData icon, LineageFilter value, Color color) {
    final selected = _filter == value;
    return GestureDetector(
      onTap: () { setState(() => _filter = value); Navigator.pop(ctx); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? color : AppColors.divider,
              width: selected ? 2 : 1),
        ),
        child: Row(
          children: [
            Container(padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, color: color, size: 20)),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w600,
                  color: selected ? color : AppColors.textPrimary)),
              Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ])),
            if (selected) Icon(Icons.check_circle, color: color, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─── Constants ────────────────────────────────────────────────────────────────
const double kNodeW = 140.0;
const double kNodeWWithButtons = kNodeW + 40.0; // node + buttons
const double kNodeH = 120.0;
const double kHGap = 90.0;
const double kVGap = 120.0;
const double kSpouseGap = 30.0;

// ─── Tree Layout ──────────────────────────────────────────────────────────────
class _NodeInfo {
  final FamilyMember member;
  Offset position;
  _NodeInfo(this.member, this.position);
}

class FamilyTreeWidget extends StatelessWidget {
  final List<FamilyMember> members;
  final void Function(FamilyMember) onMemberTap;
  final void Function(FamilyMember, String) onAddRelative;
  final void Function(FamilyMember) onRemoveMember;

  const FamilyTreeWidget({super.key, required this.members,
      required this.onMemberTap, required this.onAddRelative,
      required this.onRemoveMember});

  Map<String, _NodeInfo> _computeLayout() {
    final memberMap = {for (var m in members) m.id: m};
    final Map<String, _NodeInfo> nodes = {};
    final roots = members.where((m) =>
        m.parentId == null || !memberMap.containsKey(m.parentId)).toList();
    final rootIds = roots.map((m) => m.id).toSet();
    _layoutFamily(roots, memberMap, nodes, rootIds, 0, 0);
    return nodes;
  }

  double _layoutFamily(List<FamilyMember> gen, Map<String, FamilyMember> memberMap,
      Map<String, _NodeInfo> nodes, Set<String> placed, int depth, double startX) {
    double currentX = startX;
    for (final member in gen) {
      if (nodes.containsKey(member.id)) continue;
      final spouse = member.spouseId != null && memberMap.containsKey(member.spouseId)
          ? memberMap[member.spouseId!] : null;
      if (spouse != null && nodes.containsKey(spouse.id)) continue;

      final children = members.where((m) {
        if (m.parentId == null) return false;
        return m.parentId == member.id || (spouse != null && m.parentId == spouse.id);
      }).toList();

      final hasSpouse = spouse != null && !nodes.containsKey(spouse.id);
      final coupleW = hasSpouse ? kNodeWWithButtons * 2 + kSpouseGap : kNodeWWithButtons;
      final childrenW = children.isNotEmpty
          ? children.length * kNodeWWithButtons + (children.length - 1) * kHGap : 0.0;
      final subtreeW = [coupleW, childrenW].reduce((a, b) => a > b ? a : b);
      final centerX = currentX + subtreeW / 2;
      final y = depth * (kNodeH + kVGap);

      nodes[member.id] = _NodeInfo(member,
          Offset(centerX - (hasSpouse ? (kNodeW / 2 + kSpouseGap / 2) : 0), y));
      if (hasSpouse) {
        nodes[spouse.id] = _NodeInfo(spouse,
            Offset(centerX + kNodeW / 2 + kSpouseGap / 2, y));
      }

      if (children.isNotEmpty) {
        final cW = children.length * kNodeW + (children.length - 1) * kHGap;
        _layoutFamily(children, memberMap, nodes, {}, depth + 1,
            currentX + (subtreeW - cW) / 2);
      }
      currentX += subtreeW + kHGap;
    }
    return currentX;
  }

  @override
  Widget build(BuildContext context) {
    final nodes = _computeLayout();
    if (nodes.isEmpty) return const Center(child: Text('No members'));

    // Shift all nodes down/right so nothing is clipped
    const double padding = kNodeH;
    double maxX = 0, maxY = 0;
    for (final n in nodes.values) {
      final px = n.position.dx + padding;
      final py = n.position.dy + padding;
      n.position = Offset(px, py);
      if (px + kNodeW > maxX) maxX = px + kNodeW;
      if (py + kNodeH > maxY) maxY = py + kNodeH;
    }

    final w = maxX + kNodeW;
    final h = maxY + kNodeH;

    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        children: [
          CustomPaint(
            size: Size(w, h),
            painter: _TreePainter(nodes: nodes, members: members),
          ),
          ...nodes.values.map((n) => Positioned(
            left: n.position.dx - kNodeW / 2,
            top: n.position.dy - kNodeH / 2,
            width: kNodeW + 36,
            height: kNodeH,
            child: _MemberNode(
              member: n.member,
              onTap: () => onMemberTap(n.member),
              onAdd: (rel) => onAddRelative(n.member, rel),
              onRemove: () => onRemoveMember(n.member),
            ),
          )),
        ],
      ),
    );
  }

}

class _TreePainter extends CustomPainter {
  final Map<String, _NodeInfo> nodes;
  final List<FamilyMember> members;

  _TreePainter({required this.nodes, required this.members});

  @override
  void paint(Canvas canvas, Size size) {
    final parentPaint = Paint()
      ..color = AppColors.primary.withOpacity(0.55)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final spousePaint = Paint()
      ..color = AppColors.accent.withOpacity(0.7)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()..color = AppColors.accent..style = PaintingStyle.fill;

    for (final member in members) {
      if (!nodes.containsKey(member.id)) continue;
      final mn = nodes[member.id]!;

      for (final childId in member.childrenIds) {
        if (!nodes.containsKey(childId)) continue;
        final cn = nodes[childId]!;
        final pB = Offset(mn.position.dx, mn.position.dy + kNodeH / 2);
        final cT = Offset(cn.position.dx, cn.position.dy - kNodeH / 2);
        final midY = pB.dy + kVGap / 2;
        final path = Path()
          ..moveTo(pB.dx, pB.dy)
          ..lineTo(pB.dx, midY)
          ..lineTo(cT.dx, midY)
          ..lineTo(cT.dx, cT.dy);
        canvas.drawPath(path, parentPaint);
      }

      if (member.spouseId != null && nodes.containsKey(member.spouseId)) {
        final sn = nodes[member.spouseId!]!;
        if (mn.position.dx < sn.position.dx) {
          final x1 = mn.position.dx + kNodeW / 2;
          final x2 = sn.position.dx - kNodeW / 2;
          final y = mn.position.dy;
          _drawDashed(canvas, Offset(x1, y), Offset(x2, y), spousePaint);
          final mid = (x1 + x2) / 2;
          canvas.drawCircle(Offset(mid, y), 5, dotPaint);
          canvas.drawCircle(Offset(mid, y), 2.5,
              Paint()..color = Colors.white..style = PaintingStyle.fill);
        }
      }
    }
  }

  void _drawDashed(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dw = 8.0, ds = 5.0;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final dist = (b - a).distance;
    double d = 0;
    while (d < dist) {
      final t1 = d / dist;
      final t2 = ((d + dw) / dist).clamp(0.0, 1.0);
      canvas.drawLine(Offset(a.dx + dx * t1, a.dy + dy * t1),
          Offset(a.dx + dx * t2, a.dy + dy * t2), paint);
      d += dw + ds;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _MemberNode extends StatelessWidget {
  final FamilyMember member;
  final VoidCallback onTap;
  final void Function(String) onAdd;
  final VoidCallback onRemove;
  const _MemberNode({required this.member, required this.onTap,
      required this.onAdd, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final isMale = member.gender == Gender.male;
    final color = isMale ? AppColors.maleColor : AppColors.femaleColor;
    final bg = isMale ? const Color(0xFFE8F0FA) : const Color(0xFFFAE8F0);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Node card
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: kNodeW,
            height: kNodeH,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color, width: 2),
              boxShadow: [BoxShadow(color: color.withOpacity(0.25), blurRadius: 6, offset: const Offset(0, 3))],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: color.withOpacity(0.2),
                  child: Text(member.initials,
                      style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(member.name.split(' ').first,
                      textAlign: TextAlign.center, maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
                ),
                if (member.name.split(' ').length > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(member.name.split(' ').last,
                        textAlign: TextAlign.center, maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ),
                const SizedBox(height: 2),
                Icon(isMale ? Icons.male : Icons.female, size: 13, color: color.withOpacity(0.6)),
              ],
            ),
          ),
        ),
        // Action buttons column
        const SizedBox(width: 4),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _actionBtn(Icons.add, AppColors.accent, () => onAdd('relative')),
            const SizedBox(height: 6),
            _actionBtn(Icons.remove, AppColors.error, onRemove),
          ],
        ),
      ],
    );
  }

  Widget _actionBtn(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [BoxShadow(color: color.withOpacity(0.4), blurRadius: 4)],
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    );
  }
}

// ─── Relationship Finder ──────────────────────────────────────────────────────
class RelationshipFinderScreen extends StatefulWidget {
  const RelationshipFinderScreen({super.key});
  @override
  State<RelationshipFinderScreen> createState() => _RelationshipFinderScreenState();
}

class _RelationshipFinderScreenState extends State<RelationshipFinderScreen> {
  FamilyMember? _person1;
  FamilyMember? _person2;
  String? _result;

  void _findRelationship() {
    if (_person1 == null || _person2 == null) return;
    setState(() => _result = _compute(_person1!, _person2!));
  }

  String _compute(FamilyMember a, FamilyMember b) {
    if (a.spouseId == b.id || b.spouseId == a.id) return 'Spouses';
    if (a.childrenIds.contains(b.id)) return '${a.name} is a parent of ${b.name}';
    if (b.childrenIds.contains(a.id)) return '${b.name} is a parent of ${a.name}';
    if (a.parentId == b.parentId && a.parentId != null) return 'Siblings';
    if (a.parentId != null) {
      final p = DummyData.findById(a.parentId!);
      if (p != null && b.childrenIds.contains(p.id)) return 'Grandchild / Grandparent';
    }
    return 'Extended family members';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Relationship Finder')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.accent.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.accent.withOpacity(0.3)),
              ),
              child: const Row(children: [
                Icon(Icons.info_outline, color: AppColors.accent, size: 20),
                SizedBox(width: 10),
                Expanded(child: Text('Select two members to find their relationship.',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary))),
              ]),
            ),
            const SizedBox(height: 24),
            Text('First Person', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 10),
            _selector(_person1, (m) => setState(() { _person1 = m; _result = null; })),
            const SizedBox(height: 20),
            Center(child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.primary.withOpacity(0.1), shape: BoxShape.circle),
              child: const Icon(Icons.compare_arrows, color: AppColors.primary, size: 28),
            )),
            const SizedBox(height: 20),
            Text('Second Person', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 10),
            _selector(_person2, (m) => setState(() { _person2 = m; _result = null; })),
            const SizedBox(height: 30),
            SizedBox(width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (_person1 != null && _person2 != null) ? _findRelationship : null,
                icon: const Icon(Icons.search),
                label: const Text('Find Relationship'),
              ),
            ),
            if (_result != null) ...[
              const SizedBox(height: 24),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primary.withOpacity(0.2)),
                ),
                child: Column(children: [
                  const Icon(Icons.account_tree, color: AppColors.primary, size: 32),
                  const SizedBox(height: 12),
                  const Text('Relationship',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text(_result!, textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18,
                          fontWeight: FontWeight.bold, color: AppColors.primary)),
                ]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _selector(FamilyMember? sel, Function(FamilyMember) onSelect) {
    return GestureDetector(
      onTap: () async {
        final r = await showDialog<FamilyMember>(context: context,
            builder: (ctx) => _PickerDialog(excludeId: sel?.id));
        if (r != null) onSelect(r);
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel != null ? AppColors.primary : AppColors.divider,
              width: sel != null ? 2 : 1),
        ),
        child: sel != null
            ? Row(children: [
                MemberAvatar(member: sel, radius: 22), const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sel.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  Text(sel.gender == Gender.male ? 'Male' : 'Female',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                ])),
                const Icon(Icons.edit_outlined, color: AppColors.textLight, size: 18),
              ])
            : const Row(children: [
                Icon(Icons.person_search_outlined, color: AppColors.textLight),
                SizedBox(width: 10),
                Text('Tap to select a family member',
                    style: TextStyle(color: AppColors.textLight)),
              ]),
      ),
    );
  }
}

class _PickerDialog extends StatelessWidget {
  final String? excludeId;
  const _PickerDialog({this.excludeId});
  @override
  Widget build(BuildContext context) {
    final members = DummyData.members.where((m) => m.id != excludeId).toList();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(16),
            child: Text('Select Family Member',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        const Divider(height: 1),
        SizedBox(height: 350,
          child: ListView.builder(
            itemCount: members.length,
            itemBuilder: (_, i) => ListTile(
              leading: MemberAvatar(member: members[i]),
              title: Text(members[i].name),
              onTap: () => Navigator.pop(context, members[i]),
            ),
          ),
        ),
      ]),
    );
  }
}
