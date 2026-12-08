import 'package:flutter/material.dart';

enum AgeGroup { child, teenager, adult, senior }

enum Gender { male, female, noAnswer }

enum EvacuationStatus { evacuating, planning, notEvacuating }

enum HealthCondition { healthy, minorIssue, medicalSupportRequired }

class SurveyPage extends StatefulWidget {
  const SurveyPage({super.key, this.nextScreenBuilder});

  final WidgetBuilder? nextScreenBuilder;

  @override
  State<SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<SurveyPage> {
  AgeGroup? _selectedAgeGroup;
  Gender? _selectedGender;
  EvacuationStatus? _selectedEvacuationStatus;
  HealthCondition? _selectedHealthCondition;

  int _familyCount = 1;

  final Set<String> _selectedCareNeeds = {};

  final List<String> _careNeedOptions = ['高齢者', '乳幼児', '妊婦', '障害者', 'その他'];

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
    _familyCountController.dispose();
    _remarksController.dispose();
    super.dispose();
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

              const Text(
                '年齢区分',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),

              RadioGroup<AgeGroup>(
                groupValue: _selectedAgeGroup,
                onChanged: (value) => setState(() {
                  _selectedAgeGroup = value;
                }),
                child: const Column(
                  children: [
                    RadioListTile<AgeGroup>(
                      title: Text('0〜6歳'),
                      value: AgeGroup.child,
                    ),
                    RadioListTile<AgeGroup>(
                      title: Text('7〜18歳'),
                      value: AgeGroup.teenager,
                    ),
                    RadioListTile<AgeGroup>(
                      title: Text('19〜64歳'),
                      value: AgeGroup.adult,
                    ),
                    RadioListTile<AgeGroup>(
                      title: Text('65歳以上'),
                      value: AgeGroup.senior,
                    ),
                  ],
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
                    ),
                    RadioListTile<Gender>(
                      title: Text('女性'),
                      value: Gender.female,
                    ),
                    RadioListTile<Gender>(
                      title: Text('回答しない'),
                      value: Gender.noAnswer,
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

              ..._careNeedOptions.map(
                (option) => CheckboxListTile(
                  title: Text(option),
                  value: _selectedCareNeeds.contains(option),
                  onChanged: (checked) {
                    setState(() {
                      if (checked ?? false) {
                        _selectedCareNeeds.add(option);
                      } else {
                        _selectedCareNeeds.remove(option);
                      }
                    });
                  },
                ),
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
                  onPressed: () {
                    debugPrint('年齢区分: $_selectedAgeGroup');
                    debugPrint('性別: $_selectedGender');
                    debugPrint('世帯人数: $_familyCount');
                    debugPrint('避難状況: $_selectedEvacuationStatus');
                    debugPrint('要配慮者: $_selectedCareNeeds');
                    debugPrint('必要な支援: $_selectedSupportNeeds');
                    debugPrint('体調状態: $_selectedHealthCondition');
                    debugPrint('特記事項: ${_remarksController.text}');
                    final nextScreenBuilder = widget.nextScreenBuilder;
                    if (nextScreenBuilder != null) {
                      Navigator.of(context).pushReplacement<void, void>(
                        MaterialPageRoute<void>(builder: nextScreenBuilder),
                      );
                    }
                  },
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
