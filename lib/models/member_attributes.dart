const careNeedOptions = {
  'mobility': '歩行が困難・車いす',
  'nursing_care': '介護が必要',
  'pregnancy': '妊娠中',
  'food_allergy': '食物アレルギー',
  'medical': '常用薬・医療機器',
  'visual': '目が不自由',
  'hearing': '耳が不自由',
  'other': 'その他',
};

bool validBirthMonth(String birth) {
  final today = DateTime.now();
  final currentMonth =
      "${today.year}-${today.month.toString().padLeft(2, '0')}";
  return birth.isEmpty ||
      (RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(birth) &&
          birth.compareTo('1900-01') >= 0 &&
          birth.compareTo(currentMonth) <= 0);
}
