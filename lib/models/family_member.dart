enum Gender { male, female }

class FamilyMember {
  final String id;
  final String name;
  final String nameAr;
  final Gender gender;
  final String? dateOfBirth;
  final String? notes;
  final String? spouseId;
  final List<String> childrenIds;
  final String? parentId;

  const FamilyMember({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.gender,
    this.dateOfBirth,
    this.notes,
    this.spouseId,
    this.childrenIds = const [],
    this.parentId,
  });

  String get initials {
    final parts = name.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }
}

// Dummy data for horizontal prototype
class DummyData {
  static final List<FamilyMember> members = [
    FamilyMember(
      id: '1',
      name: 'Ibrahim Al-Hassan',
      nameAr: 'إبراهيم الحسن',
      gender: Gender.male,
      dateOfBirth: '1945-03-12',
      notes: 'Family patriarch',
      spouseId: '2',
      childrenIds: ['3', '4', '5'],
    ),
    FamilyMember(
      id: '2',
      name: 'Fatima Al-Hassan',
      nameAr: 'فاطمة الحسن',
      gender: Gender.female,
      dateOfBirth: '1950-07-20',
      spouseId: '1',
      childrenIds: ['3', '4', '5'],
    ),
    FamilyMember(
      id: '3',
      name: 'Omar Al-Hassan',
      nameAr: 'عمر الحسن',
      gender: Gender.male,
      dateOfBirth: '1972-05-15',
      parentId: '1',
      spouseId: '6',
      childrenIds: ['7', '8'],
    ),
    FamilyMember(
      id: '4',
      name: 'Layla Al-Hassan',
      nameAr: 'ليلى الحسن',
      gender: Gender.female,
      dateOfBirth: '1975-11-03',
      parentId: '1',
    ),
    FamilyMember(
      id: '5',
      name: 'Khalid Al-Hassan',
      nameAr: 'خالد الحسن',
      gender: Gender.male,
      dateOfBirth: '1980-02-28',
      parentId: '1',
      spouseId: '9',
      childrenIds: ['10'],
    ),
    FamilyMember(
      id: '6',
      name: 'Sara Al-Mansouri',
      nameAr: 'سارة المنصوري',
      gender: Gender.female,
      dateOfBirth: '1974-08-19',
      spouseId: '3',
      childrenIds: ['7', '8'],
    ),
    FamilyMember(
      id: '7',
      name: 'Yusuf Omar',
      nameAr: 'يوسف عمر',
      gender: Gender.male,
      dateOfBirth: '2000-01-10',
      parentId: '3',
    ),
    FamilyMember(
      id: '8',
      name: 'Noor Omar',
      nameAr: 'نور عمر',
      gender: Gender.female,
      dateOfBirth: '2003-06-25',
      parentId: '3',
    ),
    FamilyMember(
      id: '9',
      name: 'Aisha Al-Zahra',
      nameAr: 'عائشة الزهراء',
      gender: Gender.female,
      dateOfBirth: '1982-09-14',
      spouseId: '5',
      childrenIds: ['10'],
    ),
    FamilyMember(
      id: '10',
      name: 'Hassan Khalid',
      nameAr: 'حسن خالد',
      gender: Gender.male,
      dateOfBirth: '2008-04-07',
      parentId: '5',
    ),
  ];

  static FamilyMember? findById(String id) {
    try {
      return members.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }
}
