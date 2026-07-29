import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/family_member.dart';
import 'database/db_service.dart';

/// AppState is the single source of truth for all member data and
/// user preferences. Settings are persisted via SharedPreferences
/// so they survive app restarts.
class AppState extends ChangeNotifier {
  // ── Settings ──────────────────────────────────────────────────────
  bool showBirthDates = true;
  bool showNotes = true;
  String defaultTreeView = 'all'; // 'all' | 'male' | 'female'
  String language = 'en';

  /// Callback set by HomeScreen to capture tree image for PDF export.
  Future<Uint8List?> Function()? captureTreeImage;

  /// Callback to capture all three filtered tree views for PDF export.
  Future<Map<String, Uint8List?>> Function()? captureAllFilteredTrees;

  /// Returns the display name for a member based on current language.
  /// Shows Arabic name when language is 'ar' and nameAr is not empty.
  String displayName(FamilyMember m) {
    if (language == 'ar' && m.nameAr.trim().isNotEmpty) return m.nameAr;
    return m.name;
  }

  // ── Member data ───────────────────────────────────────────────────
  List<FamilyMember> members = [];
  bool isLoading = true;

  AppState() {
    _loadSettings();
    loadMembers();
  }

  // ── Settings persistence ──────────────────────────────────────────

  /// Loads all settings from SharedPreferences on startup.
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    showBirthDates = prefs.getBool('showBirthDates') ?? true;
    showNotes = prefs.getBool('showNotes') ?? true;
    defaultTreeView = prefs.getString('defaultTreeView') ?? 'all';
    language = prefs.getString('language') ?? 'en';
    notifyListeners();
  }

  // ── Load ──────────────────────────────────────────────────────────

  Future<void> loadMembers() async {
    isLoading = true;
    notifyListeners();
    members = await DbService.getAllMembers();
    isLoading = false;
    notifyListeners();
  }

  // ── CRUD ──────────────────────────────────────────────────────────

  Future<FamilyMember> addMember({
    required String name,
    required String nameAr,
    required Gender gender,
    String? dateOfBirth,
    String? notes,
    String? parentId,
    String? spouseId,
    String? otherParentId,
    String? linkedSiblingId,
    String? photoPath,
  }) async {
    final member = await DbService.addMember(
      name: name,
      nameAr: nameAr,
      gender: gender,
      dateOfBirth: dateOfBirth,
      notes: notes,
      parentId: parentId,
      spouseId: spouseId,
      otherParentId: otherParentId,
      linkedSiblingId: linkedSiblingId,
      photoPath: photoPath,
    );
    await loadMembers();
    return member;
  }

  Future<void> updateMember(FamilyMember member) async {
    await DbService.updateMember(member);
    await loadMembers();
  }

  Future<void> deleteMember(String id) async {
    await DbService.deleteMember(id);
    await loadMembers();
  }

  Future<void> clearAllMembers() async {
    await DbService.clearAll();
    await loadMembers();
  }

  // ── Helpers ───────────────────────────────────────────────────────

  FamilyMember? findById(String id) {
    try {
      return members.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  // ── Settings setters — persist each change immediately ────────────

  void setShowBirthDates(bool val) async {
    showBirthDates = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showBirthDates', val);
  }

  void setShowNotes(bool val) async {
    showNotes = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showNotes', val);
  }

  void setDefaultTreeView(String val) async {
    defaultTreeView = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('defaultTreeView', val);
  }

  void setLanguage(String val) async {
    language = val;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language', val);
  }
}

final appState = AppState();
