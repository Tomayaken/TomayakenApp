import 'package:flutter/material.dart';

import '../services/api_config.dart';
import '../services/api_exception.dart';
import '../services/user_registration_service.dart';

class UserRegistrationScreen extends StatefulWidget {
  const UserRegistrationScreen({
    super.key,
    required this.userId,
    required this.registrationService,
    required this.nextScreenBuilder,
    this.isEditing = false,
  });

  final String userId;
  final UserRegistrationService registrationService;
  final WidgetBuilder nextScreenBuilder;
  final bool isEditing;

  @override
  State<UserRegistrationScreen> createState() => _UserRegistrationScreenState();
}

class _UserRegistrationScreenState extends State<UserRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _careNeedsOtherController = TextEditingController();
  bool _isSubmitting = false;
  bool _attributeLoadFailed = false;
  String? _gender;
  DateTime? _birthDate;
  bool _noCareNeeds = false;
  final Set<String> _careNeeds = {};
  bool _isLoadingAttributes = false;

  static const _genderOptions = <String, String>{
    'male': '男性',
    'female': '女性',
    'other': 'その他',
    'unanswered': '回答しない',
  };

  static const _careNeedOptions = <String, String>{
    'mobility': '歩行が困難・車いす',
    'nursing_care': '介護が必要',
    'pregnancy': '妊娠中',
    'food_allergy': '食物アレルギー',
    'medical': '常用薬・医療機器',
    'visual': '目が不自由',
    'hearing': '耳が不自由',
    'other': 'その他',
  };

  @override
  void initState() {
    super.initState();
    if (widget.isEditing) _loadUserAttributes();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _careNeedsOtherController.dispose();
    super.dispose();
  }

  String? get _birthYearMonth {
    final birthDate = _birthDate;
    if (birthDate == null) return null;
    return '${birthDate.year.toString().padLeft(4, '0')}-'
        '${birthDate.month.toString().padLeft(2, '0')}';
  }

  List<String>? get _submittedCareNeeds {
    if (_noCareNeeds) return const [];
    if (_careNeeds.isEmpty) return null;
    return _careNeedOptions.keys
        .where((value) => _careNeeds.contains(value))
        .toList();
  }

  String? get _submittedCareNeedsOther {
    if (!_careNeeds.contains('other')) return null;
    final value = _careNeedsOtherController.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _pickBirthYearMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 30, now.month),
      firstDate: DateTime(1900, 1),
      lastDate: now,
      helpText: '生年月を選択',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _loadUserAttributes() async {
    setState(() {
      _isLoadingAttributes = true;
      _attributeLoadFailed = false;
    });
    try {
      final attributes = await widget.registrationService.getUserAttributes(
        userId: widget.userId,
      );
      if (!mounted) return;
      setState(() {
        _gender = attributes.gender;
        final birthYearMonth = attributes.birthYearMonth;
        if (birthYearMonth != null) {
          final parts = birthYearMonth.split('-');
          _birthDate = DateTime(int.parse(parts[0]), int.parse(parts[1]));
        }
        _careNeeds
          ..clear()
          ..addAll(attributes.careNeeds ?? const []);
        _noCareNeeds = attributes.careNeeds?.isEmpty ?? false;
        _careNeedsOtherController.text = attributes.careNeedsOther ?? '';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _attributeLoadFailed = true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.userMessage)));
    } on ApiConfigurationException catch (error) {
      if (!mounted) return;
      setState(() => _attributeLoadFailed = true);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } on Exception {
      if (!mounted) return;
      setState(() => _attributeLoadFailed = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('登録情報を取得できませんでした。時間をおいて再度お試しください。')),
      );
    } finally {
      if (mounted) setState(() => _isLoadingAttributes = false);
    }
  }

  Future<void> _submit() async {
    if (_isLoadingAttributes) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_careNeeds.contains('other') &&
        _careNeedsOtherController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('「その他」の内容を入力してください。')));
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      if (widget.isEditing) {
        await widget.registrationService.updateUserAttributes(
          userId: widget.userId,
          gender: _gender,
          birthYearMonth: _birthYearMonth,
          careNeeds: _submittedCareNeeds,
          careNeedsOther: _submittedCareNeedsOther,
        );
      } else {
        await widget.registrationService.registerUser(
          userId: widget.userId,
          name: _nameController.text.trim(),
          gender: _gender,
          birthYearMonth: _birthYearMonth,
          careNeeds: _submittedCareNeeds,
          careNeedsOther: _submittedCareNeedsOther,
        );
      }
      if (!mounted) return;
      if (widget.isEditing) {
        Navigator.of(context).pop(true);
        return;
      }
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(builder: widget.nextScreenBuilder),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.userMessage)));
    } on ApiConfigurationException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通信に失敗しました。時間をおいて再度お試しください。')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.isEditing ? '本人属性の編集' : '利用者登録')),
      body: SafeArea(
        child: _isLoadingAttributes
            ? const Center(child: CircularProgressIndicator())
            : _attributeLoadFailed
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('登録情報を読み込めませんでした。'),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _loadUserAttributes,
                      child: const Text('再試行'),
                    ),
                  ],
                ),
              )
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      widget.isEditing ? '本人属性を編集' : 'お名前を入力してください',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    if (!widget.isEditing) ...[
                      const SizedBox(height: 8),
                      const Text('登録した情報は避難支援のために利用します。'),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _nameController,
                        enabled: !_isSubmitting,
                        maxLength: 100,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: '名前',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? '名前を入力してください'
                            : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: const InputDecoration(
                        labelText: '性別（任意）',
                        border: OutlineInputBorder(),
                      ),
                      items: _genderOptions.entries
                          .map(
                            (option) => DropdownMenuItem(
                              value: option.key,
                              child: Text(option.value),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (value) => setState(() => _gender = value),
                    ),
                    if (_gender != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => setState(() => _gender = null),
                          child: const Text('性別をクリア'),
                        ),
                      ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _pickBirthYearMonth,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        _birthDate == null
                            ? '生年月を選択（任意）'
                            : '$_birthYearMonth で登録',
                      ),
                    ),
                    if (_birthDate != null)
                      TextButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => setState(() => _birthDate = null),
                        child: const Text('生年月をクリア'),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      '必要な配慮（任意）',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('配慮は不要'),
                      value: _noCareNeeds,
                      onChanged: _isSubmitting
                          ? null
                          : (checked) => setState(() {
                              _noCareNeeds = checked ?? false;
                              if (_noCareNeeds) _careNeeds.clear();
                              _careNeedsOtherController.clear();
                            }),
                    ),
                    ..._careNeedOptions.entries.map(
                      (option) => CheckboxListTile(
                        key: option.key == 'other'
                            ? const Key('careNeed_other')
                            : null,
                        contentPadding: EdgeInsets.zero,
                        title: Text(option.value),
                        value: _careNeeds.contains(option.key),
                        onChanged: _isSubmitting
                            ? null
                            : (checked) => setState(() {
                                if (checked ?? false) {
                                  _noCareNeeds = false;
                                  _careNeeds.add(option.key);
                                } else {
                                  _careNeeds.remove(option.key);
                                  if (option.key == 'other') {
                                    _careNeedsOtherController.clear();
                                  }
                                }
                              }),
                      ),
                    ),
                    if (_careNeeds.contains('other')) ...[
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _careNeedsOtherController,
                        enabled: !_isSubmitting,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: 'その他の配慮',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (_careNeeds.contains('other') &&
                              (value == null || value.trim().isEmpty)) {
                            return '内容を入力してください';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submit,
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(widget.isEditing ? '保存' : '登録して次へ'),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
