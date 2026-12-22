class UserAttributes {
  const UserAttributes({
    this.gender,
    this.birthYearMonth,
    this.careNeeds,
    this.careNeedsOther,
  });

  final String? gender;
  final String? birthYearMonth;
  final List<String>? careNeeds;
  final String? careNeedsOther;

  factory UserAttributes.fromJson(Map<String, dynamic> json) {
    final gender = json['gender'];
    final birthYearMonth = json['birthYearMonth'];
    final careNeeds = json['careNeeds'];
    final careNeedsOther = json['careNeedsOther'];

    if ((gender != null && gender is! String) ||
        (birthYearMonth != null && birthYearMonth is! String) ||
        (careNeedsOther != null && careNeedsOther is! String) ||
        (careNeeds != null &&
            (careNeeds is! List ||
                careNeeds.any((value) => value is! String)))) {
      throw const FormatException('Invalid user attributes response');
    }

    return UserAttributes(
      gender: gender as String?,
      birthYearMonth: birthYearMonth as String?,
      careNeeds: careNeeds == null
          ? null
          : List<String>.from(careNeeds as List),
      careNeedsOther: careNeedsOther as String?,
    );
  }
}
