import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/demo/demo_mode.dart';
import '../../../../core/network/supabase_client.dart';
import '../../../../core/widgets/main_wrapper.dart';

class BankAccountsScreen extends StatefulWidget {
  const BankAccountsScreen({super.key});
  @override
  State<BankAccountsScreen> createState() => _BankAccountsScreenState();
}

class _BankAccountsScreenState extends State<BankAccountsScreen> {
  final _client = SupabaseConfig.client;
  bool _loading = true;
  int? _schoolId;
  List<Map<String, dynamic>> _banks = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (DemoMode.enabled) {
      setState(() { _schoolId = DemoMode.schoolId; _banks = DemoStore.rows('bank_accounts'); _loading = false; });
      return;
    }
    try {
      final uid = _client.auth.currentUser?.id;
      if (uid == null) throw Exception('Please login again.');
      final profile = await _client.from('profiles').select('school_id').eq('id', uid).maybeSingle();
      _schoolId = (profile?['school_id'] as num?)?.toInt();
      if (_schoolId == null) throw Exception('School profile is not linked.');
      final data = await _client.from('bank_accounts').select().eq('school_id', _schoolId!).order('is_default', ascending: false);
      if (!mounted) return;
      setState(() { _banks = List<Map<String, dynamic>>.from(data as List); _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _addBank() async {
    final bankName = TextEditingController();
    final title = TextEditingController();
    final accountNo = TextEditingController();
    final iban = TextEditingController();
    final branch = TextEditingController();
    var isDefault = _banks.isEmpty;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Bank Account'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: bankName, decoration: const InputDecoration(labelText: 'Bank name *')),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Account title *')),
              TextField(controller: accountNo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Account number *')),
              TextField(controller: iban, decoration: const InputDecoration(labelText: 'IBAN (optional)')),
              TextField(controller: branch, decoration: const InputDecoration(labelText: 'Branch (optional)')),
              SwitchListTile(title: const Text('Default bank'), value: isDefault, onChanged: (v) => setDialogState(() => isDefault = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (bankName.text.trim().isEmpty || title.text.trim().isEmpty || accountNo.text.trim().isEmpty) return;
                Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final row = {
      'school_id': _schoolId,
      'bank_name': bankName.text.trim(),
      'account_title': title.text.trim(),
      'account_number': accountNo.text.trim(),
      'iban': iban.text.trim(),
      'branch': branch.text.trim(),
      'is_default': isDefault,
    };
    try {
      if (isDefault) {
        for (final b in _banks.where((b) => b['is_default'] == true)) {
          if (DemoMode.enabled) {
            DemoStore.update('bank_accounts', b['id'], {'is_default': false});
          } else {
            await _client.from('bank_accounts').update({'is_default': false}).eq('id', b['id']);
          }
        }
      }
      if (DemoMode.enabled) {
        DemoStore.insert('bank_accounts', row);
      } else {
        await _client.from('bank_accounts').insert(row);
      }
      await _load();
      _message('Bank account saved.');
    } catch (e) {
      _message('Save failed: $e');
    }
  }

  Future<void> _setDefault(Map<String, dynamic> bank) async {
    try {
      for (final b in _banks.where((b) => b['is_default'] == true)) {
        if (DemoMode.enabled) {
          DemoStore.update('bank_accounts', b['id'], {'is_default': false});
        } else {
          await _client.from('bank_accounts').update({'is_default': false}).eq('id', b['id']);
        }
      }
      if (DemoMode.enabled) {
        DemoStore.update('bank_accounts', bank['id'], {'is_default': true});
      } else {
        await _client.from('bank_accounts').update({'is_default': true}).eq('id', bank['id']);
      }
      await _load();
    } catch (e) {
      _message('Failed: $e');
    }
  }

  Future<void> _delete(Map<String, dynamic> bank) async {
    try {
      if (DemoMode.enabled) {
        DemoStore.delete('bank_accounts', bank['id']);
      } else {
        await _client.from('bank_accounts').delete().eq('id', bank['id']);
      }
      await _load();
    } catch (e) {
      _message('Delete failed: $e');
    }
  }

  void _message(String text) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text))); }

  @override
  Widget build(BuildContext context) => MainWrapper(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            Row(children: [
              const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Bank Accounts', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text('Fee receipts will be generated with these bank details.', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              ])),
              FilledButton.icon(onPressed: _addBank, icon: const Icon(Icons.add_rounded), label: const Text('Add Bank')),
            ]),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
            else if (_banks.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No bank account yet. Tap Add Bank.'))))
            else
              ..._banks.map((bank) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      leading: const CircleAvatar(child: Icon(Icons.account_balance_rounded)),
                      title: Row(children: [
                        Expanded(child: Text('${bank['bank_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800))),
                        if (bank['is_default'] == true) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)), child: const Text('Default', style: TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w800))),
                      ]),
                      subtitle: Text('${bank['account_title'] ?? ''}\nAccount: ${bank['account_number'] ?? ''}${'${bank['iban'] ?? ''}'.isEmpty ? '' : '\nIBAN: ${bank['iban']}'}${'${bank['branch'] ?? ''}'.isEmpty ? '' : '\nBranch: ${bank['branch']}'}'),
                      trailing: Wrap(spacing: 4, children: [
                        if (bank['is_default'] != true) IconButton(onPressed: () => _setDefault(bank), icon: const Icon(Icons.star_outline_rounded), tooltip: 'Set default'),
                        IconButton(onPressed: () => _delete(bank), icon: const Icon(Icons.delete_outline_rounded), tooltip: 'Delete'),
                      ]),
                    ),
                  )),
          ],
        ),
      );
}
