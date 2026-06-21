import 'package:flutter/material.dart';

/// Simple app-wide state shared between screens
class AppState extends ChangeNotifier {
  bool showBirthDates = true;
  bool showNotes = true;
  String defaultTreeView = 'all'; // 'all', 'male', 'female'
  String language = 'en';

  void setShowBirthDates(bool val) {
    showBirthDates = val;
    notifyListeners();
  }

  void setShowNotes(bool val) {
    showNotes = val;
    notifyListeners();
  }

  void setDefaultTreeView(String val) {
    defaultTreeView = val;
    notifyListeners();
  }

  void setLanguage(String val) {
    language = val;
    notifyListeners();
  }
}

/// Global singleton — simple approach for prototype
final appState = AppState();
