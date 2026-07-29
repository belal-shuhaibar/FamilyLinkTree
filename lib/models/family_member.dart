/// FamilyMember is the core data model for every person in the tree.
///
/// Relationship fields:
///   spouseIds   — list of spouse ids (supports multiple marriages)
///   parentId    — one stored parent; the other inferred via spouse
///   childrenIds — list of child ids
///   siblingIds  — explicit sibling links for auto-parent-linking
///
/// Media:
///   photoPath   — local path to the member's profile photo (nullable)

enum Gender { male, female }

class FamilyMember {
  final String id;
  final String name;
  final String nameAr;
  final Gender gender;
  final String? dateOfBirth;
  final String? notes;
  final List<String> spouseIds;
  final List<String> childrenIds;
  final String? parentId;
  final List<String> siblingIds;
  final String? photoPath; // local file path to profile photo

  const FamilyMember({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.gender,
    this.dateOfBirth,
    this.notes,
    this.spouseIds = const [],
    this.childrenIds = const [],
    this.parentId,
    this.siblingIds = const [],
    this.photoPath,
  });

  String get initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  FamilyMember copyWith({
    String? id,
    String? name,
    String? nameAr,
    Gender? gender,
    String? dateOfBirth,
    String? notes,
    List<String>? spouseIds,
    List<String>? childrenIds,
    String? parentId,
    List<String>? siblingIds,
    String? photoPath,
    bool clearPhoto = false, // set true to explicitly clear the photo
  }) {
    return FamilyMember(
      id: id ?? this.id,
      name: name ?? this.name,
      nameAr: nameAr ?? this.nameAr,
      gender: gender ?? this.gender,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      notes: notes ?? this.notes,
      spouseIds: spouseIds ?? this.spouseIds,
      childrenIds: childrenIds ?? this.childrenIds,
      parentId: parentId ?? this.parentId,
      siblingIds: siblingIds ?? this.siblingIds,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    );
  }
}
