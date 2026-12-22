import 'package:flutter/material.dart';

import '../models/member_attributes.dart';
import '../services/api_config.dart';
import '../services/api_exception.dart';
import '../services/user_registration_service.dart';

class UserRegistrationScreen extends StatefulWidget {
  const UserRegistrationScreen({
    super.key,
    required this.userId,
    required this.registrationService,
    this.nextScreenBuilder,
    this.registeredScreenBuilder,
  }) : assert(nextScreenBuilder != null || registeredScreenBuilder != null);

  final String userId;
  final UserRegistrationService registrationService;
  final WidgetBuilder? nextScreenBuilder;
  final Widget Function(BuildContext, String)? registeredScreenBuilder;

  @override
  State<UserRegistrationScreen> createState() => _UserRegistrationScreenState();
}

class _UserRegistrationScreenState extends State<UserRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _careNeedsOtherController = TextEditingController();
  bool _isSubmitting = false;
  String? _gender;
  DateTime? _birthDate;
  bool _noCareNeeds = false;
  final Set<String> _careNeeds = {};

  static const _genderOptions = <String, String>{
    'male': '男性',
    'female': '女性',
    'other': 'その他',
    'unanswered': '回答しない',
  };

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

  Future<void> _pickBirthYearMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 30, now.month),
      firstDate: DateTime(1900, 1),
      lastDate: now,
      helpText: '生年月を選択',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final attributes = <String, Object>{};
    if (_gender != null) attributes['gender'] = _gender!;
    if (_birthYearMonth != null) {
      attributes['birthYearMonth'] = _birthYearMonth!;
    }
    if (_noCareNeeds || _careNeeds.isNotEmpty) {
      attributes['careNeeds'] = careNeedOptions.keys
          .where(_careNeeds.contains)
          .toList();
    }
    if (_careNeeds.contains('other')) {
      attributes['careNeedsOther'] = _careNeedsOtherController.text.trim();
    }

    setState(() => _isSubmitting = true);
    final name = _nameController.text.trim();
    try {
      await widget.registrationService.registerUser(
        userId: widget.userId,
        name: name,
        attributes: attributes,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute<void>(
          builder: (context) =>
              widget.registeredScreenBuilder?.call(context, name) ??
              widget.nextScreenBuilder!(context),
        ),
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
      appBar: AppBar(title: const Text('利用者登録')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'お名前と本人属性を入力してください',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('本人属性はすべて任意です。登録した情報は避難支援のために利用します。'),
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
                validator: (value) => value == null || value.trim().isEmpty
                    ? '名前を入力してください'
                    : null,
                onFieldSubmitted: (_) => _submit(),
              ),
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
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : _pickBirthYearMonth,
                icon: const Icon(Icons.calendar_month),
                label: Text(
                  _birthDate == null ? '生年月を選択（任意）' : '$_birthYearMonth で登録',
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
              Text('必要な配慮（任意）', style: Theme.of(context).textTheme.titleMedium),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('配慮は不要'),
                value: _noCareNeeds,
                onChanged: _isSubmitting
                    ? null
                    : (checked) => setState(() {
                        _noCareNeeds = checked ?? false;
                        if (_noCareNeeds) {
                          _careNeeds.clear();
                          _careNeedsOtherController.clear();
                        }
                      }),
              ),
              for (final option in careNeedOptions.entries)
                CheckboxListTile(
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
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('登録して次へ'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
