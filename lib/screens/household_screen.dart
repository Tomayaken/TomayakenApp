import 'package:flutter/material.dart';

import '../models/member_attributes.dart';
import '../services/api_config.dart';
import '../services/user_registration_service.dart';

class HouseholdScreen extends StatefulWidget {
  const HouseholdScreen({
    super.key,
    required this.service,
    required this.userId,
  });

  final UserRegistrationService service;
  final String userId;

  @override
  State<HouseholdScreen> createState() => _HouseholdScreenState();
}

class _HouseholdScreenState extends State<HouseholdScreen> {
  List<Map<String, dynamic>> _members = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() => _run(() async {
    _setHousehold(await widget.service.householdRequest(widget.userId, 'GET'));
  });

  void _setHousehold(Map<String, dynamic> household) {
    _members = (household['members'] as List).cast<Map<String, dynamic>>();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Exception catch (error) {
      _error = switch (error) {
        HouseholdException(code: 'MEMBER_CHECKED_IN') =>
          '避難所に滞在中です。先にチェックアウトしてください。',
        HouseholdException(code: 'UNAUTHORIZED') => '利用者登録を確認してください。',
        ApiConfigurationException() => error.toString(),
        _ => '世帯情報を更新できませんでした。再読み込みして確認してください。',
      };
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? member]) async {
    final data = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _MemberForm(
        member: member,
        canEditName: member?['id'] != widget.userId,
      ),
    );
    if (!mounted || data == null || _busy) return;
    await _run(() async {
      final updated = await widget.service.householdRequest(
        widget.userId,
        member == null ? 'POST' : 'PATCH',
        memberId: member?['id'] as String?,
        data: data,
      );
      if (member == null) {
        _members.add({...updated, 'hasDevice': false});
      } else {
        _members = [
          for (final item in _members)
            if (item['id'] == member['id']) {...item, ...updated} else item,
        ];
      }
    });
  }

  Future<void> _remove(Map<String, dynamic> member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${member['name']}さんを世帯から外しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('外す'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    await _run(() async {
      _setHousehold(
        await widget.service.householdRequest(
          widget.userId,
          'DELETE',
          memberId: member['id'] as String,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('世帯メンバー'),
      actions: [
        IconButton(
          tooltip: '再読み込み',
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error case final error?) ListTile(title: Text(error)),
        for (final member in _members)
          ListTile(
            title: Text(member['name'] as String),
            subtitle: Text(member['id'] == widget.userId ? '本人' : '世帯メンバー'),
            onTap: _busy ? null : () => _edit(member),
            trailing:
                member['hasDevice'] == false && member['id'] != widget.userId
                ? IconButton(
                    tooltip: '世帯から外す',
                    onPressed: _busy ? null : () => _remove(member),
                    icon: const Icon(Icons.person_remove),
                  )
                : const Icon(Icons.chevron_right),
          ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _busy ? null : () => _edit(),
      icon: const Icon(Icons.person_add),
      label: const Text('追加'),
    ),
  );
}

class _MemberForm extends StatefulWidget {
  const _MemberForm({this.member, required this.canEditName});
  final Map<String, dynamic>? member;
  final bool canEditName;

  @override
  State<_MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends State<_MemberForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.member?['name'] as String?,
  );
  late final _birth = TextEditingController(
    text: widget.member?['birthYearMonth'] as String?,
  );
  late final _other = TextEditingController(
    text: widget.member?['careNeedsOther'] as String?,
  );
  late String _gender = widget.member?['gender'] as String? ?? '';
  late final _needs =
      (widget.member?['careNeeds'] as List?)?.cast<String>().toSet() ??
      <String>{};
  late bool _noCare = widget.member?['careNeeds'] is List && _needs.isEmpty;

  @override
  void dispose() {
    _name.dispose();
    _birth.dispose();
    _other.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final editing = widget.member != null;
    Navigator.pop(context, <String, Object?>{
      if (widget.canEditName) 'name': _name.text.trim(),
      if (editing || _gender.isNotEmpty)
        'gender': _gender.isEmpty ? null : _gender,
      if (editing || _birth.text.trim().isNotEmpty)
        'birthYearMonth': _birth.text.trim().isEmpty
            ? null
            : _birth.text.trim(),
      if (editing || _noCare || _needs.isNotEmpty)
        'careNeeds': _noCare || _needs.isNotEmpty ? _needs.toList() : null,
      if (_needs.contains('other') &&
          (editing || _other.text.trim().isNotEmpty))
        'careNeedsOther': _other.text.trim().isEmpty
            ? null
            : _other.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.member == null ? '世帯メンバーを追加' : '世帯メンバーを編集'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            readOnly: !widget.canEditName,
            maxLength: 100,
            decoration: const InputDecoration(labelText: '名前'),
            validator: (value) => value!.trim().isEmpty ? '名前を入力してください' : null,
          ),
          TextFormField(
            controller: _birth,
            decoration: const InputDecoration(
              labelText: '生まれた年月（任意）',
              hintText: '1985-04',
            ),
            validator: (value) => validBirthMonth(value!.trim())
                ? null
                : '有効な年月を YYYY-MM で入力してください',
          ),
          DropdownButtonFormField<String>(
            initialValue: _gender,
            decoration: const InputDecoration(labelText: '性別（任意）'),
            items: const [
              DropdownMenuItem(value: '', child: Text('未入力')),
              DropdownMenuItem(value: 'male', child: Text('男性')),
              DropdownMenuItem(value: 'female', child: Text('女性')),
              DropdownMenuItem(value: 'other', child: Text('その他')),
              DropdownMenuItem(value: 'unanswered', child: Text('回答しない')),
            ],
            onChanged: (value) => setState(() => _gender = value!),
          ),
          CheckboxListTile(
            title: const Text('配慮は不要'),
            value: _noCare,
            onChanged: (value) => setState(() {
              _noCare = value == true;
              if (_noCare) {
                _needs.clear();
                _other.clear();
              }
            }),
          ),
          for (final entry in careNeedOptions.entries)
            CheckboxListTile(
              title: Text(entry.value),
              value: _needs.contains(entry.key),
              onChanged: (value) => setState(() {
                if (value == true) {
                  _noCare = false;
                  _needs.add(entry.key);
                } else {
                  _needs.remove(entry.key);
                  if (entry.key == 'other') _other.clear();
                }
              }),
            ),
          if (_needs.contains('other'))
            TextFormField(
              controller: _other,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'その他の配慮'),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('キャンセル'),
      ),
      FilledButton(onPressed: _save, child: const Text('保存')),
    ],
  );
}
