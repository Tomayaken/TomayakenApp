import 'package:flutter/material.dart';

enum Gender { male, female, other, unanswered }

enum EvacuationStatus { evacuating, planning, notEvacuating }

enum HealthCondition { healthy, minorIssue, medicalSupportRequired }

class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key, this.nextScreenBuilder, this.saveAttributes});

  final WidgetBuilder? nextScreenBuilder;
  final Future<void> Function(Map<String, Object>)? saveAttributes;

  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  final _birthMonth = TextEditingController();
  final _careOther = TextEditingController();
  bool _noCare = false;
  bool _saving = false;
  Gender? _selectedGender;
  EvacuationStatus? _selectedEvacuationStatus;
  HealthCondition? _selectedHealthCondition;

  int _familyCount = 1;

  final Set<String> _selectedCareNeeds = {};

  static const _careNeedOptions = {
    'mobility': '歩行が困難・車いす',
    'nursing_care': '介護が必要',
    'pregnancy': '妊娠中',
    'food_allergy': '食物アレルギー',
    'medical': '常用薬・医療機器',
    'visual': '目が不自由',
    'hearing': '耳が不自由',
    'other': 'その他',
  };

  final Set<String> _selectedSupportNeeds = {};

  final List<String> _supportNeedOptions = [
    '飲料水',
    '食料',
    '毛布',
    '医薬品',
    'おむつ',
    'ミルク',
    '充電設備',
    'その他',
  ];

  final TextEditingController _remarksController = TextEditingController();

  final TextEditingController _familyCountController = TextEditingController();

  @override
  void dispose() {
    _birthMonth.dispose();
    _careOther.dispose();
    _familyCountController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nextScreenBuilder = widget.nextScreenBuilder;
    if (nextScreenBuilder == null || _saving) return;
    final birth = _birthMonth.text.trim();
    final today = DateTime.now();
    final currentMonth =
        "${today.year}-${today.month.toString().padLeft(2, '0')}";
    if (birth.isNotEmpty &&
        (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(birth) ||
            birth.compareTo('1900-01') < 0 ||
            birth.compareTo(currentMonth) > 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('生まれた年月を西暦4桁-月2桁で入力してください。')),
      );
      return;
    }

    final other = _careOther.text.trim();
    setState(() => _saving = true);
    try {
      await widget.saveAttributes?.call({
        if (_selectedGender case final gender?) 'gender': gender.name,
        if (birth.isNotEmpty) 'birthYearMonth': birth,
        if (_noCare || _selectedCareNeeds.isNotEmpty)
          'careNeeds': _selectedCareNeeds.toList(),
        if (_selectedCareNeeds.contains('other') && other.isNotEmpty)
          'careNeedsOther': other,
      });
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('本人情報を保存できませんでした。もう一度お試しください。')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute<void>(builder: nextScreenBuilder),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('初回アンケート')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('基本情報'),

              TextField(
                controller: _birthMonth,
                decoration: const InputDecoration(
                  labelText: '生まれた年月（任意）',
                  hintText: '1985-04',
                ),
              ),

              const SizedBox(height: 24),

              const Text(
                '性別',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              RadioGroup<Gender>(
                groupValue: _selectedGender,
                onChanged: (value) => setState(() {
                  _selectedGender = value;
                }),
                child: const Column(
                  children: [
                    RadioListTile<Gender>(
                      title: Text('男性'),
                      value: Gender.male,
                      toggleable: true,
                    ),
                    RadioListTile<Gender>(
                      title: Text('女性'),
                      value: Gender.female,
                      toggleable: true,
                    ),
                    RadioListTile<Gender>(
                      title: Text('その他'),
                      value: Gender.other,
                      toggleable: true,
                    ),
                    RadioListTile<Gender>(
                      title: Text('回答しない'),
                      toggleable: true,
                      value: Gender.unanswered,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              const Text(
                '世帯人数',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              DropdownButtonFormField<int>(
                initialValue: _familyCount,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: List.generate(
                  10,
                  (index) => DropdownMenuItem(
                    value: index + 1,
                    child: Text('${index + 1}人'),
                  ),
                ),
                onChanged: (value) {
                  setState(() {
                    _familyCount = value!;
                  });
                },
              ),

              const SizedBox(height: 24),

              const Text(
                '避難状況',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              RadioGroup<EvacuationStatus>(
                groupValue: _selectedEvacuationStatus,
                onChanged: (value) => setState(() {
                  _selectedEvacuationStatus = value;
                }),
                child: const Column(
                  children: [
                    RadioListTile<EvacuationStatus>(
                      title: Text('避難中'),
                      value: EvacuationStatus.evacuating,
                    ),
                    RadioListTile<EvacuationStatus>(
                      title: Text('避難予定'),
                      value: EvacuationStatus.planning,
                    ),
                    RadioListTile<EvacuationStatus>(
                      title: Text('避難しない'),
                      value: EvacuationStatus.notEvacuating,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              _buildSectionTitle('要配慮者情報'),

              CheckboxListTile(
                title: const Text('配慮は不要'),
                value: _noCare,
                onChanged: (checked) => setState(() {
                  _noCare = checked == true;
                  if (_noCare) {
                    _selectedCareNeeds.clear();
                    _careOther.clear();
                  }
                }),
              ),
              for (final option in _careNeedOptions.entries)
                CheckboxListTile(
                  title: Text(option.value),
                  value: _selectedCareNeeds.contains(option.key),
                  onChanged: (checked) => setState(() {
                    if (checked == true) {
                      _noCare = false;
                      _selectedCareNeeds.add(option.key);
                    } else {
                      _selectedCareNeeds.remove(option.key);
                      if (option.key == 'other') _careOther.clear();
                    }
                  }),
                ),
              if (_selectedCareNeeds.contains('other'))
                TextField(
                  controller: _careOther,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'その他の配慮'),
                ),

              const SizedBox(height: 24),

              _buildSectionTitle('支援情報'),

              ..._supportNeedOptions.map(
                (option) => CheckboxListTile(
                  title: Text(option),
                  value: _selectedSupportNeeds.contains(option),
                  onChanged: (checked) {
                    setState(() {
                      if (checked ?? false) {
                        _selectedSupportNeeds.add(option);
                      } else {
                        _selectedSupportNeeds.remove(option);
                      }
                    });
                  },
                ),
              ),

              _buildSectionTitle('体調状態'),

              RadioGroup<HealthCondition>(
                groupValue: _selectedHealthCondition,
                onChanged: (value) => setState(() {
                  _selectedHealthCondition = value;
                }),
                child: const Column(
                  children: [
                    RadioListTile<HealthCondition>(
                      title: Text('問題なし'),
                      value: HealthCondition.healthy,
                    ),
                    RadioListTile<HealthCondition>(
                      title: Text('軽度の不調'),
                      value: HealthCondition.minorIssue,
                    ),
                    RadioListTile<HealthCondition>(
                      title: Text('医療支援が必要'),
                      value: HealthCondition.medicalSupportRequired,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              _buildSectionTitle('その他'),
              TextField(
                controller: _remarksController,
                maxLines: 5,
                maxLength: 500,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: '健康状態や必要な配慮事項などを入力してください',
                ),
              ),

              const SizedBox(height: 40),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: const Text('送信'),
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
    );
  }
}
