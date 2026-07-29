import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';
import '../app_state.dart';
import '../widgets/member_widgets.dart';
import '../utils/age_utils.dart';
import 'member_profile_screen.dart';
import 'add_edit_member_screen.dart';

// ─── Filter enum ─────────────────────────────────────────────────────────────

enum LineageFilter { all, maleLineage, femaleLineage }

// ─── Layout constants ─────────────────────────────────────────────────────────

const double kNodeW       = 140.0;  // node card width
const double kNodeH       = 130.0;  // node card height (taller for marriage label)
const double kHGap        = 60.0;   // horizontal gap between siblings / couples
const double kVGap        = 130.0;  // vertical gap between generations
const double kSpouseGap   = 50.0;   // gap between member and spouse nodes — wide enough for +/- buttons
const double kBtnW        = 40.0;   // width of the +/- button column
const double kNodeTotal   = kNodeW + kBtnW; // effective width including buttons

/// Colors per marriage index (0 = gold/1st, 1 = purple/2nd, etc.)
const List<Color> kMarriageColors = [
  Color(0xFFB8860B), // gold — 1st
  Color(0xFF7B2D8B), // purple — 2nd
  Color(0xFF1A7A6E), // teal — 3rd
  Color(0xFFB85C00), // orange — 4th
  Color(0xFF1A3F8B), // blue — 5th
];

Color marriageColor(int i) =>
    kMarriageColors[i.clamp(0, kMarriageColors.length - 1)];

String marriageOrdinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1: return '${n}st';
    case 2: return '${n}nd';
    case 3: return '${n}rd';
    default: return '${n}th';
  }
}

// ─── Tree Screen ─────────────────────────────────────────────────────────────

class TreeScreen extends StatefulWidget {
  const TreeScreen({super.key});
  @override
  State<TreeScreen> createState() => _TreeScreenState();
}

class _TreeScreenState extends State<TreeScreen> {
  LineageFilter _filter = LineageFilter.all;
  final TransformationController _transformController = TransformationController();
  double _currentScale = 1.0;
  BoxConstraints? _lastConstraints;
  bool _hasAutoFitted = false;
  double _treeCanvasW = 0;
  double _treeCanvasH = 0;
  static const double _minScale = 0.1;
  static const double _maxScale = 3.0;
  static const double _scaleStep = 0.2;

  @override
  void initState() {
    super.initState();
    // Register tree capture callback for PDF export.
    appState.captureTreeImage = captureTreeImage;
    appState.captureAllFilteredTrees = captureAllFilteredTrees;
    _filter = _defaultFilter;
    appState.addListener(_onStateChange);
    // Start at a small scale so the tree doesn't flash zoomed-in.
    // _fitToScreen will correct this to the exact fit after layout.
    _currentScale = 0.4;
    _transformController.value = Matrix4.identity()..scale(0.4);
  }

  @override
  void dispose() {
    appState.removeListener(_onStateChange);
    _transformController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // Tracks the last known defaultTreeView so we can detect when
  // the user changes it in Settings and apply it to the tree.
  String _lastDefaultTreeView = appState.defaultTreeView;

  int _lastMemberCount = 0;

  // Search state
  bool _searchActive = false;
  String _searchQuery = '';
  String? _focusedMemberId; // highlighted member
  final TextEditingController _searchController = TextEditingController();

  void _onStateChange() {
    if (appState.defaultTreeView != _lastDefaultTreeView) {
      _lastDefaultTreeView = appState.defaultTreeView;
      _filter = _defaultFilter;
      _hasAutoFitted = false;
    }
    // Update canvas size when members are added/removed so fit-to-screen
    // always shows the full current tree.
    if (appState.members.length != _lastMemberCount) {
      _lastMemberCount = appState.members.length;
      _treeCanvasW = 0; // Force recalculation on next build.
      _treeCanvasH = 0;
    }
    setState(() {});
  }

  LineageFilter get _defaultFilter {
    switch (appState.defaultTreeView) {
      case 'male': return LineageFilter.maleLineage;
      case 'female': return LineageFilter.femaleLineage;
      default: return LineageFilter.all;
    }
  }

  List<FamilyMember> get _filteredMembers {
    if (_filter == LineageFilter.all) return appState.members;
    final targetGender = _filter == LineageFilter.maleLineage
        ? Gender.male
        : Gender.female;
    final oppositeGender = targetGender == Gender.male
        ? Gender.female
        : Gender.male;

    final all = appState.members;
    final allMap = {for (final m in all) m.id: m};
    final primaryIds = all
        .where((m) => m.gender == targetGender)
        .map((m) => m.id)
        .toSet();

    // Build remapping: for each target-gender member whose parentId
    // points to a filtered-out member, find the nearest same-gender ancestor.
    final remappedParents = <String, String>{}; // memberId → new parentId

    // Case 2 only: remap target-gender members whose parentId is filtered out.
    // (Case 1 — in-law remapping — removed because it incorrectly connects
    // spouses of filtered-out children as if they were grandchildren.)
    for (final member in all.where((m) => m.gender == targetGender)) {
      if (member.parentId == null) continue;
      if (primaryIds.contains(member.parentId)) continue;
      // parentId is filtered out — find the best replacement.
      final filteredParent = allMap[member.parentId];
      if (filteredParent == null) continue;
      // Option A: use filtered parent's spouse who is in the target gender.
      String? bestParent;
      for (final sid in filteredParent.spouseIds) {
        if (primaryIds.contains(sid)) { bestParent = sid; break; }
      }
      // Option B: walk up to grandparent who is in target gender.
      if (bestParent == null) {
        String? gpId = filteredParent.parentId;
        while (gpId != null) {
          if (primaryIds.contains(gpId)) { bestParent = gpId; break; }
          final gp = allMap[gpId];
          if (gp == null) break;
          for (final sid in gp.spouseIds) {
            if (primaryIds.contains(sid)) { bestParent = sid; break; }
          }
          gpId = gp.parentId;
        }
      }
      if (bestParent != null) {
        remappedParents[member.id] = bestParent;
      }
    }

    // Apply remapping and rebuild childrenIds.
    return all.where((m) => m.gender == targetGender).map((m) {
      final newParentId = remappedParents.containsKey(m.id)
          ? remappedParents[m.id]
          : (m.parentId != null && primaryIds.contains(m.parentId)
              ? m.parentId
              : null);

      final newChildIds = [
        // Direct children already in filter.
        ...m.childrenIds.where((id) => primaryIds.contains(id)),
        // In-laws remapped to this member.
        ...remappedParents.entries
            .where((e) => e.value == m.id)
            .map((e) => e.key)
            .where((id) => primaryIds.contains(id)),
      ].toSet().toList(); // deduplicate

      return m.copyWith(parentId: newParentId, childrenIds: newChildIds);
    }).toList();
  }

  /// Zooms around the current viewport center so the view doesn't
  /// jump to the top-left corner. The trick is to:
  /// 1. Get the current translation (pan) from the matrix
  /// 2. Calculate the viewport center in scene coordinates
  /// 3. Build a new matrix that scales around that center point
  void _zoomAroundCenter(double newScale) {
    final matrix = _transformController.value;
    final oldScale = matrix.getMaxScaleOnAxis();

    // Current translation tells us where the scene origin is on screen.
    final tx = matrix.entry(0, 3);
    final ty = matrix.entry(1, 3);

    // Viewport size — we zoom around its center.
    final viewportW = MediaQuery.of(context).size.width;
    final viewportH = MediaQuery.of(context).size.height;
    final focalX = viewportW / 2;
    final focalY = viewportH / 2;

    // Scale ratio between new and old scale.
    final ratio = newScale / oldScale;

    // Adjust translation so the focal point stays fixed on screen.
    final newTx = focalX - ratio * (focalX - tx);
    final newTy = focalY - ratio * (focalY - ty);

    final newMatrix = Matrix4.identity()
      ..translate(newTx, newTy)
      ..scale(newScale);

    _transformController.value = newMatrix;
    setState(() => _currentScale = newScale);
  }

  /// Fits the entire tree to the screen using the actual tree canvas size.
  /// Captures the family tree as PNG bytes for PDF export.
  Future<Uint8List?> captureTreeImage() async {
    return _renderTreeOffscreen(_filteredMembers);
  }

  /// Renders FamilyTreeWidget offscreen at a fixed size and returns PNG bytes.
  static Future<Uint8List?> _renderTreeOffscreen(
      List<FamilyMember> members) async {
    if (members.isEmpty) return null;
    try {
      const width = 1800.0;
      const height = 1200.0;
      const pixelRatio = 2.0;

      final repaintBoundary = RenderRepaintBoundary();
      final renderView = RenderView(
        view: WidgetsBinding.instance.renderView.flutterView,
        child: RenderPositionedBox(
          alignment: Alignment.topLeft,
          child: repaintBoundary,
        ),
        configuration: ViewConfiguration(
          logicalConstraints: BoxConstraints.tight(
              const Size(width, height)),
          devicePixelRatio: pixelRatio,
        ),
      );

      final pipelineOwner = PipelineOwner();
      pipelineOwner.rootNode = renderView;
      renderView.prepareInitialFrame();

      final buildOwner = BuildOwner(focusManager: FocusManager());
      final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
        container: repaintBoundary,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(width, height)),
            child: Container(
              width: width,
              height: height,
              color: const Color(0xFFF5F0E8),
              child: FamilyTreeWidget(
                members: members,
                screenWidth: width,
                focusedMemberId: null,
                onSizeCalculated: (_, __) {},
                onNodesBuilt: (_) {},
                onMemberTap: (_) {},
                onAddRelative: (_, __) {},
                onRemoveMember: (_) {},
              ),
            ),
          ),
        ),
      ).attachToRenderTree(buildOwner);

      buildOwner.buildScope(rootElement);
      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      final image = await repaintBoundary.toImage(pixelRatio: pixelRatio);
      debugPrint('OFFSCREEN: ${image.width}x${image.height}');
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('OFFSCREEN ERROR: $e');
      return null;
    }
  }

  Future<Map<String, Uint8List?>> captureAllFilteredTrees() async {
    final memberMap = {for (final m in appState.members) m.id: m};
    return {
      'all': await _renderTreeOffscreen(appState.members),
      'male': await _renderTreeOffscreen(
          _applyFilter(appState.members, memberMap, LineageFilter.maleLineage)),
      'female': await _renderTreeOffscreen(
          _applyFilter(appState.members, memberMap, LineageFilter.femaleLineage)),
    };
  }

  /// Apply a filter to members list — extracted for offscreen use.
  List<FamilyMember> _applyFilter(
      List<FamilyMember> all,
      Map<String, FamilyMember> allMap,
      LineageFilter filter) {
    if (filter == LineageFilter.all) return all;
    // Reuse existing _filteredMembers logic by temporarily setting filter.
    final saved = _filter;
    // ignore: invalid_use_of_protected_member
    _filter = filter;
    final result = _filteredMembers;
    _filter = saved;
    return result;
  }

  void _fitToScreen(BoxConstraints? constraints) {
    if (constraints == null) return;
    if (_filteredMembers.isEmpty) return;
    if (_treeCanvasW <= 0 || _treeCanvasH <= 0) return;

    final viewW = constraints.maxWidth;
    final viewH = constraints.maxHeight;

    // The tree canvas already includes pad=50 internally.
    // The Padding(all:60) wrapper adds another 120 to each dimension.
    const wrapperPad = 60.0;
    final totalW = _treeCanvasW + wrapperPad * 2;
    final totalH = _treeCanvasH + wrapperPad * 2;

    final scaleX = viewW / totalW;
    final scaleY = viewH / totalH;
    final scale = ((scaleX < scaleY ? scaleX : scaleY) * 1.2)
        .clamp(_minScale, _maxScale);

    final scaledW = totalW * scale;
    final scaledH = totalH * scale;
    final tx = (viewW - scaledW) / 2;
    final ty = (viewH - scaledH) / 2;

    _transformController.value = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(scale);
    setState(() => _currentScale = scale);
  }

  void _resetZoom() => _fitToScreen(_lastConstraints);

  void _zoomIn() {
    final s = (_currentScale + _scaleStep).clamp(_minScale, _maxScale);
    _zoomAroundCenter(s);
  }

  void _zoomOut() {
    final s = (_currentScale - _scaleStep).clamp(_minScale, _maxScale);
    _zoomAroundCenter(s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F0E8),
      appBar: AppBar(
        title: const Text('Family Tree'),
        actions: [
          IconButton(
            icon: Icon(_searchActive ? Icons.search_off : Icons.search),
            onPressed: () => setState(() {
              _searchActive = !_searchActive;
              if (!_searchActive) {
                _searchQuery = '';
                _searchController.clear();
                _focusedMemberId = null;
              }
            }),
          ),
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
          if (_searchActive) _buildSearchBar(),
          Expanded(
            child: _filteredMembers.isEmpty
                ? _buildEmptyState()
                : Stack(
              children: [
                LayoutBuilder(builder: (context, constraints) {
                  _lastConstraints = constraints;
                  return InteractiveViewer(
                    transformationController: _transformController,
                    boundaryMargin: EdgeInsets.all(
                        constraints.maxWidth + constraints.maxHeight),
                    minScale: _minScale,
                    maxScale: _maxScale,
                    constrained: false,
                    onInteractionUpdate: (_) => setState(() {
                      _currentScale = _transformController.value.getMaxScaleOnAxis();
                    }),
                    onInteractionEnd: (_) => setState(() {
                      _currentScale = _transformController.value.getMaxScaleOnAxis();
                    }),
                    child: Padding(
                        padding: const EdgeInsets.all(60),
                        child: FamilyTreeWidget(
                          members: _filteredMembers,
                          screenWidth: constraints.maxWidth,
                          focusedMemberId: _focusedMemberId,
                          onSizeCalculated: (w, h) {
                            _treeCanvasW = w;
                            _treeCanvasH = h;
                            if (!_hasAutoFitted) {
                              _hasAutoFitted = true;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                _fitToScreen(constraints);
                              });
                            }
                          },
                          onNodesBuilt: (positions) {
                            _lastNodePositions = positions;
                          },
                          onMemberTap: (m) => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => MemberProfileScreen(member: m))),
                          onAddRelative: (m, rel) => _showAddRelativeSheet(m, rel),
                          onRemoveMember: (m) => _confirmRemove(m),
                        ),
                      ),
                  );
                }),
                Positioned(
                  right: 16, bottom: 110,
                  child: Column(
                    children: [
                      _zoomBtn(Icons.add, _zoomIn, _currentScale < _maxScale),
                      const SizedBox(height: 6),
                      _zoomBtn(Icons.remove, _zoomOut, _currentScale > _minScale),
                      const SizedBox(height: 6),
                      _zoomBtn(Icons.fit_screen, _resetZoom, true),
                    ],
                  ),
                ),
                Positioned(
                  right: 16, bottom: 80,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                        color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                    child: Text('${(_currentScale * 100).round()}%',
                        style: const TextStyle(color: Colors.white, fontSize: 11)),
                  ),
                ),
                Positioned(left: 12, bottom: 12, child: _buildLegend()),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'tree_fab',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AddEditMemberScreen())),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Member'),
      ),
    );
  }

  Widget _buildSearchBar() {
    final query = _searchQuery.toLowerCase().trim();
    final results = query.isEmpty
        ? <FamilyMember>[]
        : appState.members
            .where((m) =>
                m.name.toLowerCase().contains(query) ||
                m.nameAr.toLowerCase().contains(query))
            .toList();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _searchController,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Search members...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => setState(() {
                        _searchQuery = '';
                        _searchController.clear();
                        _focusedMemberId = null;
                      }),
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFFF5F0E8),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          if (results.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 160),
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2))
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: results.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, indent: 48),
                itemBuilder: (ctx, i) {
                  final m = results[i];
                  final isMale = m.gender == Gender.male;
                  final age = m.dateOfBirth != null
                      ? calculateAge(m.dateOfBirth!)
                      : null;
                  final parent = m.parentId != null
                      ? appState.findById(m.parentId!)
                      : null;
                  final subtitleParts = <String>[
                    isMale ? 'Male' : 'Female',
                    if (age != null) age,
                    if (parent != null) 'Child of ${parent.name}',
                  ];
                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: (isMale
                              ? AppColors.maleColor
                              : AppColors.femaleColor)
                          .withOpacity(0.15),
                      child: Text(m.name[0].toUpperCase(),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isMale
                                  ? AppColors.maleColor
                                  : AppColors.femaleColor)),
                    ),
                    title: Text(m.name,
                        style: const TextStyle(fontSize: 14)),
                    subtitle: Text(subtitleParts.join(' · '),
                        style: const TextStyle(fontSize: 11)),
                    onTap: () => _focusOnMember(m),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Pan and zoom the tree to center on the given member,
  /// then highlight it briefly.
  void _focusOnMember(FamilyMember member) {
    setState(() {
      _focusedMemberId = member.id;
      _searchActive = false;
      _searchQuery = '';
      _searchController.clear();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_lastConstraints == null) return;
      _focusOnMemberByPosition(
          member, _lastConstraints!.maxWidth, _lastConstraints!.maxHeight);
    });

    // Clear highlight after 3 seconds.
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _focusedMemberId = null);
    });
  }

  /// Store the last built node positions so we can focus on members.
  Map<String, Offset> _lastNodePositions = {};

  void _focusOnMemberByPosition(
      FamilyMember member, double viewW, double viewH) {
    final pos = _lastNodePositions[member.id];
    if (pos == null) return;

    // Target scale — zoom in to a comfortable level.
    const targetScale = 0.8;

    // Center the member on screen.
    final tx = viewW / 2 - pos.dx * targetScale;
    final ty = viewH / 2 - pos.dy * targetScale;

    _transformController.value = Matrix4.identity()
      ..translate(tx, ty)
      ..scale(targetScale);
    setState(() => _currentScale = targetScale);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: CustomPaint(painter: _EmptyTreePainter()),
            ),
            const SizedBox(height: 28),
            const Text(
              'Your Family Tree Awaits',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Text(
              'Start building your family story.\nAdd your first member to begin.',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () async {
                await Navigator.push(context,
                  MaterialPageRoute(
                    builder: (_) => const AddEditMemberScreen()));
                appState.loadMembers();
              },
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Add First Member'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                    horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _zoomBtn(IconData icon, VoidCallback fn, bool enabled) {
    return Material(
      color: enabled ? Colors.white : Colors.white60,
      elevation: enabled ? 3 : 0,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: enabled ? fn : null,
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
        boxShadow: [const BoxShadow(color: Colors.black12, blurRadius: 4)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
      ]),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(children: [
      Container(
        width: 12, height: 12,
        decoration: BoxDecoration(
            color: color.withOpacity(0.2),
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.5)),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
    ]);
  }

  Widget _buildFilterChips() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        const Text('View:', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(width: 10),
        _chip('All', LineageFilter.all, Icons.account_tree),
        const SizedBox(width: 8),
        _chip('Male', LineageFilter.maleLineage, Icons.male),
        const SizedBox(width: 8),
        _chip('Female', LineageFilter.femaleLineage, Icons.female),
      ]),
    );
  }

  Widget _chip(String label, LineageFilter value, IconData icon) {
    final sel = _filter == value;
    final color = value == LineageFilter.maleLineage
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
          color: sel ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? color : AppColors.divider),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: sel ? Colors.white : color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
              color: sel ? Colors.white : color)),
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
            _filterOption(ctx, 'Complete Family Tree', Icons.account_tree, LineageFilter.all, AppColors.primary),
            const SizedBox(height: 12),
            _filterOption(ctx, 'Males Only', Icons.male, LineageFilter.maleLineage, AppColors.maleColor),
            const SizedBox(height: 12),
            _filterOption(ctx, 'Females Only', Icons.female, LineageFilter.femaleLineage, AppColors.femaleColor),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _filterOption(BuildContext ctx, String title, IconData icon,
      LineageFilter value, Color color) {
    final sel = _filter == value;
    return GestureDetector(
      onTap: () { setState(() => _filter = value); Navigator.pop(ctx); },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: sel ? color.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: sel ? color : AppColors.divider, width: sel ? 2 : 1),
        ),
        child: Row(children: [
          Container(padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 14),
          Text(title, style: TextStyle(fontWeight: FontWeight.w600,
              color: sel ? color : AppColors.textPrimary)),
          const Spacer(),
          if (sel) Icon(Icons.check_circle, color: color, size: 20),
        ]),
      ),
    );
  }

  void _confirmRemove(FamilyMember member) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Member?'),
        content: Text('Remove ${member.name} from the family tree?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await appState.deleteMember(member.id);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${member.name} removed'),
                      backgroundColor: AppColors.error));
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showAddRelativeSheet(FamilyMember memberArg, String rel) {
    final member = appState.findById(memberArg.id) ?? memberArg;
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
                const Text('Add relative to',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                Text(member.name,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ]),
            ]),
            const SizedBox(height: 20),
            _addRelOption(ctx, Icons.arrow_upward, 'Add Parent',
                'Add a parent above ${member.name}', AppColors.primary,
                onTap: () async {
                  Navigator.pop(ctx);
                  final newParent = await Navigator.push<FamilyMember?>(
                    context,
                    MaterialPageRoute(builder: (_) => const AddEditMemberScreen()),
                  );
                  if (newParent == null) return;

                  // Link this member to the new parent.
                  // db_service.updateMember automatically propagates
                  // the parent to all known siblings (via siblingIds).
                  final updated = member.copyWith(parentId: newParent.id);
                  await appState.updateMember(updated);
                }),
            const SizedBox(height: 10),
            _addRelOption(ctx, Icons.favorite_outline, 'Add Spouse',
                'Add a spouse next to ${member.name}', AppColors.accent,
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => AddEditMemberScreen(presetSpouseId: member.id),
                  ));
                }),
            const SizedBox(height: 10),
            _addRelOption(ctx, Icons.arrow_downward, 'Add Child',
                'Add a child below ${member.name}', AppColors.primaryLight,
                onTap: () async {
                  Navigator.pop(ctx);
                  final spousesOnTree = member.spouseIds
                      .map((id) => appState.findById(id))
                      .whereType<FamilyMember>()
                      .toList();
                  if (spousesOnTree.length > 1) {
                    final selectedSpouse = await showDialog<FamilyMember?>(
                      context: context,
                      builder: (ctx2) => _SpousePickerDialog(
                          memberName: member.name, spouses: spousesOnTree),
                    );
                    if (!mounted || selectedSpouse == null) return;
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => AddEditMemberScreen(
                        presetParentId: member.id,
                        presetOtherParentId: selectedSpouse.id,
                      ),
                    ));
                  } else {
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => AddEditMemberScreen(
                        presetParentId: member.id,
                        presetOtherParentId: spousesOnTree.isNotEmpty
                            ? spousesOnTree.first.id : null,
                      ),
                    ));
                  }
                }),
            const SizedBox(height: 10),
            _addRelOption(ctx, Icons.people_outline, 'Add Sibling',
                'Add a sibling next to ${member.name}', AppColors.primary,
                onTap: () {
                  Navigator.pop(ctx);
                  final parentId = member.parentId;
                  final otherParentId = parentId != null
                      ? appState.findById(parentId)?.spouseIds.firstOrNull
                      : null;
                  // Pass the sibling's id so the new member is
                  // linked to the sibling group. If a parent exists
                  // it is pre-filled; if not, the link is stored and
                  // the parent is inherited automatically when one
                  // is later assigned to any member in the group.
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => AddEditMemberScreen(
                      presetParentId: parentId,
                      presetOtherParentId: otherParentId,
                      presetLinkedSiblingId: member.id,
                    ),
                  ));
                }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _addRelOption(BuildContext ctx, IconData icon, String title,
      String subtitle, Color color, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(children: [
          Container(padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 20)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ])),
          Icon(Icons.chevron_right, color: color.withOpacity(0.5)),
        ]),
      ),
    );
  }
}

// ─── Layout data model ────────────────────────────────────────────────────────

/// One positioned node in the tree.
class _NodeInfo {
  final FamilyMember member;
  Offset position; // center of the node card
  final int depth;
  _NodeInfo(this.member, this.position, [this.depth = 0]);
}

/// Describes the marriage badge shown on 2nd/3rd/etc. spouse nodes.
class _MarriageBadgeInfo {
  final int marriageNumber;
  final String spouseOfName;
  final Color color;
  const _MarriageBadgeInfo(
      {required this.marriageNumber,
      required this.spouseOfName,
      required this.color});
  String get ordinal => marriageOrdinal(marriageNumber);
}

// ─── Tree layout engine ───────────────────────────────────────────────────────

class FamilyTreeWidget extends StatelessWidget {
  final List<FamilyMember> members;
  final double screenWidth;
  final void Function(double w, double h)? onSizeCalculated;
  final void Function(Map<String, Offset> positions)? onNodesBuilt;
  final String? focusedMemberId;
  final void Function(FamilyMember) onMemberTap;
  final void Function(FamilyMember, String) onAddRelative;
  final void Function(FamilyMember) onRemoveMember;

  const FamilyTreeWidget({
    super.key,
    required this.members,
    required this.screenWidth,
    this.onSizeCalculated,
    this.onNodesBuilt,
    this.focusedMemberId,
    required this.onMemberTap,
    required this.onAddRelative,
    required this.onRemoveMember,
  });

  // ── Layout ──────────────────────────────────────────────────────────────────

  /// Main layout entry point. Returns a map of member id → positioned node.
  /// Also populates [marriageDotPositions] with the x/y of each couple's
  /// connection dot so the painter can draw child lines from exactly the
  /// right spot without re-computing midpoints.
  Map<String, _NodeInfo> _layout(
      Map<String, Offset> marriageDotPositions) {
    final memberMap = {for (final m in members) m.id: m};
    final nodes = <String, _NodeInfo>{};

    final roots = members
        .where((m) {
          // Not a root if they have a parent in the tree.
          if (m.parentId != null && memberMap.containsKey(m.parentId)) return false;
          // Not a root if they are a spouse of someone who has a parent
          // in the tree — they'll be placed when their spouse is laid out.
          final isSpouseOfNonRoot = m.spouseIds.any((sid) {
            final spouse = memberMap[sid];
            return spouse != null &&
                spouse.parentId != null &&
                memberMap.containsKey(spouse.parentId);
          });
          if (isSpouseOfNonRoot) return false;
          return true;
        })
        .toList()
      ..sort((a, b) {
        final aHasChildren =
            a.childrenIds.any((id) => memberMap.containsKey(id));
        final bHasChildren =
            b.childrenIds.any((id) => memberMap.containsKey(id));
        if (aHasChildren && !bHasChildren) return -1;
        if (!aHasChildren && bHasChildren) return 1;
        return b.spouseIds.length.compareTo(a.spouseIds.length);
      });

    _layoutGen(roots, memberMap, nodes, marriageDotPositions, 0, 0);

    return nodes;
  }

  /// Recursively lays out one generation starting at [startX].
  /// Returns the x position after the last placed element.
  double _layoutGen(
    List<FamilyMember> gen,
    Map<String, FamilyMember> memberMap,
    Map<String, _NodeInfo> nodes,
    Map<String, Offset> dots,
    int depth,
    double startX,
  ) {
    double x = startX;
    final y = depth * (kNodeH + kVGap) + kNodeH / 2;

    // Sort so members with more spouses are processed first,
    // ensuring they appear on the left as the primary member.
    final sortedGen = [...gen]
      ..sort((a, b) => b.spouseIds.length.compareTo(a.spouseIds.length));

    for (final member in sortedGen) {
      if (nodes.containsKey(member.id)) continue;

      // Skip if already placed (as a spouse or otherwise).
      if (nodes.containsKey(member.id)) continue;

      // Collect unplaced spouses in order.
      final spouses = member.spouseIds
          .where((id) => memberMap.containsKey(id) && !nodes.containsKey(id))
          .map((id) => memberMap[id]!)
          .toList();

      if (spouses.isEmpty) {
        // ── Single member, no spouse ─────────────────────────────
        final children = _childrenOfMarriage(member, null, memberMap);
        final childrenW = _subtreeWidth(children, memberMap);
        final unitW = childrenW > kNodeTotal ? childrenW : kNodeTotal;
        final cx = x + unitW / 2;

        nodes[member.id] = _NodeInfo(member, Offset(cx, y), depth);
        if (children.isNotEmpty) {
          _layoutGen(children, memberMap, nodes, dots, depth + 1,
              cx - childrenW / 2);

          // After children are placed, center parent above actual child positions.
          final childXs = children
              .where((c) => nodes.containsKey(c.id))
              .map((c) => nodes[c.id]!.position.dx)
              .toList();
          if (childXs.isNotEmpty) {
            final actualCenter = (childXs.reduce((a, b) => a < b ? a : b) +
                childXs.reduce((a, b) => a > b ? a : b)) / 2;
            if ((actualCenter - cx).abs() > 1) {
              nodes[member.id] = _NodeInfo(member, Offset(actualCenter, y), depth);
            }
          }
        }
        x += unitW + kHGap;
      } else if (spouses.length == 1) {
        // ── Single spouse — place couple CLOSE TOGETHER at center ────
        // Calculate total width of all children of this marriage.
        final spouse = spouses[0];
        final children = _childrenOfMarriage(member, spouse, memberMap);
        final childrenW = _subtreeWidth(children, memberMap);

        // Couple width = member + gap + spouse (tight together).
        const coupleW = kNodeW + kSpouseGap + kNodeW;
        // Total slot = max of coupleW and childrenW.
        final slotW = childrenW > coupleW ? childrenW : coupleW;
        // Center of this slot.
        final slotCenter = x + slotW / 2;

        // Place member and spouse close together at slot center.
        final memberX = slotCenter - kSpouseGap / 2 - kNodeW / 2;
        final spouseX = slotCenter + kSpouseGap / 2 + kNodeW / 2;

        nodes[member.id] = _NodeInfo(member, Offset(memberX, y), depth);
        nodes[spouse.id] = _NodeInfo(spouse, Offset(spouseX, y), depth);

        // Marriage dot between them.
        final dotX = (memberX + kNodeW / 2 + spouseX - kNodeW / 2) / 2;
        dots[([member.id, spouse.id]..sort()).join('-')] = Offset(dotX, y);

        // Place children centered below the slot.
        if (children.isNotEmpty) {
          _layoutGen(children, memberMap, nodes, dots, depth + 1,
              slotCenter - childrenW / 2);

          // After children placed, center couple above actual child positions.
          final childXs = children
              .where((c) => nodes.containsKey(c.id))
              .map((c) => nodes[c.id]!.position.dx)
              .toList();
          if (childXs.isNotEmpty) {
            final actualCenter = (childXs.reduce((a, b) => a < b ? a : b) +
                childXs.reduce((a, b) => a > b ? a : b)) / 2;
            final currentCenter = (memberX + spouseX) / 2;
            final shift = actualCenter - currentCenter;
            if (shift.abs() > 1) {
              nodes[member.id] = _NodeInfo(member,
                  Offset(memberX + shift, y), depth);
              nodes[spouse.id] = _NodeInfo(spouse,
                  Offset(spouseX + shift, y), depth);
              final dotKey = ([member.id, spouse.id]..sort()).join('-');
              if (dots.containsKey(dotKey)) {
                dots[dotKey] = Offset(dotX + shift, y);
              }
            }
          }
        }
        x += slotW + kHGap;
      } else if (spouses.length == 2) {
        // ── Exactly 2 spouses — LEFT / MEMBER / RIGHT ────────────────
        final sp1 = spouses[0];
        final sp2 = spouses[1];
        final ch1 = _childrenOfMarriage(member, sp1, memberMap);
        final ch2 = _childrenOfMarriage(member, sp2, memberMap);
        final ch1W = _subtreeWidth(ch1, memberMap);
        final ch2W = _subtreeWidth(ch2, memberMap);
        final slot1W = ch1W > kNodeW ? ch1W : kNodeW;
        final slot2W = ch2W > kNodeW ? ch2W : kNodeW;

        // Total: slot1 + gap + member + gap + slot2
        final totalW = slot1W + kSpouseGap + kNodeW + kSpouseGap + slot2W;
        final centerX = x + totalW / 2;

        final memberX = centerX;
        final sp1X = x + slot1W / 2;
        final sp2X = x + slot1W + kSpouseGap + kNodeW + kSpouseGap + slot2W / 2;

        nodes[member.id] = _NodeInfo(member, Offset(memberX, y), depth);
        nodes[sp1.id] = _NodeInfo(sp1, Offset(sp1X, y), depth);
        nodes[sp2.id] = _NodeInfo(sp2, Offset(sp2X, y), depth);

        dots[([member.id, sp1.id]..sort()).join('-')] =
            Offset((sp1X + kNodeW / 2 + memberX - kNodeW / 2) / 2, y);
        dots[([member.id, sp2.id]..sort()).join('-')] =
            Offset((memberX + kNodeW / 2 + sp2X - kNodeW / 2) / 2, y);

        if (ch1.isNotEmpty) {
          _layoutGen(ch1, memberMap, nodes, dots, depth + 1,
              sp1X - ch1W / 2);
        }
        if (ch2.isNotEmpty) {
          _layoutGen(ch2, memberMap, nodes, dots, depth + 1,
              sp2X - ch2W / 2);
        }
        x += totalW + kHGap;
      } else {
        // ── 3+ spouses — FAN LAYOUT ──────────────────────────────────
        // Member at top center, all spouses in a row below.
        final spouseSlots = <double>[];
        for (final sp in spouses) {
          final ch = _childrenOfMarriage(member, sp, memberMap);
          final chW = _subtreeWidth(ch, memberMap);
          final slotW = chW > kNodeW ? chW : kNodeW.toDouble();
          spouseSlots.add(slotW);
        }

        final totalSpouseW = spouseSlots.fold(0.0, (a, b) => a + b) +
            (spouses.length - 1) * kHGap;
        final totalW = totalSpouseW > kNodeW ? totalSpouseW : kNodeW;
        final memberX = x + totalW / 2;
        nodes[member.id] = _NodeInfo(member, Offset(memberX, y), depth);

        final spouseY = y + kNodeH + kVGap;        double spX = x + (totalW - totalSpouseW) / 2;

        for (int i = 0; i < spouses.length; i++) {
          final sp = spouses[i];
          final ch = _childrenOfMarriage(member, sp, memberMap);
          final slW = spouseSlots[i];
          final spCenter = spX + slW / 2;

          nodes[sp.id] = _NodeInfo(sp, Offset(spCenter, spouseY), depth + 1);
          dots[([member.id, sp.id]..sort()).join('-')] =
              Offset(spCenter, spouseY);

          // Place children via _layoutGen so their spouses get placed too.
          if (ch.isNotEmpty) {
            final childStartX = spCenter - slW / 2;
            final endX = _layoutGen(ch, memberMap, nodes, dots, depth + 2, childStartX);
            // Fix y positions to match fan generation row.
            final childY = spouseY + kNodeH + kVGap;
            for (final c in ch) {
              if (!nodes.containsKey(c.id)) continue;
              final n = nodes[c.id]!;
              if ((n.position.dy - childY).abs() > 5) {
                nodes[c.id] = _NodeInfo(c, Offset(n.position.dx, childY), depth + 2);
              }
            }
          }
          spX += spouseSlots[i] + kHGap;
        }

        // Center member above actual span of all placed spouses.
        final spouseXs = spouses
            .where((sp) => nodes.containsKey(sp.id))
            .map((sp) => nodes[sp.id]!.position.dx)
            .toList();
        if (spouseXs.isNotEmpty) {
          final actualCenter = (spouseXs.reduce((a, b) => a < b ? a : b) +
              spouseXs.reduce((a, b) => a > b ? a : b)) / 2;
          if ((actualCenter - memberX).abs() > 1) {
            nodes[member.id] = _NodeInfo(member, Offset(actualCenter, y), depth);
          }
        }

        x += totalW + kHGap;
      }
    }
    return x;
  }

  /// Returns children belonging to a marriage (member + spouse).
  /// A child belongs to this marriage if:
  ///   - Their parentId points to either parent, AND the other parent
  ///     also claims them in childrenIds, OR
  ///   - Only one parent is in the tree (spouse is null).
  /// This handles the case where Andrew was added via Mary and Mark
  /// via Jon — both should show as children of Jon+Mary.
  List<FamilyMember> _childrenOfMarriage(
      FamilyMember member, FamilyMember? spouse,
      Map<String, FamilyMember> memberMap) {
    return memberMap.values.where((m) {
      final memberClaims = member.childrenIds.contains(m.id);
      final spouseClaims = spouse?.childrenIds.contains(m.id) ?? false;

      if (spouse == null) {
        // Single member — include children that member claims but
        // no spouse in the tree also claims.
        if (!memberClaims) return false;
        return !member.spouseIds.any((sid) {
          final s = memberMap[sid];
          return s != null && s.childrenIds.contains(m.id);
        });
      }

      // Two parents: child belongs to this marriage if:
      // - The SPOUSE claims this child (spouse.childrenIds), OR
      // - The member claims this child AND no other spouse claims them.
      if (spouseClaims) return true;
      if (!memberClaims) return false;
      // Member claims but spouse doesn't — only include if no OTHER
      // spouse in the tree claims this child.
      return !member.spouseIds
          .where((sid) => sid != spouse.id)
          .any((sid) {
            final s = memberMap[sid];
            return s != null && s.childrenIds.contains(m.id);
          });
    }).toList();
  }

  /// Returns the width needed for a subtree rooted at [children].
  /// Each child's width includes their own spouses (if any) and
  /// their own children recursively, so the layout never overlaps
  /// when a child member is themselves married.
  double _subtreeWidth(List<FamilyMember> children,
      Map<String, FamilyMember> memberMap) {
    if (children.isEmpty) return 0;
    double total = 0;
    for (final child in children) {
      final spouseCount = child.spouseIds
          .where((id) => memberMap.containsKey(id))
          .length;
      // For fan layout members (3+ spouses), use just kNodeTotal
      // since the fan spreads below, not beside the member.
      final coupleW = spouseCount >= 3
          ? kNodeTotal
          : (1 + spouseCount) * kNodeTotal + spouseCount * kSpouseGap;
      total += coupleW > kNodeTotal ? coupleW : kNodeTotal;
    }
    return total + (children.length - 1) * kHGap;
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) return const SizedBox();

    final dots = <String, Offset>{};
    final rawNodes = _layout(dots);
    if (rawNodes.isEmpty) return const SizedBox();

    // Shift all nodes so nothing is clipped at the top/left.
    const pad = 50.0;
    double minX = double.infinity, minY = double.infinity;
    double maxX = 0, maxY = 0;
    for (final n in rawNodes.values) {
      if (n.position.dx - kNodeW / 2 < minX) minX = n.position.dx - kNodeW / 2;
      if (n.position.dy - kNodeH / 2 < minY) minY = n.position.dy - kNodeH / 2;
      if (n.position.dx + kNodeW / 2 > maxX) maxX = n.position.dx + kNodeW / 2;
      if (n.position.dy + kNodeH / 2 > maxY) maxY = n.position.dy + kNodeH / 2;
    }
    final offsetX = pad - minX;
    final offsetY = pad - minY;
    final nodes = Map<String, _NodeInfo>.from(rawNodes.map((k, v) =>
        MapEntry(k, _NodeInfo(v.member, v.position.translate(offsetX, offsetY), v.depth))));
    final shiftedDots = Map<String, Offset>.from(
        dots.map((k, v) => MapEntry(k, v.translate(offsetX, offsetY))));

    final canvasW = maxX - minX + pad * 2 + kNodeTotal;
    final canvasH = maxY - minY + pad * 2 + kNodeH;

    // Centering pass disabled — fan layout handles its own centering
    // and the pass conflicts with complex multi-spouse trees.


    // Use canvasW directly — centering of root nodes above children
    // is handled by the centering pass above, not by canvas shifting.
    final effectiveW = canvasW > screenWidth ? canvasW : screenWidth;
    final centeredNodes = nodes;
    final centeredDots = shiftedDots;

    // Build marriage badge info for 2nd/3rd/etc. spouses.
    final badges = <String, _MarriageBadgeInfo>{};
    for (final m in members) {
      for (int i = 1; i < m.spouseIds.length; i++) {
        badges[m.spouseIds[i]] = _MarriageBadgeInfo(
          marriageNumber: i + 1,
          spouseOfName: m.name,
          color: marriageColor(i),
        );
      }
    }

    // Report actual canvas size and node positions.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      onSizeCalculated?.call(effectiveW, canvasH);
      onNodesBuilt?.call({
        for (final e in centeredNodes.entries) e.key: e.value.position
      });
    });

    return SizedBox(
      width: effectiveW,
      height: canvasH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Lines layer
          CustomPaint(
            size: Size(effectiveW, canvasH),
            painter: _TreePainter(
              nodes: centeredNodes,
              members: members,
              marriageDots: centeredDots,
            ),
          ),
          // Node layer
          ...centeredNodes.values.map((n) => Positioned(
            left: n.position.dx - kNodeW / 2,
            top: n.position.dy - kNodeH / 2,
            width: kNodeW + kBtnW,
            height: kNodeH,
            child: _MemberNode(
              member: n.member,
              depth: n.depth,
              isFocused: n.member.id == focusedMemberId,
              onTap: () => onMemberTap(n.member),
              onAdd: (rel) => onAddRelative(n.member, rel),
              onRemove: () => onRemoveMember(n.member),
              badge: badges[n.member.id],
            ),
          )),
        ],
      ),
    );
  }
}

// ─── Empty State Painter ──────────────────────────────────────────────────────

class _EmptyTreePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final linePaint = Paint()
      ..color = AppColors.primary.withOpacity(0.3)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final nodePaint = Paint()
      ..color = AppColors.primary.withOpacity(0.15)
      ..style = PaintingStyle.fill;

    final nodeBorderPaint = Paint()
      ..color = AppColors.primary.withOpacity(0.4)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    // Draw tree structure — root at top, 2 children, 4 grandchildren
    const r = 14.0; // node radius

    // Positions
    final root = Offset(cx, cy - 44);
    final child1 = Offset(cx - 34, cy);
    final child2 = Offset(cx + 34, cy);
    final gc1 = Offset(cx - 50, cy + 44);
    final gc2 = Offset(cx - 18, cy + 44);
    final gc3 = Offset(cx + 18, cy + 44);
    final gc4 = Offset(cx + 50, cy + 44);

    // Draw lines
    canvas.drawLine(root, child1, linePaint);
    canvas.drawLine(root, child2, linePaint);
    canvas.drawLine(child1, gc1, linePaint);
    canvas.drawLine(child1, gc2, linePaint);
    canvas.drawLine(child2, gc3, linePaint);
    canvas.drawLine(child2, gc4, linePaint);

    // Draw nodes
    for (final pos in [root, child1, child2, gc1, gc2, gc3, gc4]) {
      canvas.drawCircle(pos, r, nodePaint);
      canvas.drawCircle(pos, r, nodeBorderPaint);
    }

    // Draw person icons (simple head + body)
    final iconPaint = Paint()
      ..color = AppColors.primary.withOpacity(0.5)
      ..style = PaintingStyle.fill;

    for (final pos in [root, child1, child2, gc1, gc2, gc3, gc4]) {
      // Head
      canvas.drawCircle(Offset(pos.dx, pos.dy - 3), 4, iconPaint);
      // Body arc
      final bodyRect = Rect.fromCenter(
          center: Offset(pos.dx, pos.dy + 5), width: 10, height: 6);
      canvas.drawArc(bodyRect, 3.14, 3.14, false, iconPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Painter ─────────────────────────────────────────────────────────────────

class _TreePainter extends CustomPainter {
  final Map<String, _NodeInfo> nodes;
  final List<FamilyMember> members;
  final Map<String, Offset> marriageDots; // unused now, kept for signature compat

  _TreePainter({required this.nodes, required this.members,
      required this.marriageDots});

  @override
  void paint(Canvas canvas, Size size) {

    // ── Pass 1: spouse connector lines ───────────────────────────────────────
    final drawnPairs = <String>{};
    final membersBySpouseCount = [...members]
      ..sort((a, b) => b.spouseIds.length.compareTo(a.spouseIds.length));

    for (final member in membersBySpouseCount) {
      if (!nodes.containsKey(member.id)) continue;
      final mn = nodes[member.id]!;

      // Get all spouses that are in the tree.
      final spouseNodes = member.spouseIds
          .where((sid) => nodes.containsKey(sid))
          .map((sid) => nodes[sid]!)
          .toList();

      if (spouseNodes.isEmpty) continue;

      // Check if this is a fan layout (spouses below member).
      final isFan = spouseNodes.any((sn) => sn.position.dy > mn.position.dy + 5);

      if (isFan) {
        // Fan layout: draw lines from member bottom to each spouse top.
        final fromY = mn.position.dy + kNodeH / 2;
        // Draw a horizontal bar at midpoint between member and spouses.
        final spouseY = spouseNodes.first.position.dy - kNodeH / 2;
        final midY = (fromY + spouseY) / 2;

        // Vertical line from member down to midY.
        final fanPaint = Paint()
          ..color = AppColors.primary.withOpacity(0.5)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
        canvas.drawLine(Offset(mn.position.dx, fromY),
            Offset(mn.position.dx, midY), fanPaint);

        // Horizontal bar across all spouses at midY.
        final leftMost = spouseNodes.map((s) => s.position.dx).reduce((a, b) => a < b ? a : b);
        final rightMost = spouseNodes.map((s) => s.position.dx).reduce((a, b) => a > b ? a : b);
        if (rightMost > leftMost) {
          canvas.drawLine(Offset(leftMost, midY), Offset(rightMost, midY), fanPaint);
        }

        // Vertical lines from bar down to each spouse.
        for (final sn in spouseNodes) {
          canvas.drawLine(Offset(sn.position.dx, midY),
              Offset(sn.position.dx, spouseY), fanPaint);
          // Mark pair as drawn.
          final pairKey = ([member.id, sn.member.id]..sort()).join('-');
          drawnPairs.add(pairKey);
        }
      } else {
        // Same level — draw horizontal dashed line between each pair.
        for (int i = 0; i < member.spouseIds.length; i++) {
          final sid = member.spouseIds[i];
          if (!nodes.containsKey(sid)) continue;
          final pairKey = ([member.id, sid]..sort()).join('-');
          if (drawnPairs.contains(pairKey)) continue;
          drawnPairs.add(pairKey);

          final sn = nodes[sid]!;
          final color = marriageColor(i);
          final paint = Paint()
            ..color = color.withOpacity(0.8)
            ..strokeWidth = 2.0
            ..style = PaintingStyle.stroke;

          final leftX = mn.position.dx < sn.position.dx
              ? mn.position.dx + kNodeW / 2
              : sn.position.dx + kNodeW / 2;
          final rightX = mn.position.dx < sn.position.dx
              ? sn.position.dx - kNodeW / 2
              : mn.position.dx - kNodeW / 2;
          final lineY = mn.position.dy;
          if (rightX > leftX) {
            _dash(canvas, Offset(leftX, lineY), Offset(rightX, lineY), paint);
          }
        }
      }
    }

    // ── Pass 2: parent → child lines ────────────────────────────────────────
    // Draw TWO lines to each child when they have two parents:
    // one from parent1 (bottom of their node) and one from parent2.
    // Each line uses the border color of that parent's node.
    final drawnChildren = <String>{};

    for (final child in members) {
      if (!nodes.containsKey(child.id)) continue;
      if (drawnChildren.contains(child.id)) continue;
      if (child.parentId == null) continue;

      final parent1 = appState.findById(child.parentId!);
      if (parent1 == null || !nodes.containsKey(parent1.id)) continue;
      final p1node = nodes[parent1.id]!;

      // Find second parent.
      FamilyMember? parent2;
      int marriageIdx = 0;
      for (int i = 0; i < parent1.spouseIds.length; i++) {
        final s = appState.findById(parent1.spouseIds[i]);
        if (s != null && nodes.containsKey(s.id) &&
            s.childrenIds.contains(child.id)) {
          parent2 = s;
          marriageIdx = i;
          break;
        }
      }

      // If no spouse claims this child but parent1 does, find the
      // same-level spouse to draw a second line from (visual only).
      FamilyMember? visualSpouse2;
      if (parent2 == null && parent1.childrenIds.contains(child.id)) {
        for (final sid in parent1.spouseIds) {
          final s = appState.findById(sid);
          if (s == null || !nodes.containsKey(s.id)) continue;
          final sNode = nodes[s.id]!;
          final isSameLevel = (sNode.position.dy - p1node.position.dy).abs() < 5;
          if (isSameLevel) { visualSpouse2 = s; break; }
        }
      }

      // Check if this is a fan layout scenario FIRST (before sibling collection).
      final isFanLayout = parent2 != null &&
          nodes.containsKey(parent2.id) &&
          nodes[parent2.id]!.position.dy > p1node.position.dy + 5;

      final visualParent1 = isFanLayout ? parent2! : parent1;
      final vp1node = nodes[visualParent1.id]!;
      final visualParent2 = isFanLayout ? null : parent2;

      // Collect siblings from this specific marriage only.
      // In fan layout, use the spouse's childrenIds exclusively
      // to avoid mixing children from different spouses.
      final siblings = members.where((m) {
        if (!nodes.containsKey(m.id)) return false;
        if (drawnChildren.contains(m.id)) return false;
        if (isFanLayout) {
          // Fan layout: only include children that THIS specific spouse claims.
          // Ignore parentId matching since all fan children have parentId=member.
          return visualParent1.childrenIds.contains(m.id) &&
              nodes.containsKey(m.id);
        }
        if (m.parentId != child.parentId) return false;
        if (visualParent2 == null) {
          return !parent1.spouseIds.any((sid) =>
              (appState.findById(sid)?.childrenIds.contains(m.id) ?? false) &&
              nodes.containsKey(sid));
        }
        return visualParent2.childrenIds.contains(m.id);
      }).toList();

      if (siblings.isEmpty) continue;
      drawnChildren.addAll(siblings.map((c) => c.id));

      // Line from visual parent1.
      final p1Color = visualParent1.gender == Gender.male
          ? AppColors.maleColor : AppColors.femaleColor;
      final p1Paint = Paint()
        ..color = p1Color.withOpacity(0.6)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      _drawParentLines(canvas,
          Offset(vp1node.position.dx, vp1node.position.dy + kNodeH / 2),
          siblings, p1Paint, isFan: isFanLayout);

      // Line from visualParent2 (only in non-fan layout).
      if (visualParent2 != null) {
        final p2node = nodes[visualParent2.id]!;
        final p2Color = marriageColor(marriageIdx);
        final p2Paint = Paint()
          ..color = p2Color.withOpacity(0.7)
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        _drawParentLines(canvas,
            Offset(p2node.position.dx, p2node.position.dy + kNodeH / 2),
            siblings, p2Paint);
      }

      // Draw extra line from same-level spouse who doesn't claim the child.
      if (visualSpouse2 != null && visualParent2 == null) {
        final sp2node = nodes[visualSpouse2.id]!;
        final sp2Paint = Paint()
          ..color = marriageColor(0).withOpacity(0.7)
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        _drawParentLines(canvas,
            Offset(sp2node.position.dx, sp2node.position.dy + kNodeH / 2),
            siblings, sp2Paint, isFan: isFanLayout);
      }
    }
  }

  /// Draws lines from one parent to each child in [children].
  /// Uses a horizontal bar so siblings share a clean branching point.
  void _drawParentLines(Canvas canvas, Offset from,
      List<FamilyMember> children, Paint paint, {bool isFan = false}) {
    if (isFan) {
      if (children.length == 1) {
        // Single child — straight vertical line.
        final cn = nodes[children[0].id]!;
        final midY = from.dy + (cn.position.dy - kNodeH / 2 - from.dy) / 2;
        canvas.drawLine(from, Offset(from.dx, midY), paint);
        canvas.drawLine(Offset(from.dx, midY), Offset(cn.position.dx, midY), paint);
        canvas.drawLine(Offset(cn.position.dx, midY), Offset(cn.position.dx, cn.position.dy - kNodeH / 2), paint);
      } else {
        // Multiple children — horizontal bar + vertical drops.
        final midY = from.dy + kVGap * 0.4;
        canvas.drawLine(from, Offset(from.dx, midY), paint);
        final xs = children.map((c) => nodes[c.id]!.position.dx).toList()..sort();
        canvas.drawLine(Offset(xs.first, midY), Offset(xs.last, midY), paint);
        for (final c in children) {
          final cn = nodes[c.id]!;
          canvas.drawLine(Offset(cn.position.dx, midY),
              Offset(cn.position.dx, cn.position.dy - kNodeH / 2), paint);
        }
      }
      return;
    }

    // Normal layout: horizontal bar spanning all children.
    final midY = from.dy + kVGap * 0.4;
    canvas.drawLine(from, Offset(from.dx, midY), paint);
    final xs = [from.dx, ...children.map((c) => nodes[c.id]!.position.dx)]
      ..sort();
    canvas.drawLine(Offset(xs.first, midY), Offset(xs.last, midY), paint);
    for (final c in children) {
      final cn = nodes[c.id]!;
      canvas.drawLine(Offset(cn.position.dx, midY),
          Offset(cn.position.dx, cn.position.dy - kNodeH / 2), paint);
    }
  }

  void _dash(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dw = 8.0, ds = 5.0;
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final dist = (b - a).distance;
    double d = 0;
    while (d < dist) {
      final t1 = d / dist, t2 = ((d + dw) / dist).clamp(0.0, 1.0);
      canvas.drawLine(Offset(a.dx + dx * t1, a.dy + dy * t1),
          Offset(a.dx + dx * t2, a.dy + dy * t2), paint);
      d += dw + ds;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}


// ─── Member Node ─────────────────────────────────────────────────────────────

class _MemberNode extends StatelessWidget {
  final FamilyMember member;
  final int depth;
  final bool isFocused;
  final VoidCallback onTap;
  final void Function(String) onAdd;
  final VoidCallback onRemove;
  final _MarriageBadgeInfo? badge;

  const _MemberNode({
    required this.member,
    required this.depth,
    this.isFocused = false,
    required this.onTap,
    required this.onAdd,
    required this.onRemove,
    this.badge,
  });

  // Generation colors — cycle through 4 distinct palettes.
  static const _genColors = [
    Color(0xFF2E7D5E), // Gen 0 — forest green (grandparents)
    Color(0xFF1565C0), // Gen 1 — deep blue (parents)
    Color(0xFF6A1B9A), // Gen 2 — deep purple (children)
    Color(0xFFE65100), // Gen 3 — deep orange (grandchildren)
  ];
  static const _genBgs = [
    Color(0xFFE8F5E9), // light green
    Color(0xFFE3F2FD), // light blue
    Color(0xFFF3E5F5), // light purple
    Color(0xFFFFF3E0), // light orange
  ];

  @override
  Widget build(BuildContext context) {
    final isMale = member.gender == Gender.male;
    final gColor = isMale ? AppColors.maleColor : AppColors.femaleColor;
    // Generation accent color — used as top border accent.
    final genColor = _genColors[depth % _genColors.length];
    final bg = _genBgs[depth % _genBgs.length];
    final borderColor = badge?.color ?? gColor;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: kNodeW,
                height: kNodeH,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isFocused ? Colors.amber : genColor.withOpacity(0.6),
                    width: isFocused ? 3.5 : 2,
                  ),
                  boxShadow: [
                    if (isFocused)
                      BoxShadow(
                          color: Colors.amber.withOpacity(0.6),
                          blurRadius: 16,
                          spreadRadius: 3)
                    else
                      BoxShadow(
                          color: genColor.withOpacity(0.15),
                          blurRadius: 6,
                          offset: const Offset(0, 3)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Column(
                    children: [
                      // Generation color accent bar at top.
                      Container(height: 6, color: genColor),
                      // Node content.
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            MemberAvatar(member: member, radius: 22),
                            const SizedBox(height: 4),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(appState.displayName(member).split(' ').first,
                                  textAlign: TextAlign.center, maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12,
                                      fontWeight: FontWeight.bold, color: gColor)),
                            ),
                            if (appState.displayName(member).split(' ').length > 1)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(appState.displayName(member).split(' ').last,
                                    textAlign: TextAlign.center, maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10,
                                        color: AppColors.textSecondary)),
                              ),
                            Icon(isMale ? Icons.male : Icons.female,
                                size: 11, color: gColor.withOpacity(0.6)),
                            Builder(builder: (ctx) {
                              final live = appState.findById(member.id) ?? member;
                              if (live.parentId == null) return const SizedBox();
                              final p1 = appState.findById(live.parentId!);
                              if (p1 == null) return const SizedBox();
                              final p2 = p1.spouseIds
                                  .map((id) => appState.findById(id))
                                  .whereType<FamilyMember>()
                                  .where((s) => s.childrenIds.contains(live.id))
                                  .firstOrNull;
                              final parentText = p2 != null
                                  ? '${p1.name.split(' ').first} & ${p2.name.split(' ').first}'
                                  : p1.name.split(' ').first;
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(parentText,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 8,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              );
                            }),
                            if (badge != null) ...[
                              const SizedBox(height: 2),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: Text(
                                  "${badge!.spouseOfName.split(' ').first}'s "
                                  "${badge!.ordinal} Spouse",
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 8,
                                      color: badge!.color,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (badge != null)
                Positioned(
                  top: -8, right: -8,
                  child: Container(
                    width: 20, height: 20,
                    decoration: BoxDecoration(
                      color: badge!.color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Center(
                      child: Text('${badge!.marriageNumber}',
                          style: const TextStyle(color: Colors.white,
                              fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _btn(Icons.add, AppColors.accent, () => onAdd('relative')),
            const SizedBox(height: 6),
            _btn(Icons.remove, AppColors.error, onRemove),
          ],
        ),
      ],
    );
  }

  Widget _btn(IconData icon, Color color, VoidCallback fn) {
    return GestureDetector(
      onTap: fn,
      child: Container(
        width: 26, height: 26,
        decoration: BoxDecoration(
          color: color, shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
          boxShadow: [BoxShadow(color: color.withOpacity(0.4), blurRadius: 4)],
        ),
        child: Icon(icon, size: 14, color: Colors.white),
      ),
    );
  }
}

// ─── Sibling Linker ───────────────────────────────────────────────────────────

/// Shown after adding a parent when there are unparented members in
/// the tree. Lets the user select which of those members are also
/// children of the new parent — solving the case where siblings
/// were added before the parent existed.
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
            ...widget.candidates.map((m) => CheckboxListTile(
                  value: _selected.contains(m.id),
                  onChanged: (val) => setState(() => val == true
                      ? _selected.add(m.id)
                      : _selected.remove(m.id)),
                  title: Text(m.name),
                  subtitle: Text(
                      m.gender == Gender.male ? 'Male' : 'Female'),
                  secondary: MemberAvatar(member: m),
                  activeColor: AppColors.primary,
                )),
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

// ─── Spouse Picker ────────────────────────────────────────────────────────────

class _SpousePickerDialog extends StatelessWidget {
  final String memberName;
  final List<FamilyMember> spouses;
  const _SpousePickerDialog({required this.memberName, required this.spouses});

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
            const Icon(Icons.family_restroom, color: AppColors.primary, size: 28),
            const SizedBox(height: 10),
            Text('Which spouse is the other parent?',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text('$memberName has multiple spouses. Select the co-parent.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 16),
            ...spouses.map((s) => ListTile(
                  leading: MemberAvatar(member: s),
                  title: Text(s.name),
                  subtitle: Text(s.gender == Gender.male ? 'Male' : 'Female'),
                  onTap: () => Navigator.pop(context, s),
                )),
            TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: const Text('Cancel')),
          ],
        ),
      ),
    );
  }
}

// ─── Relationship Finder ──────────────────────────────────────────────────────

class RelationshipFinderScreen extends StatefulWidget {
  const RelationshipFinderScreen({super.key});
  @override
  State<RelationshipFinderScreen> createState() =>
      _RelationshipFinderScreenState();
}

class _RelationshipFinderScreenState
    extends State<RelationshipFinderScreen> {
  FamilyMember? _p1, _p2;
  String? _result;

  void _find() {
    if (_p1 == null || _p2 == null) return;
    setState(() => _result = RelationshipEngine.describe(_p1!, _p2!));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Relationship Finder')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          _sel(_p1, (m) => setState(() { _p1 = m; _result = null; })),
          const SizedBox(height: 20),
          Center(child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1), shape: BoxShape.circle),
            child: const Icon(Icons.compare_arrows, color: AppColors.primary, size: 28),
          )),
          const SizedBox(height: 20),
          Text('Second Person', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 10),
          _sel(_p2, (m) => setState(() { _p2 = m; _result = null; })),
          const SizedBox(height: 30),
          SizedBox(width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (_p1 != null && _p2 != null) ? _find : null,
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
        ]),
      ),
    );
  }

  Widget _sel(FamilyMember? sel, Function(FamilyMember) onSel) {
    return GestureDetector(
      onTap: () async {
        final r = await showDialog<FamilyMember>(
            context: context,
            builder: (ctx) => _PickerDialog(excludeId: sel?.id));
        if (r != null) onSel(r);
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: sel != null ? AppColors.primary : AppColors.divider,
              width: sel != null ? 2 : 1),
        ),
        child: sel != null
            ? Row(children: [
                MemberAvatar(member: sel, radius: 22),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sel.name,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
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
    final members = appState.members.where((m) => m.id != excludeId).toList();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(16),
            child: Text('Select Family Member',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        const Divider(height: 1),
        SizedBox(height: 350, child: ListView.builder(
          itemCount: members.length,
          itemBuilder: (_, i) => ListTile(
            leading: MemberAvatar(member: members[i]),
            title: Text(members[i].name),
            onTap: () => Navigator.pop(context, members[i]),
          ),
        )),
      ]),
    );
  }
}

// ─── Relationship Engine ──────────────────────────────────────────────────────

class RelationshipEngine {
  /// Returns a map of ancestor IDs to their distance from [start].
  /// Only follows parentId chain — does NOT include spouses.
  /// Spouses are handled separately in the in-law check.
  static Map<String, int> _ancestorDist(FamilyMember start) {
    final dist = <String, int>{};
    FamilyMember? cur = start;
    int d = 0;
    while (cur != null && d < 20) {
      if (!dist.containsKey(cur.id)) dist[cur.id] = d;
      if (cur.parentId == null) break;
      cur = appState.findById(cur.parentId!);
      d++;
    }
    return dist;
  }

  static String? _bloodLabel(FamilyMember a, FamilyMember b) {
    if (a.id == b.id) return null;
    final dA = _ancestorDist(a);
    final dB = _ancestorDist(b);
    int? bA, bB;
    for (final e in dA.entries) {
      if (!dB.containsKey(e.key)) continue;
      final sum = e.value + dB[e.key]!;
      if (bA == null || sum < bA + bB!) { bA = e.value; bB = dB[e.key]; }
    }
    if (bA == null) return null;
    if (bA == 0 && bB! == 0) return null;
    if (bA == 0) return 'parent';
    if (bB == 0) return 'child';
    if (bA == 1 && bB == 1) return 'sibling';
    if (bA == 1 && bB == 2) return 'aunt/uncle';
    if (bA == 2 && bB == 1) return 'niece/nephew';
    if (bA == 2 && bB == 2) return 'cousin';
    return 'relative';
  }

  static String describe(FamilyMember a, FamilyMember b) {
    if (a.id == b.id) return 'Same person';
    if (a.spouseIds.contains(b.id) || b.spouseIds.contains(a.id)) return 'Spouses';

    // Check direct blood/ancestor relationship FIRST.
    // Only fall back to in-law path if no direct relationship found.
    final dA = _ancestorDist(a);
    final dB = _ancestorDist(b);
    int? bA, bB;
    for (final e in dA.entries) {
      if (!dB.containsKey(e.key)) continue;
      // Skip spouse-level matches (dist=0 on both sides via spouseIds).
      final sum = e.value + dB[e.key]!;
      if (bA == null || sum < bA + bB!) { bA = e.value; bB = dB[e.key]; }
    }

    // If we found a direct relationship, return it.
    if (bA != null) {
      final dA2 = bA, dB2 = bB!;
      // Skip the case where the common ancestor is a shared spouse (d=0,d=0)
      // — that just means they share a spouse which is already handled above.
      if (dA2 == 0 && dB2 == 0) {
        // shared spouse — not a useful result, fall through to in-law
      } else {
        if (dA2 == 0 && dB2 == 1) return '${a.name} is a parent of ${b.name}';
        if (dA2 == 0 && dB2 == 2) return '${a.name} is a grandparent of ${b.name}';
        if (dA2 == 0 && dB2 > 2) return '${a.name} is an ancestor of ${b.name} ($dB2 generations up)';
        if (dB2 == 0 && dA2 == 1) return '${b.name} is a parent of ${a.name}';
        if (dB2 == 0 && dA2 == 2) return '${b.name} is a grandparent of ${a.name}';
        if (dB2 == 0 && dA2 > 2) return '${b.name} is an ancestor of ${a.name} ($dA2 generations up)';
        if (dA2 == 1 && dB2 == 1) return 'Siblings';
        if (dA2 == 1 && dB2 == 2) return '${a.name} is the aunt/uncle of ${b.name}';
        if (dB2 == 1 && dA2 == 2) return '${b.name} is the aunt/uncle of ${a.name}';
        if (dA2 == 2 && dB2 == 2) return 'First cousins';
        if (dA2 == dB2) return '${dA2 - 1}${marriageOrdinal(dA2-1)} cousins';
        final minD = dA2 < dB2 ? dA2 : dB2;
        final removed = (dA2 - dB2).abs();
        final removedLabel = removed == 1 ? 'once removed' : removed == 2 ? 'twice removed' : '$removed times removed';
        return '${minD - 1}${marriageOrdinal(minD-1)} cousins, $removedLabel';
      }
    }

    // No direct blood relationship — check in-law paths.
    for (final sid in a.spouseIds) {
      final s = appState.findById(sid);
      if (s == null) continue;
      final rel = _bloodLabel(s, b);
      if (rel != null) return "${a.name} is ${b.name}'s $rel-in-law (via ${s.name})";
    }
    for (final sid in b.spouseIds) {
      final s = appState.findById(sid);
      if (s == null) continue;
      final rel = _bloodLabel(s, a);
      if (rel != null) return "${b.name} is ${a.name}'s $rel-in-law (via ${s.name})";
    }

    return 'No known relationship found';
  }
}
